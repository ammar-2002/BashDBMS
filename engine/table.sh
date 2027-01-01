#!/usr/bin/bash

function _create_table_unlocked()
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

# ---- Locking and registry helpers ----

# Usage: _with_db_lock <-s|-x> <db> <command...>
_with_db_lock() {
    local mode=$1 db=$2
    shift 2

    validate_identifier "$db" || return 8

    (
        flock -s 9 || exit 1                      # root: blocks drop_database
        [[ -d "$DB_ROOT/$db" ]] || exit 2
        exec 8>>"$DB_ROOT/.$db.lock" || exit 1
        flock "$mode" 8 || exit 1
        "$@"
    ) 9>>"$DB_ROOT/.root.lock"
}

# Prints registered table names. Returns 1 if the registry is missing or malformed.
_read_registry() {
    local registry="$DB_ROOT/$1/$1.schema"
    local name schema_file data_file extra
    local -A seen=()
    local -a names=()

    [[ -f $registry && -r $registry ]] || return 1

    while IFS=: read -r name schema_file data_file extra || [[ -n $name ]]; do
        validate_identifier "$name" || return 1
        [[ $schema_file == "$name.table.schema" && $data_file == "$name.data" &&
           -z $extra && -z ${seen[$name]:-} ]] || return 1
        seen[$name]=1
        names+=("$name")
    done < "$registry"

    if (( ${#names[@]} > 0 )); then
        printf '%s\n' "${names[@]}"
    fi
}

# Returns 0 if registered, 3 if not, 1 if the registry is bad.
_table_registered() {
    local names
    names=$(_read_registry "$1") || return 1
    grep -Fxq -- "$2" <<< "$names" || return 3
}

_get_schema_unlocked() {
    local db=$1 table=$2

    _table_registered "$db" "$table" || return $?
    [[ -f "$DB_ROOT/$db/$table.table.schema" && -f "$DB_ROOT/$db/$table.data" ]] || return 1
    cat -- "$DB_ROOT/$db/$table.table.schema"
}

_drop_table_unlocked() {
    local db=$1 table=$2
    local folder="$DB_ROOT/$db"
    local temp

    _table_registered "$db" "$table" || return $?

    # Unregister first (atomic), then delete the files.
    temp=$(mktemp "$folder/.registry.XXXXXX") || return 1
    if ! awk -F: -v name="$table" '$1 != name' "$folder/$db.schema" > "$temp" ||
       ! mv -f -- "$temp" "$folder/$db.schema"; then
        rm -f -- "$temp"
        return 1
    fi

    rm -f -- "$folder/$table.table.schema" "$folder/$table.data" || return 1
}

# ---- Public functions ----

# Usage: create_table <db> <table> <column_definition...>
create_table() {
    (( $# >= 3 )) || return 8
    _with_db_lock -x "$1" _create_table_unlocked "$@"
}

# Usage: list_tables <db>
list_tables() {
    (( $# == 1 )) || return 8
    _with_db_lock -s "$1" _read_registry "$1"
}

# Usage: get_schema <db> <table>
get_schema() {
    (( $# == 2 )) || return 8
    validate_identifier "$2" || return 8
    _with_db_lock -s "$1" _get_schema_unlocked "$@"
}

# Usage: drop_table <db> <table>    (the UI must confirm first)
drop_table() {
    (( $# == 2 )) || return 8
    validate_identifier "$2" || return 8
    _with_db_lock -x "$1" _drop_table_unlocked "$@"
}
