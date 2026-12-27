#!/usr/bin/env bash
# Entry point: prepare storage, load modules, start the main menu.

# if (( BASH_VERSINFO[0] < 4 )); then
#     printf 'Error: Bash 4 or later is required.\n' >&2
#     exit 1
# fi

# Work from the script's own folder so every path can be relative.
cd -- "$(dirname -- "${BASH_SOURCE[0]}")" || exit 1

DB_ROOT="${DB_ROOT:-./databases}"

if ! command -v flock >/dev/null 2>&1; then
    printf 'Error: flock is required (package util-linux).\n' >&2
    exit 1
fi

if ! mkdir -p -- "$DB_ROOT"; then
    printf 'Error: cannot create the storage directory.\n' >&2
    exit 1
fi

for module in engine/{validation,schema,storage,database,table,crud}.sh ui/{display,menus}.sh; do
    # shellcheck source=/dev/null
    source "./$module" || exit 1
done

main_menu