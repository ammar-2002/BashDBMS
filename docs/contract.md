# Shared Contract

Both members follow this file. Any change needs agreement from both.
Items marked **(proposed)** need Member B's approval before use.

## General rules

- Engine functions never prompt. Only `ui/` reads user input.
- Successful reads print raw results to stdout. Successful changes are silent.
- Errors go to stderr. Functions use `return`, never `exit`.
- Quote all arguments. Never use `eval` or run user input as code.
- `DB_ROOT` is set by `main.sh`, default `./databases`. Tests may override it.

## Names

Database, table and column names must match `^[a-zA-Z_][a-zA-Z0-9_]*$`.

## Storage

```text
$DB_ROOT/<db>/<table>.schema
$DB_ROOT/<db>/<table>.data
```

Schema, one column per line, `name:type:constraint:nullable`:

```text
id:int:PK:NOT_NULL
name:string:NONE:NOT_NULL
```

Data, one record per line, in schema order:

```text
1|Ahmed Ali
```

- The first column is the only primary key.
- Types: `int` and `string`.
- `int`: optional `-`, no leading zeros, so `^(0|-?[1-9][0-9]*)$` **(proposed)**
- All fields are required.
- Values cannot contain `|` or newlines. Spaces and backslashes are kept as typed.
- The primary key cannot be updated **(proposed)**

## Functions

| Function           | Arguments                    | stdout on success                | Owner |
| ------------------ | ---------------------------- | -------------------------------- | ----- |
| `create_database`  | db                           | none                             | A     |
| `list_databases`   | none                         | one name per line **(proposed)** | A     |
| `connect_database` | db                           | none (checks it exists)          | A     |
| `drop_database`    | db                           | none                             | A     |
| `create_table`     | db table schema_file         | none                             | B     |
| `list_tables`      | db                           | one name per line **(proposed)** | B     |
| `get_schema`       | db table                     | schema lines                     | B     |
| `drop_table`       | db table                     | none                             | B     |
| `insert_record`    | db table value...            | none                             | B     |
| `select_records`   | db table [column value]      | matching data lines              | B     |
| `update_record`    | db table pk column new_value | none                             | B     |
| `delete_record`    | db table pk                  | none                             | B     |

`schema_file` is a temporary file in the schema format, created and removed by the UI **(proposed)**.

An empty list or an empty result is success (exit 0, no output).

## Shared helper **(proposed)**

| Function              | Arguments | Returns            | Owner |
| --------------------- | --------- | ------------------ | ----- |
| `validate_identifier` | name      | 0 valid, 8 invalid | B     |

## Exit codes

| Code | Meaning                |
| ---- | ---------------------- |
| 0    | Success                |
| 1    | I/O or general failure |
| 2    | Database missing       |
| 3    | Table missing          |
| 4    | Already exists         |
| 5    | Invalid type           |
| 6    | Duplicate primary key  |
| 7    | Constraint violation   |
| 8    | Invalid argument       |
| 9    | Record not found       |

## Locking and safe writes

- `flock` is required. Reads use shared locks, changes use exclusive locks.
- Lock files live outside database folders **(proposed)**:
  - `$DB_ROOT/.root.lock` for creating, listing and dropping databases
  - `$DB_ROOT/.<db>.lock` for work inside one database
- Lock order: root lock first, then database lock **(proposed)**
- Table and record functions hold the root lock in shared mode, so a database cannot be dropped while in use **(proposed)**
- Rewrite files with `mktemp` in the target folder, then `mv`. Remove temporary files on failure.
- No transaction or crash-durability guarantees.
