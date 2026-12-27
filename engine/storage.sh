#!/usr/bin/env bash

_dbms_error() {
    local status=$1
    shift
    printf '%s\n' "$*" >&2
    return "$status"
}

_dbms_valid_identifier() {
    local LC_ALL=C
    [[ $1 =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]
}

_dbms_database_path() {
    printf '%s/%s\n' "${DB_ROOT%/}" "$1"
}

_dbms_table_path() {
    printf '%s/%s\n' "$(_dbms_database_path "$1")" "$2"
}

# Use these lock helpers inside a subshell. Its exit closes FDs 8 and 9.
# Lifecycle operations take the root lock exclusively, then the database lock
# exclusively when creating or dropping a database. Never remove lock files.
_dbms_lock_root() {
    local mode=$1 lock_dir
    if [[ ${DB_ROOT:-} != /* ]]; then
        _dbms_error 1 'DB_ROOT must be an absolute path'
        return
    fi
    lock_dir=${DB_ROOT%/}/.locks
    if [[ ! -d $DB_ROOT || -L $lock_dir ]] ||
        ! mkdir -p -- "$lock_dir" ||
        [[ -L $lock_dir/.root.lock ||
           ( -e $lock_dir/.root.lock && ! -f $lock_dir/.root.lock ) ]] ||
        ! exec 8>>"$lock_dir/.root.lock" ||
        ! flock "$mode" 8; then
        _dbms_error 1 'Cannot acquire the root lock'
    fi
}

# Call with the root lock held. An engine operation can release the root lock
# once it has acquired the database lock, which pins that database in place.
_dbms_lock_database() {
    local db=$1 mode=$2 lock_file
    if ! _dbms_valid_identifier "$db"; then
        _dbms_error 8 'Invalid database name'
        return
    fi
    lock_file=${DB_ROOT%/}/.locks/$db.lock
    if [[ -L $lock_file || ( -e $lock_file && ! -f $lock_file ) ]] ||
        ! exec 9>>"$lock_file" || ! flock "$mode" 9; then
        _dbms_error 1 "Cannot acquire lock for database: $db"
    fi
}

_dbms_open_database() {
    local db=$1 mode=$2 path
    if ! _dbms_valid_identifier "$db"; then
        _dbms_error 8 'Invalid database name'
        return
    fi
    _dbms_lock_root -s || return
    _dbms_lock_database "$db" "$mode" || return
    exec 8>&-
    path=${DB_ROOT%/}/$db
    if [[ -L $path || ( -e $path && ! -d $path ) ]]; then
        _dbms_error 1 "Invalid database directory: $db"
    elif [[ ! -d $path ]]; then
        _dbms_error 2 "Database does not exist: $db"
    elif [[ ! -x $path ]]; then
        _dbms_error 1 "Cannot access database: $db"
    fi
}

_dbms_make_temp() {
    mktemp -- "${1%/}/.tmp.XXXXXXXX"
}

_dbms_remove_temp() {
    if (( $# > 0 )); then
        rm -f -- "$@"
    fi
}

_dbms_replace_file() {
    mv -fT -- "$1" "$2"
}
