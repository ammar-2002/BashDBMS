# Output helpers used by the UI.

print_title() { printf '\n=== %s ===\n' "$1"; }
print_info()  { printf '%s\n' "$*"; }
print_error() { printf 'Error: %s\n' "$*" >&2; }