# Interactive menus.

ui_create_database() {
    local name status

    read -r -p "Database name: " name || { printf '\n'; return 0; }

    # Engine messages are hidden; the exit code picks a friendly message.
    create_database "$name" 2>/dev/null
    status=$?

    case "$status" in
        0) print_info "Database '$name' created." ;;
        4) print_error "Database '$name' already exists." ;;
        8) print_error "Invalid name. Use letters, digits and _, not starting with a digit." ;;
        *) print_error "Could not create the database." ;;
    esac
}

ui_list_databases() {
    local output

    if ! output=$(list_databases 2>/dev/null); then
        print_error "Could not list the databases."
    elif [[ -z $output ]]; then
        print_info "No databases yet."
    else
        print_title "Databases"
        print_info "$output"
    fi
}

ui_connect_database() {
    local name status

    read -r -p "Database name: " name || { printf '\n'; return 0; }

    connect_database "$name" 2>/dev/null
    status=$?

    case "$status" in
        0) database_menu "$name" ;;
        2) print_error "Database '$name' does not exist." ;;
        8) print_error "Invalid database name." ;;
        *) print_error "Could not connect to the database." ;;
    esac
}

ui_drop_database() {
    local name answer status

    read -r -p "Database name: " name || { printf '\n'; return 0; }

    # Check first, so we never ask to delete something that is not there.
    connect_database "$name" 2>/dev/null
    status=$?

    if (( status == 0 )); then
        read -r -p "Delete '$name' and all its tables? [y/N]: " answer || { printf '\n'; return 0; }

        if [[ $answer != [yY] ]]; then
            print_info "Cancelled."
            return 0
        fi

        drop_database "$name" 2>/dev/null
        status=$?
    fi

    case "$status" in
        0) print_info "Database '$name' deleted." ;;
        2) print_error "Database '$name' does not exist." ;;
        8) print_error "Invalid database name." ;;
        *) print_error "Could not delete the database." ;;
    esac
}

# ---- Table screens ----

table_error() {
    case "$1" in
        2) print_error "The database no longer exists." ;;
        3) print_error "Table '$2' does not exist." ;;
        4) print_error "Table '$2' already exists." ;;
        8) print_error "Invalid name. Use letters, digits and _, not starting with a digit." ;;
        *) print_error "The operation failed. The database files may be damaged." ;;
    esac
}

ui_create_table() {
    local db=$1
    local table count column type constraint status i
    local -a schema=()
    local -A used=()

    read -r -p "Table name: " table || return 0

    # Check before asking for all the columns. 3 means the name is free.
    get_schema "$db" "$table" >/dev/null 2>&1
    status=$?
    if (( status == 0 )); then table_error 4 "$table"; return 0; fi
    if (( status != 3 )); then table_error "$status" "$table"; return 0; fi

    while true; do
        read -r -p "Number of columns (1-99): " count || return 0
        [[ $count =~ ^[1-9][0-9]?$ ]] && break
        print_error "Enter a number from 1 to 99."
    done

    print_info "The first column is the primary key."

    for (( i = 1; i <= count; i++ )); do
        while true; do
            read -r -p "Column $i name: " column || return 0
            if ! validate_identifier "$column"; then
                print_error "Invalid column name."
            elif [[ -n ${used[$column]:-} ]]; then
                print_error "Column '$column' is already used."
            else
                break
            fi
        done

        while true; do
            read -r -p "Column $i type (int/string): " type || return 0
            validate_type "$type" && break
            print_error "Type int or string."
        done

        used[$column]=1
        constraint=NONE
        (( i == 1 )) && constraint=PK
        schema+=("$column:$type:$constraint:NOT_NULL")
    done

    create_table "$db" "$table" "${schema[@]}" 2>/dev/null
    status=$?

    if (( status == 0 )); then
        print_info "Table '$table' created."
    else
        table_error "$status" "$table"
    fi
}

