# Bash DBMS

A menu-driven Database Management System written in Bash, using standard Linux utilities and no external database engine.

> **Status:** work in progress. The features below describe the planned MVP.

## Planned features

- **Databases:** create, list, connect, drop
- **Tables:** create, list, describe, drop
- **Records:** insert, select (all or by exact value), update, delete
- **Validation:** `int` and `string` types, primary key uniqueness, required fields, safe names

## Requirements

- Linux with Bash 4 or later
- `flock` (from `util-linux`)

## Usage

```bash
bash main.sh
```

## Project structure

```text
main.sh        Entry point
ui/            Menus, prompts, output formatting
engine/        Database, table, schema, validation, storage, CRUD logic
databases/     Runtime data (ignored by Git)
tests/         Tests and fixtures
docs/          Assignment, plan, shared function contract
```

## Storage format

Each database is a directory. Each table has two files:

```text
students.schema              students.data
id:int:PK:NOT_NULL           1|Ahmed Ali
name:string:NONE:NOT_NULL    2|Omar Mohamed
```

The first column is always the primary key.

## Limitations

- Values cannot contain `|` or newlines.
- All fields are required.
- No SQL, joins, indexes, transactions or GUI.

## Team

- **Member A (Mahmoud):** menus, database lifecycle, integration, documentation
- **Member B (Ammar):** storage, schema, tables, validation, records
