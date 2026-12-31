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