ui_list_tables() {
    local db=$1
    local output status

    output=$(list_tables "$db" 2>/dev/null)
    status=$?

    if (( status != 0 )); then
        table_error "$status" ""
    elif [[ -z $output ]]; then
        print_info "No tables yet."
    else
        print_title "Tables"
        print_info "$output"
    fi
}

ui_describe_table() {
    local db=$1
    local table output status name type constraint nullable
    local -a lines=()

    read -r -p "Table name: " table || return 0

    output=$(get_schema "$db" "$table" 2>/dev/null)
    status=$?
    if (( status != 0 )); then table_error "$status" "$table"; return 0; fi

    mapfile -t lines <<< "$output"

    print_title "Table: $table (${#lines[@]} columns)"
    printf '%-20s %-8s %s\n' "COLUMN" "TYPE" "KEY"
    while IFS=: read -r name type constraint nullable; do
        [[ $constraint == PK ]] || constraint=""
        printf '%-20s %-8s %s\n' "$name" "$type" "$constraint"
    done <<< "$output"
}

ui_drop_table() {
    local db=$1
    local table answer status

    read -r -p "Table name: " table || return 0

    get_schema "$db" "$table" >/dev/null 2>&1
    status=$?

    if (( status == 0 )); then
        read -r -p "Delete table '$table' and all its rows? [y/N]: " answer || return 0
        if [[ $answer != [yY] ]]; then
            print_info "Cancelled."
            return 0
        fi
        drop_table "$db" "$table" 2>/dev/null
        status=$?
    fi

    if (( status == 0 )); then
        print_info "Table '$table' deleted."
    else
        table_error "$status" "$table"
    fi
}

# ---- Record screens ----

record_error() {
    case "$1" in
        2) print_error "The database no longer exists." ;;
        3) print_error "That table does not exist." ;;
        5) print_error "Wrong data type." ;;
        6) print_error "That primary key already exists." ;;
        7) print_error "The value breaks a table rule." ;;
        8) print_error "Invalid input." ;;
        9) print_error "Record not found." ;;
        *) print_error "The operation failed." ;;
    esac
}

# True if the engine function has been loaded.
engine_ready() {
    declare -F "$1" >/dev/null && return 0
    print_info "This feature is not available yet."
    return 1
}

# Asks for a table and fills the caller's: table, names, types.
ask_table() {
    local db=$1 output status name type rest

    read -r -p "Table name: " table || return 1
    output=$(get_schema "$db" "$table" 2>/dev/null)
    status=$?
    if (( status != 0 )); then table_error "$status" "$table"; return 1; fi

    names=() types=()
    while IFS=: read -r name type rest; do
        names+=("$name")
        types+=("$type")
    done <<< "$output"
}

# Asks until the value matches the type. The result goes in the caller's: value.
ask_value() {
    local label=$1 type=$2

    while true; do
        # IFS= keeps leading and trailing spaces exactly as typed.
        IFS= read -r -p "$label ($type): " value || return 1
        validate_value "$type" "$value" && return 0
        print_error "Enter a non-empty $type value without '|'."
    done
}

ui_insert() {
    local db=$1 table value i status
    local -a names=() types=() values=()

    engine_ready insert_record || return 0
    ask_table "$db" || return 0

    for i in "${!names[@]}"; do
        ask_value "${names[i]}" "${types[i]}" || return 0
        values+=("$value")
    done

    insert_record "$db" "$table" "${values[@]}" 2>/dev/null
    status=$?
    if (( status == 0 )); then print_info "Record inserted."; else record_error "$status"; fi
}

