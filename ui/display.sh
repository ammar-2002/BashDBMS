# Output helpers used by the UI.

print_title() { printf '\n=== %s ===\n' "$1"; }
print_info()  { printf '%s\n' "$*"; }
print_error() { printf 'Error: %s\n' "$*" >&2; }

# Reads "a|b|c" lines from stdin (first line = header) and prints aligned columns.
print_rows() {
    awk -F'|' '
        { line[NR] = $0
          for (i = 1; i <= NF; i++) if (length($i) > width[i]) width[i] = length($i)
          if (NF > cols) cols = NF }
        END {
            for (r = 1; r <= NR; r++) {
                split(line[r], f, "|")
                for (i = 1; i <= cols; i++) printf "%-*s  ", width[i], f[i]
                print ""
                if (r == 1) {
                    for (i = 1; i <= cols; i++) { d = sprintf("%*s", width[i], ""); gsub(/ /, "-", d); printf "%s  ", d }
                    print ""
                }
            }
        }'
}
