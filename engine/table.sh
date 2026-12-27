#!/usr/bin/env bash

# shellcheck source=engine/storage.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/storage.sh"
# shellcheck source=engine/schema.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/schema.sh"
# shellcheck source=engine/validation.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/validation.sh"

_dbms_check_table_files() {
    local base=$1
    if [[ ! -e $base.schema && ! -L $base.schema &&
          ! -e $base.data && ! -L $base.data ]]; then
        _dbms_error 3 "Table does not exist: ${base##*/}"
    elif [[ -L $base.schema || -L $base.data ||
            ! -f $base.schema || ! -f $base.data ]]; then
        _dbms_error 1 "Invalid table files: ${base##*/}"
    fi
}

# The caller holds the returned lock until its subshell exits.
_dbms_open_table() {
    local db=$1 table=$2 mode=$3
    _dbms_validate_identifier table "$table" || return
    _dbms_open_database "$db" "$mode" || return
    _dbms_check_table_files "$(_dbms_table_path "$db" "$table")"
}

create_table() (
    if (( $# != 3 )); then
        _dbms_error 8 'Usage: create_table db table schema_file'
        return
    fi
    local db=$1 table=$2 schema_file=$3 base schema_tmp= data_tmp=
    local -a _dbms_columns _dbms_types
    local _dbms_column_index created_data=
    _dbms_validate_identifier table "$table" || return
    _dbms_open_database "$db" -x || return
    base=$(_dbms_table_path "$db" "$table")
    if [[ -e $base.schema || -L $base.schema || -e $base.data || -L $base.data ]]; then
        _dbms_check_table_files "$base" || return
        _dbms_error 4 "Table already exists: $table"
        return
    fi
    if [[ ! -f $schema_file || ! -r $schema_file ]]; then
        _dbms_error 1 "Cannot read schema: $schema_file"
        return
    fi

    trap 'if [[ -n $created_data && ! -f $base.schema ]]; then
              _dbms_remove_temp "$created_data"
          fi
          if [[ -n $schema_tmp ]]; then _dbms_remove_temp "$schema_tmp"; fi
          if [[ -n $data_tmp ]]; then _dbms_remove_temp "$data_tmp"; fi' EXIT
    schema_tmp=$(_dbms_make_temp "${base%/*}") &&
        cat -- "$schema_file" > "$schema_tmp" || return 1
    _dbms_load_schema "$schema_tmp" || return
    data_tmp=$(_dbms_make_temp "${base%/*}") || return 1
    created_data=$base.data
    _dbms_replace_file "$data_tmp" "$base.data" &&
        _dbms_replace_file "$schema_tmp" "$base.schema" || return 1
)

list_tables() (
    if (( $# != 1 )); then
        _dbms_error 8 'Usage: list_tables db'
        return
    fi
    local db=$1 dir schema base
    _dbms_open_database "$db" -s || return
    dir=$(_dbms_database_path "$db")
    if [[ ! -r $dir || ! -x $dir ]]; then
        _dbms_error 1 "Cannot list database: $db"
        return
    fi
    shopt -s nullglob
    for schema in "$dir"/*.schema; do
        base=${schema%.schema}
        _dbms_valid_identifier "${base##*/}" || continue
        _dbms_check_table_files "$base" || return
        printf '%s\n' "${base##*/}" || return 1
    done
)

get_schema() (
    if (( $# != 2 )); then
        _dbms_error 8 'Usage: get_schema db table'
        return
    fi
    _dbms_open_table "$1" "$2" -s || return
    cat -- "$(_dbms_table_path "$1" "$2").schema" || return 1
)

drop_table() (
    if (( $# != 2 )); then
        _dbms_error 8 'Usage: drop_table db table'
        return
    fi
    local base
    _dbms_open_table "$1" "$2" -x || return
    base=$(_dbms_table_path "$1" "$2")
    rm -- "$base.data" "$base.schema" || return 1
)
