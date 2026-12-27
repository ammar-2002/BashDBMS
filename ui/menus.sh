# Interactive menus.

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
            1) print_info "Create Database: not implemented yet." ;;
            2) print_info "List Databases: not implemented yet." ;;
            3) print_info "Connect to Database: not implemented yet." ;;
            4) print_info "Drop Database: not implemented yet." ;;
            5) print_info "Goodbye!"; return 0 ;;
            *) print_error "Invalid choice. Enter a number from 1 to 5." ;;
        esac
    done
}