#!/usr/bin/env bash

# Populate the caller's _dbms_columns and _dbms_types arrays. Index zero is
# the primary key after a successful load.
_dbms_load_schema() {
    local file=$1 contents line name type key
    local pattern='^([^:]+):(int|string):(PK|NONE):NOT_NULL$'
    _dbms_columns=()
    _dbms_types=()

    if [[ ! -f $file || ! -r $file ]]; then
        _dbms_error 1 "Cannot read schema: $file"
        return
    fi
    # Bash's line-oriented read skips NUL bytes. Reject them before parsing.
    {
        if IFS= read -r -d '' contents; then
            _dbms_error 8 'Schema contains a NUL byte'
            return
        fi
    } < "$file" || return 1

    while IFS= read -r line; do
        if [[ ! $line =~ $pattern ]]; then
            _dbms_error 8 "Invalid schema line: $line"
            return
        fi
        name=${BASH_REMATCH[1]}
        type=${BASH_REMATCH[2]}
        key=${BASH_REMATCH[3]}
        if ! _dbms_valid_identifier "$name"; then
            _dbms_error 8 "Invalid column name: $name"
            return
        fi
        if [[ -z ${_dbms_columns[0]+set} ]]; then
            if [[ $key != PK ]]; then
                _dbms_error 8 'The first column must be the primary key'
                return
            fi
        else
            if _dbms_find_column "$name"; then
                _dbms_error 8 "Duplicate column name: $name"
                return
            fi
            if [[ $key != NONE ]]; then
                _dbms_error 8 'Only the first column may be the primary key'
                return
            fi
        fi
        _dbms_columns+=("$name")
        _dbms_types+=("$type")
    done <<< "${contents%$'\n'}"
}

# Return the zero-based index in the caller's _dbms_column_index variable.
_dbms_find_column() {
    local index
    for index in "${!_dbms_columns[@]}"; do
        if [ "${_dbms_columns[index]}" = "$1" ]; then
            _dbms_column_index=$index
            return 0
        fi
    done
    return 1
}
