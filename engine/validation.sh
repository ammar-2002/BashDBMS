#!/usr/bin/bash

function validate_identifier()
{
    if (( $# != 1 )); then
        return 8
    fi

    local name="$1"

    if [[ ! "$name" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
        return 8
    fi

    return 0
}

function validate_type()
{
    if (( $# != 1 )); then
        return 8
    fi

    local type="$1"

    case "$type" in
        int|string)
            return 0
            ;;
        *)
            return 5
            ;;
    esac
}

function validate_integer()
{
    if (( $# != 1 )); then
        return 8
    fi

    local value="$1"

    if [[ -z "$value" ||
          "$value" == *"|"* ||
          "$value" == *$'\n'* ]]; then
        return 7
    fi

    if [[ ! "$value" =~ ^(0|-?[1-9][0-9]*)$ ]]; then
        return 5
    fi

    return 0
}

function validate_string()
{
    if (( $# != 1 )); then
        return 8
    fi

    local value="$1"

    if [[ -z "$value" ]]; then
        return 7
    fi

    if [[ "$value" == *"|"* || "$value" == *$'\n'* ]]; then
        return 7
    fi

    return 0
}

function validate_value()
{
    if (( $# != 2 )); then
        return 8
    fi

    local type="$1"
    local value="$2"

    case "$type" in
        int)
            validate_integer "$value"
            return $?
            ;;
        string)
            validate_string "$value"
            return $?
            ;;
        *)
            return 5
            ;;
    esac
}
