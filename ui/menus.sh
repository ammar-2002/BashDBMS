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
            1) print_info "Create Table: not implemented yet." ;;
            2) print_info "List Tables: not implemented yet." ;;
            3) print_info "Drop Table: not implemented yet." ;;
            4) print_info "Insert into Table: not implemented yet." ;;
            5) print_info "Select from Table: not implemented yet." ;;
            6) print_info "Delete from Table: not implemented yet." ;;
            7) print_info "Update Row: not implemented yet." ;;
            8) print_info "Describe Table: not implemented yet." ;;
            9) return 0 ;;
            *) print_error "Invalid choice. Enter a number from 1 to 9." ;;
        esac
    done
}
