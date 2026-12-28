#!/usr/bin/bash

function validate_schema()
{
    if (( $# < 1 )); then
        echo "Schema must contain at least one column" >&2
        return 8
    fi

    local -a schema=("$@")
    local -A column_names=()

    local column
    local name type constraint nullable
    local index=0

    for column in "${schema[@]}"; do

        # Validate the column definition format
        if [[ ! "$column" =~ ^[^:]+:[^:]+:[^:]+:[^:]+$ ||
              "$column" == *$'\n'* ]]; then
            echo "Invalid column definition: $column" >&2
            return 8
        fi

        # Extract column fields
        IFS=: read -r name type constraint nullable <<< "$column"

        # Validate column name
        if ! validate_identifier "$name"; then
            echo "Invalid column name: $name" >&2
            return 8
        fi

        # Validate column type
        if ! validate_type "$type"; then
            echo "Unsupported column type: $type" >&2
            return 5
        fi

        # Check duplicate column names
        if [[ -n "${column_names[$name]:-}" ]]; then
            echo "Duplicate column name: $name" >&2
            return 7
        fi

        column_names["$name"]=1

        # Validate primary key constraint
        if (( index == 0 )); then
            if [[ "$constraint" != "PK" ]]; then
                echo "First column must be a primary key" >&2
                return 7
            fi
        else
            if [[ "$constraint" != "NONE" ]]; then
                echo "Only the first column can be a primary key" >&2
                return 7
            fi
        fi

        # Validate nullable constraint
        if [[ "$nullable" != "NOT_NULL" ]]; then
            echo "All columns must be NOT_NULL" >&2
            return 7
        fi

        index=$((index + 1))
    done

    return 0
}
