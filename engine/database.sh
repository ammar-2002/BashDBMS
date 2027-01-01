# Database lifecycle. No prompts here: results go back as exit codes.

# Usage: create_database <db>
create_database() {
    if (( $# != 1 )); then
        printf 'create_database: expected 1 argument\n' >&2
        return 8
    fi

    local db=$1

    if ! validate_identifier "$db"; then
        printf 'Invalid database name: %s\n' "$db" >&2
        return 8
    fi

    # Subshell: both locks are released automatically when it ends.
    (
        flock -x 9 || exit 1                      # root lock first
        exec 8>>"$DB_ROOT/.$db.lock" || exit 1
        flock -x 8 || exit 1                      # then database lock

        if [[ -e "$DB_ROOT/$db" ]]; then
            printf 'Database already exists: %s\n' "$db" >&2
            exit 4
        fi

        mkdir -- "$DB_ROOT/$db" || exit 1

        # Empty table registry (storage v1.1).
        if ! : > "$DB_ROOT/$db/$db.schema"; then
            rm -rf -- "${DB_ROOT:?}/${db:?}"
            exit 1
        fi
    ) 9>>"$DB_ROOT/.root.lock"
}

# Usage: list_databases    (prints one name per line)
list_databases() {
    if (( $# != 0 )); then
        printf 'list_databases: expected no arguments\n' >&2
        return 8
    fi

    (
        flock -s 9 || exit 1                  # shared lock: readers can overlap

        if [[ ! -r $DB_ROOT || ! -x $DB_ROOT ]]; then
            printf 'Cannot read the storage directory\n' >&2
            exit 1
        fi

        shopt -s nullglob                     # no match gives an empty loop
        for dir in "$DB_ROOT"/*/; do
            name=${dir%/}                     # drop the trailing slash
            name=${name##*/}                  # drop the path before the name
            if validate_identifier "$name"; then
                printf '%s\n' "$name"
            fi
        done
        exit 0
    ) 9>>"$DB_ROOT/.root.lock"
}

# Usage: connect_database <db>    (only checks that it exists)
connect_database() {
    if (( $# != 1 )); then
        printf 'connect_database: expected 1 argument\n' >&2
        return 8
    fi

    local db=$1

    if ! validate_identifier "$db"; then
        printf 'Invalid database name: %s\n' "$db" >&2
        return 8
    fi

    (
        flock -s 9 || exit 1

        if [[ ! -d "$DB_ROOT/$db" ]]; then
            printf 'Database does not exist: %s\n' "$db" >&2
            exit 2
        fi
    ) 9>>"$DB_ROOT/.root.lock"
}

# Usage: drop_database <db>    (the UI must confirm first)
drop_database() {
    if (( $# != 1 )); then
        printf 'drop_database: expected 1 argument\n' >&2
        return 8
    fi

    local db=$1

    if ! validate_identifier "$db"; then
        printf 'Invalid database name: %s\n' "$db" >&2
        return 8
    fi

    (
        flock -x 9 || exit 1                      # root lock first
        exec 8>>"$DB_ROOT/.$db.lock" || exit 1
        flock -x 8 || exit 1                      # then database lock

        if [[ ! -d "$DB_ROOT/$db" ]]; then
            printf 'Database does not exist: %s\n' "$db" >&2
            exit 2
        fi

        # ${var:?} aborts if empty, so this can never become "rm -rf /".
        rm -rf -- "${DB_ROOT:?}/${db:?}" || exit 1
    ) 9>>"$DB_ROOT/.root.lock"
}
