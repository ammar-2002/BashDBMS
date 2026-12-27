#!/usr/bin/env bash

_dbms_validate_identifier() {
    if ! _dbms_valid_identifier "$2"; then
        _dbms_error 8 "Invalid $1 name: $2"
    fi
}

_dbms_validate_value() {
    local type=$1 value=$2
    if [[ -z $value ]]; then
        _dbms_error 7 'Fields are required'
    elif [[ $value == *'|'* || $value == *$'\n'* || $value == *$'\r'* ]]; then
        _dbms_error 7 'Fields cannot contain pipes or line breaks'
    elif [[ $type == int && ! $value =~ ^-?[0-9]+$ ]]; then
        _dbms_error 5 'Expected an integer'
    fi
}

_dbms_validate_record() {
    local index=0 value
    if (( $# != ${#_dbms_types[@]} )); then
        _dbms_error 7 "Expected ${#_dbms_types[@]} fields, received $#"
        return
    fi
    for value; do
        _dbms_validate_value "${_dbms_types[index]}" "$value" || return
        index=$((index + 1))
    done
}

# Call under the exclusive database lock before writing.
_dbms_require_unique_key() {
    local file=$1 key=$2 row
    while IFS= read -r row || [[ -n $row ]]; do
        if [ "${row%%|*}" = "$key" ]; then
            _dbms_error 6 "Primary key already exists: $key"
            return
        fi
    done < "$file"
}