ui_select() {
    local db=$1 table column value rows header status i found=""
    local -a names=() types=() filter=()

    engine_ready select_records || return 0
    ask_table "$db" || return 0

    print_info "Columns: ${names[*]}"
    read -r -p "Filter by column (Enter for all rows): " column || return 0

    if [[ -n $column ]]; then
        for i in "${!names[@]}"; do
            [[ ${names[i]} == "$column" ]] && found=${types[i]}
        done
        if [[ -z $found ]]; then print_error "No such column."; return 0; fi
        ask_value "$column" "$found" || return 0
        filter=("$column" "$value")
    fi

    rows=$(select_records "$db" "$table" "${filter[@]}" 2>/dev/null)
    status=$?
    if (( status != 0 )); then record_error "$status"; return 0; fi
    if [[ -z $rows ]]; then print_info "No records found."; return 0; fi

    header=$(IFS='|'; printf '%s' "${names[*]}")
    printf '%s\n%s\n' "$header" "$rows" | print_rows
}

ui_update() {
    local db=$1 table column value key status i found=""
    local -a names=() types=()

    engine_ready update_record || return 0
    ask_table "$db" || return 0

    ask_value "Primary key ${names[0]}" "${types[0]}" || return 0
    key=$value

    print_info "Columns: ${names[*]:1}"
    read -r -p "Column to update: " column || return 0
    for (( i = 1; i < ${#names[@]}; i++ )); do
        [[ ${names[i]} == "$column" ]] && found=${types[i]}
    done
    if [[ -z $found ]]; then print_error "Choose one of the listed columns."; return 0; fi

    ask_value "New $column" "$found" || return 0

    update_record "$db" "$table" "$key" "$column" "$value" 2>/dev/null
    status=$?
    if (( status == 0 )); then print_info "Record updated."; else record_error "$status"; fi
}

ui_delete() {
    local db=$1 table value key row answer status
    local -a names=() types=()

    engine_ready delete_record || return 0
    ask_table "$db" || return 0

    ask_value "Primary key ${names[0]}" "${types[0]}" || return 0
    key=$value

    row=$(select_records "$db" "$table" "${names[0]}" "$key" 2>/dev/null)
    status=$?
    if (( status != 0 )); then record_error "$status"; return 0; fi
    if [[ -z $row ]]; then record_error 9; return 0; fi

    print_info "$row"
    read -r -p "Delete this record? [y/N]: " answer || return 0
    if [[ $answer != [yY] ]]; then print_info "Cancelled."; return 0; fi

    delete_record "$db" "$table" "$key" 2>/dev/null
    status=$?
    if (( status == 0 )); then print_info "Record deleted."; else record_error "$status"; fi
}

main_menu() {
    local choice

    while true; do
        print_title "Main Menu"
        print_info "1) Create Database"
        print_info "2) List Databases"
        print_info "3) Connect to Database"
        print_info "4) Drop Database"
        print_info "5) Exit"

        # read fails on end of input (Ctrl+D): leave instead of looping forever.
        read -r -p "Choose [1-5]: " choice || { printf '\n'; return 0; }

        case "$choice" in
            1) ui_create_database ;;
            2) ui_list_databases ;;
            3) ui_connect_database ;;
            4) ui_drop_database ;;
            5) print_info "Goodbye!"; return 0 ;;
            *) print_error "Invalid choice. Enter a number from 1 to 5." ;;
        esac
    done
}

# Usage: database_menu <db>
database_menu() {
    local db=$1
    local choice

    while true; do
        print_title "Database: $db"
        print_info "1) Create Table"
        print_info "2) List Tables"
        print_info "3) Drop Table"
        print_info "4) Insert into Table"
        print_info "5) Select from Table"
        print_info "6) Delete from Table"
        print_info "7) Update Row"
        print_info "8) Describe Table"
        print_info "9) Back to Main Menu"

        read -r -p "Choose [1-9]: " choice || { printf '\n'; return 0; }

        case "$choice" in
            1) ui_create_table "$db" ;;
            2) ui_list_tables "$db" ;;
            3) ui_drop_table "$db" ;;
            4) ui_insert "$db" ;;
            5) ui_select "$db" ;;
            6) ui_delete "$db" ;;
            7) ui_update "$db" ;;
            8) ui_describe_table "$db" ;;
            9) return 0 ;;
            *) print_error "Invalid choice. Enter a number from 1 to 9." ;;
        esac
    done
}
