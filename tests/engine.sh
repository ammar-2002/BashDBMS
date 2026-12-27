#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=engine/crud.sh
source "$project_dir/engine/crud.sh"

workspace=$(mktemp -d)
trap 'rm -rf -- "$workspace"' EXIT
export DB_ROOT=$workspace/storage
mkdir -p "$DB_ROOT/demo" "$DB_ROOT/empty"
schema=$workspace/schema
output=$workspace/stdout
errors=$workspace/stderr
assertions=0

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    return 1
}

expect_status() {
    local expected=$1 actual=0
    shift
    "$@" > "$output" 2> "$errors" || actual=$?
    [[ $actual == "$expected" ]] || fail "$1 returned $actual, expected $expected"
    if (( expected == 0 )); then
        [[ ! -s $errors ]] || fail "$1 wrote to stderr on success"
    else
        [[ -s $errors && ! -s $output ]] || fail "$1 did not report its error on stderr"
    fi
    assertions=$((assertions + 1))
}

expect_output() {
    local expected=$1
    shift
    expect_status 0 "$@"
    printf '%s' "$expected" | cmp -s - "$output" || fail "unexpected stdout from $1"
    assertions=$((assertions + 1))
}

expect_clean() {
    [[ -z $(find "$DB_ROOT" -name '.tmp.*' -print) ]] || fail 'temporary files remain'
    assertions=$((assertions + 1))
}

expect_output '' list_tables empty
(
    cd -- "$project_dir/engine"
    expect_output '' bash -c 'source crud.sh; list_tables empty'
)
mkfifo -- "$DB_ROOT/.locks/blocked.lock"
expect_status 1 list_tables blocked
rm -- "$DB_ROOT/.locks/blocked.lock"
expect_status 2 list_tables missing
expect_status 3 get_schema demo missing
expect_status 3 drop_table demo missing
expect_status 8 list_tables '../demo'
expect_status 8 create_table demo 'bad/name' "$schema"
expect_status 1 create_table demo records "$schema"

for invalid in '' 'id:int:NONE:NOT_NULL' 'id:int:PK:NULL' \
    'id:float:PK:NOT_NULL' '1id:int:PK:NOT_NULL' 'id:int:PK:NOT_NULL:' \
    'id:int:PK:NOT_NULL\nid:string:NONE:NOT_NULL' \
    'id:int:PK:NOT_NULL\nother:string:PK:NOT_NULL' \
    'id:int:PK:NOT_NULL\n\n'; do
    printf '%b' "$invalid" > "$schema"
    expect_status 8 create_table demo records "$schema"
done
printf 'id:int:PK:NOT_NULL\0\n' > "$schema"
expect_status 8 create_table demo records "$schema"
expect_output '' list_tables demo
expect_clean

schema_text=$'id:int:PK:NOT_NULL\nname:string:NONE:NOT_NULL\n'
printf '%s' "$schema_text" > "$schema"
(
    _dbms_replace_file() {
        if [[ $2 == *.schema ]]; then
            printf 'simulated schema publication failure\n' >&2
            return 1
        fi
        mv -fT -- "$1" "$2"
    }
    expect_status 1 create_table demo records "$schema"
    [[ ! -e $DB_ROOT/demo/records.data ]] || fail 'partial table was left behind'
)
expect_clean
expect_output '' create_table demo records "$schema"
expect_status 4 create_table demo records "$schema"
expect_output $'records\n' list_tables demo
expect_output "$schema_text" get_schema demo records
expect_output '' select_records demo records
expect_status 2 insert_record missing records 1 name
expect_status 3 insert_record demo missing 1 name
expect_status 8 insert_record demo
expect_status 5 insert_record demo records 12x name
expect_status 7 insert_record demo records 1
expect_status 7 insert_record demo records 1 name extra
expect_status 7 insert_record demo records 1 ''
expect_status 7 insert_record demo records 1 'bad|name'
expect_status 7 insert_record demo records 1 $'bad\nname'
expect_status 7 insert_record demo records 1 $'bad\rname'

literal='  a.*[b]\q  '
expect_output '' insert_record demo records 1 "$literal"
expect_output '' insert_record demo records 10 plain
expect_output '' insert_record demo records -2 plain
expect_status 6 insert_record demo records 1 different
expect_output "1|$literal"$'\n' select_records demo records name "$literal"
expect_output $'10|plain\n-2|plain\n' select_records demo records name plain
expect_output '' select_records demo records name '.*'
expect_output '' select_records demo records name '$(exit 77)'
expect_output "1|$literal"$'\n' select_records demo records id 1
expect_status 8 select_records demo records unknown plain
expect_status 8 select_records demo records 'bad-column' plain
expect_status 8 select_records demo records name
expect_status 2 select_records missing records
expect_status 3 select_records demo missing

original="1|$literal"$'\n10|plain\n-2|plain\n'
expect_status 5 update_record demo records 1 id invalid
expect_status 6 update_record demo records 1 id 10
expect_status 7 update_record demo records 1 name ''
expect_status 8 update_record demo records 1 missing value
expect_status 9 update_record demo records 404 name missing
(
    _dbms_replace_file() {
        printf 'simulated data replacement failure\n' >&2
        return 1
    }
    expect_status 1 update_record demo records 1 name modified
    expect_status 1 delete_record demo records 10
)
expect_output "$original" select_records demo records
expect_clean
expect_output '' update_record demo records 1 id 1
expect_output '' update_record demo records 1 id 2
expect_output '' update_record demo records 10 name 'changed \ name'
expect_status 9 delete_record demo records 1
expect_output '' delete_record demo records 10

# Source a fresh engine in another process, from another working directory.
(
    cd -- "$workspace"
    expect_output "2|$literal"$'\n-2|plain\n' bash -c \
        'source "$1"; select_records demo records' _ "$project_dir/engine/crud.sh"
)
expect_clean

expect_output '' create_table demo concurrent "$schema"
pids=()
for id in {1..16}; do
    insert_record demo concurrent "$id" "name $id" &
    pids+=("$!")
done
for pid in "${pids[@]}"; do
    wait "$pid" || fail 'concurrent insertion failed'
done
select_records demo concurrent > "$output"
[[ $(wc -l < "$output") -eq 16 ]] || fail 'concurrent insertions lost records'
for id in {1..16}; do
    expect_output "$id|name $id"$'\n' select_records demo concurrent id "$id"
done

pids=()
for attempt in {1..12}; do
    insert_record demo concurrent 99 "attempt $attempt" 2> "$workspace/error.$attempt" &
    pids+=("$!")
done
winners=0
duplicates=0
for pid in "${pids[@]}"; do
    status=0
    wait "$pid" || status=$?
    case $status in
        0) winners=$((winners + 1)) ;;
        6) duplicates=$((duplicates + 1)) ;;
        *) fail "unexpected status $status from concurrent duplicate attempt" ;;
    esac
done
[[ $winners == 1 && $duplicates == 11 ]] || fail 'duplicate PK check was not serialized'
select_records demo concurrent id 99 > "$output"
[[ $(wc -l < "$output") -eq 1 ]] || fail 'concurrent duplicate PK was stored'
expect_clean

expect_output '' drop_table demo records
expect_status 3 get_schema demo records
expect_output '' drop_table demo concurrent
expect_output '' list_tables demo
[[ -f $DB_ROOT/.locks/.root.lock && -f $DB_ROOT/.locks/demo.lock ]] ||
    fail 'stable lock files are missing'
printf 'Engine tests passed (%s assertions plus concurrency and fixture checks).\n' "$assertions"
