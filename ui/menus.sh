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
            4) print_info "Insert into Table: not implemented yet." ;;
            5) print_info "Select from Table: not implemented yet." ;;
            6) print_info "Delete from Table: not implemented yet." ;;
            7) print_info "Update Row: not implemented yet." ;;
            8) ui_describe_table "$db" ;;
            9) return 0 ;;
            *) print_error "Invalid choice. Enter a number from 1 to 9." ;;
        esac
    done
}
