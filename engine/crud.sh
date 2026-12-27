#!/usr/bin/env bash

# shellcheck source=engine/table.sh
source "${BASH_SOURCE[0]%/*}/table.sh"

# Prepare a complete replacement under the caller's exclusive database lock.
_dbms_rewrite_data() (
    local file=$1 write_rows=$2 temp
    shift 2
    temp=$(_dbms_make_temp "${file%/*}") || return 1
    trap '_dbms_remove_temp "$temp"' EXIT
    "$write_rows" "$file" "$@" > "$temp" || return
    _dbms_replace_file "$temp" "$file" || return 1
)

_dbms_print_record() {
    local IFS='|'
    printf '%s\n' "$*"
}

_dbms_append_row() {
    local file=$1 last_byte
    shift
    cat -- "$file" || return 1
    if [[ -s $file ]]; then
        last_byte=$(tail -c 1 -- "$file") || return 1
        if [[ -n $last_byte ]]; then
            printf '\n' || return 1
        fi
    fi
    _dbms_print_record "$@" || return 1
}

insert_record() (
    if (( $# < 2 )); then
        _dbms_error 8 'Usage: insert_record db table values...'
        return
    fi
    local db=$1 table=$2 base
    local -a _dbms_columns _dbms_types
    local _dbms_column_index
    shift 2
    _dbms_open_table "$db" "$table" -x || return
    base=$(_dbms_table_path "$db" "$table")
    _dbms_load_schema "$base.schema" || return
    _dbms_validate_record "$@" || return
    _dbms_require_unique_key "$base.data" "$1" || return
    _dbms_rewrite_data "$base.data" _dbms_append_row "$@"
)

_dbms_resolve_column() {
    _dbms_validate_identifier column "$1" || return
    if ! _dbms_find_column "$1"; then
        _dbms_error 8 "Unknown column: $1"
    fi
}

select_records() (
    if (( $# != 2 && $# != 4 )); then
        _dbms_error 8 'Usage: select_records db table [column value]'
        return
    fi
    local db=$1 table=$2 base
    local -a _dbms_columns _dbms_types fields
    local _dbms_column_index row
    _dbms_open_table "$db" "$table" -s || return
    base=$(_dbms_table_path "$db" "$table")
    if (( $# == 2 )); then
        cat -- "$base.data" || return 1
        return
    fi
    _dbms_load_schema "$base.schema" || return
    _dbms_resolve_column "$3" || return
    while IFS= read -r row || [[ -n $row ]]; do
        IFS='|' read -r -a fields <<< "$row"
        if [ "${fields[_dbms_column_index]-}" = "$4" ]; then
            printf '%s\n' "$row" || return 1
        fi
    done < "$base.data"
)
