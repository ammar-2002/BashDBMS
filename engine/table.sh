#!/usr/bin/bash

function create_table()
{
    if (( $# < 3 )); then
        echo "Insufficient arguments" >&2
        return 8
    fi

    local db="$1"
    local table_name="$2"

    shift 2

    local -a schema=("$@")

    if ! validate_identifier "$db"; then
        echo "Invalid database name" >&2
        return 8
    fi

    if ! validate_identifier "$table_name"; then
        echo "Invalid table name" >&2
        return 8
    fi

    if [[ -z "${DB_ROOT:-}" ]]; then
        echo "DB_ROOT is not initialized" >&2
        return 1
    fi

    local db_folder="$DB_ROOT/$db"
    local db_schema="$db_folder/$db.schema"
    local table_schema="$db_folder/$table_name.table.schema"
    local table_data="$db_folder/$table_name.data"

    if [[ ! -d "$db_folder" ]]; then
        echo "Database does not exist" >&2
        return 2
    fi

    if [[ ! -f "$db_schema" || ! -r "$db_schema" ]]; then
        echo "Database schema is missing or unreadable" >&2
        return 1
    fi

    local status=0

    awk -F: -v name="$table_name" '
        $1 == name { found = 1 }
        END {
            if (!found)
                exit 3
        }
    ' "$db_schema" || status=$?

    case "$status" in
        0)
            echo "Table already exists" >&2
            return 4
            ;;
        3)
            # Table is not registered
            ;;
        *)
            echo "Failed to read database schema" >&2
            return 1
            ;;
    esac

    # Validate the complete table schema
    validate_schema "${schema[@]}" || return $?

    # Create a temporary database schema
    local temp_schema

    temp_schema=$(mktemp "$db_folder/.registry.XXXXXX") || return 1

    # Prepare the updated database schema
    if ! cat -- "$db_schema" > "$temp_schema"; then
        rm -f -- "$temp_schema"
        return 1
    fi

    if ! printf '%s:%s:%s\n' \
        "$table_name" \
        "$table_name.table.schema" \
        "$table_name.data" >> "$temp_schema"; then

        rm -f -- "$temp_schema"
        return 1
    fi

    # Create or overwrite the table schema
    if ! printf '%s\n' "${schema[@]}" > "$table_schema"; then
        rm -f -- "$temp_schema"
        return 1
    fi

    # Create or clear the table data file
    if ! : > "$table_data"; then
        rm -f -- "$table_schema" "$temp_schema"
        return 1
    fi

    # Register the table atomically
    if ! mv -f -- "$temp_schema" "$db_schema"; then
        rm -f -- "$table_schema" "$table_data" "$temp_schema"
        return 1
    fi

    return 0
}
