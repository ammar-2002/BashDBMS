#!/usr/bin/env bash
# Database lifecycle tests. Run: bash tests/database.sh

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." || exit 1
source ./engine/validation.sh || exit 1
source ./engine/database.sh || exit 1

DB_ROOT=$(mktemp -d) || exit 1           # isolated storage
trap 'rm -rf -- "$DB_ROOT"' EXIT         # cleanup, even if the script stops early

passed=0 failed=0

# Usage: check <description> <expected_code> <command...>
check() {
    local description=$1 expected=$2 actual
    shift 2
    "$@" >/dev/null 2>&1
    actual=$?

    if (( actual == expected )); then
        passed=$((passed + 1))
    else
        failed=$((failed + 1))
        printf 'FAIL: %s (expected %s, got %s)\n' "$description" "$expected" "$actual"
    fi
}

check "empty list succeeds"        0 list_databases
check "empty list prints nothing"  0 test -z "$(list_databases)"

check "create"                     0 create_database shop
check "registry is created"        0 test -f "$DB_ROOT/shop/shop.schema"
check "duplicate"                  4 create_database shop
check "starts with a digit"        8 create_database 1abc
check "directory traversal"        8 create_database ../x
check "space in name"              8 create_database "a b"
check "empty name"                 8 create_database ""
check "missing argument"           8 create_database

check "second database"            0 create_database school
check "list is correct"            0 test "$(list_databases)" = $'school\nshop'

check "connect"                    0 connect_database shop
check "connect missing"            2 connect_database nope
check "connect invalid"            8 connect_database ../x

check "drop"                       0 drop_database shop
check "folder is gone"             1 test -e "$DB_ROOT/shop"
check "other database survives"    0 test -d "$DB_ROOT/school"
check "drop missing"               2 drop_database shop
check "drop invalid"               8 drop_database ..

printf '%d passed, %d failed\n' "$passed" "$failed"
(( failed == 0 ))
