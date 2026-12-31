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

---

## Member B — Contract Review

### Approved proposals

Member B approves the following existing proposals:

- Canonical integer format: `^(0|-?[1-9][0-9]*)$`.
- Primary keys cannot be updated.
- Database and table lists return one name per line.
- Shared identifier validator: `validate_identifier name`, returning 0 for valid and 8 for invalid identifiers.
- Lock files are stored outside database folders.
- Lock acquisition order: root lock first, then database lock.
- Table and record operations hold the root lock in shared mode.

### Requested changes

The following changes require Member A's approval before replacing the corresponding sections of the original contract.

#### 1. Storage v1.1

Each database contains a database-level schema registry and individual table files:

```text
$DB_ROOT/<db>/<db>.schema
$DB_ROOT/<db>/<table>.table.schema
$DB_ROOT/<db>/<table>.data
```

Example directory structure:

```text
databases/
├── .root.lock
├── .university.lock
└── university/
    ├── university.schema
    ├── students.table.schema
    ├── students.data
    ├── courses.table.schema
    └── courses.data
```

The database schema registry contains one table per line:

```text
table_name:table_schema_filename:table_data_filename
```

Example:

```text
students:students.table.schema:students.data
courses:courses.table.schema:courses.data
```

The table schema and data formats remain unchanged.

Using `<table>.table.schema` prevents filename conflicts when a database and a table have the same name.

#### 2. Database registry rules

- The database schema registry is the authoritative source for registered tables.
- `create_database` must initialize an empty `<db>.schema` file.
- `create_table` checks the registry to determine whether a table already exists.
- Table creation registers the table only after successfully creating its schema and empty data files.
- `list_tables` reads table names from the database registry.
- `drop_table` removes the table registration and its associated files.
- `get_schema` and all record operations verify that the table is registered before accessing its files.
- Duplicate registry entries are not allowed.
- Registry entries must contain the expected filenames, not arbitrary file paths.
- An unregistered table is considered missing and returns exit code 3 when accessed.
- A registered table with missing schema or data files is considered inconsistent storage and returns exit code 1.
- A missing or malformed database registry returns exit code 1.

#### 3. Orphaned table files

Existing table files without a corresponding database registry entry are considered orphaned files.

When creating an unregistered table:

- Existing orphaned schema files may be overwritten.
- Existing orphaned data files may be overwritten with empty files.
- Old records must not appear in the newly created table.
- Registered tables must never be overwritten by `create_table`.

This behavior may permanently remove orphaned records and requires explicit agreement from both members.

#### 4. Create table interface

Replace:

```bash
create_table db table schema_file
```

With:

```bash
create_table db table column_definition...
```

Each column definition is passed as a separate quoted argument in the existing schema format.

Example:

```bash
schema=(
    "id:int:PK:NOT_NULL"
    "name:string:NONE:NOT_NULL"
)

create_table "$db" "$table" "${schema[@]}"
```

The engine receives the schema using:

```bash
local db="$1"
local table_name="$2"

shift 2

local -a schema=("$@")
```

The UI collects the schema definitions, and the engine validates them and creates the required files.

No temporary schema file is required from the UI.

#### 5. Shared identifier validator

**Owner:** Member B

**Module:** `engine/validation.sh`

Function signature:

```bash
validate_identifier name
```

Database, table and column names must match:

```regex
^[a-zA-Z_][a-zA-Z0-9_]*$
```

| Return code | Meaning                              |
|-------------|------------------------------------- |
| 0           | Valid identifier                     |
| 8           | Invalid identifier or argument count |

- No stdout or stderr output.
- Calling functions provide context-specific error messages.
- `main.sh` must source `engine/validation.sh` before calling functions that depend on it.
- The validator has no dependencies on other engine or UI modules.

Example usage:

```bash
if ! validate_identifier "$db"; then
    echo "Invalid database name" >&2
    return 8
fi
```

#### 6. Schema validation

- A table must contain at least one column.
- Each column definition must contain exactly four fields.
- Column names must be valid identifiers.
- Column names must be unique within a table.
- Supported types are `int` and `string`.
- The first column must have the `PK` constraint.
- All remaining columns must have the `NONE` constraint.
- Every column must have `NOT_NULL`.
- Empty schema fields are not allowed.
- Column definitions cannot contain newline characters.
- Invalid schemas must be rejected before modifying storage files.

#### 7. Record validation

- Every record must contain exactly the number of fields defined in the table schema.
- Every value must match its corresponding column type.
- Empty values are not allowed.
- Primary key values must be unique within a table.
- Primary key values cannot be updated.
- Values cannot contain `|` or newline characters.
- Spaces and literal backslashes must be preserved.
- Record selection uses exact-value comparison, not regular expression matching.
- Invalid records must not modify existing data.

#### 8. Additional exit code rules

The existing exit codes remain unchanged, with the following clarifications:

| Condition                                       | Exit code |
|-------------------------------------------------|-----------|
| Invalid argument count                          | 8         |
| Invalid identifier                              | 8         |
| Missing database                                | 2         |
| Unregistered table                              | 3         |
| Duplicate database or registered<!--  --> table | 4         |
| Unsupported column type                         | 5         |
| Invalid typed value                             | 5         |
| Duplicate primary key                           | 6         |
| Empty required value                            | 7         |
| Incorrect record field count                    | 7         |
| Duplicate column name                           | 7         |
| Invalid schema constraint                       | 7         |
| Primary key update attempt                      | 7         |
| Malformed column definition                     | 8         |
| Updating or deleting a nonexistent record       | 9         |
| Selecting records with no matches               | 0         |
| Missing or malformed database registry          | 1         |
| Registered table with missing files             | 1         |
| Filesystem or I/O failure                       | 1         |

#### 9. Locking requirements

The following table clarifies the locking requirements for each operation:

| Function           | Root lock | Database lock |
|--------------------|-----------|---------------|
| `create_database`  | Exclusive | Exclusive     |
| `list_databases`   | Shared    | None          |
| `connect_database` | Shared    | None          |
| `drop_database`    | Exclusive | Exclusive     |
| `create_table`     | Shared    | Exclusive     |
| `list_tables`      | Shared    | Shared        |
| `get_schema`       | Shared    | Shared        |
| `drop_table`       | Shared    | Exclusive     |
| `insert_record`    | Shared    | Exclusive     |
| `select_records`   | Shared    | Shared        |
| `update_record`    | Shared    | Exclusive     |
| `delete_record`    | Shared    | Exclusive     |

Additional locking rules:

- Always acquire the root lock before the database lock.
- Release locks in reverse order.
- Lock files must not be deleted when dropping a database.
- Lock files must not be truncated or replaced while in use.
- Database and table existence checks must occur under the required locks.
- Primary key uniqueness checks and record insertion must occur under the same exclusive database lock.
- Locks must remain held until the operation completes.
- Locks must be released on both success and failure.

#### 10. Safe registry and data updates

- Database registry modifications must use `mktemp` in the target directory followed by atomic replacement with `mv`.
- Record modifications must follow the same safe-write approach.
- Registry modifications require an exclusive database lock.
- Existing registered data must not be overwritten before the replacement file is successfully prepared.
- Temporary files must be removed on failure.

##### Table creation sequence

1. Validate arguments.
2. Acquire the required locks.
3. Verify database existence.
4. Verify the database registry.
5. Check that the table is not registered.
6. Validate the complete table schema.
7. Create or replace the table schema file.
8. Create an empty table data file.
9. Atomically register the table in the database registry.
10. Release locks.

If creation fails before registration, attempt to remove the newly created table files.

Failed table creation must not leave a registered incomplete table.

##### Table deletion sequence

1. Validate arguments.
2. Acquire the required locks.
3. Verify database and table existence.
4. Atomically remove the table entry from the database registry.
5. Remove the associated schema and data files.
6. Release locks.

If file cleanup fails after removing the registry entry, return exit code 1. Remaining files are considered orphaned files.

Table creation and deletion involve multiple files and do not provide full transaction or crash-durability guarantees.

### Approval status

| Item                           | Member A | Member B |
|--------------------------------|----------|----------|
| Original approved proposals    | Proposed | Approved |
| Storage v1.1                   | Pending  | Proposed |
| Database registry rules        | Pending  | Proposed |
| Orphaned file handling         | Pending  | Proposed |
| Create table interface         | Pending  | Proposed |
| Shared identifier validator    | Proposed | Approved |
| Schema validation rules        | Pending  | Proposed |
| Record validation rules        | Pending  | Proposed |
| Additional exit code rules     | Pending  | Proposed |
| Detailed locking requirements  | Pending  | Proposed |
| Safe registry and data updates | Pending  | Proposed |

All other existing contract rules remain unchanged.

The original contract remains authoritative until both members agree on the requested changes. Once approved, the agreed changes will be integrated into the main contract sections and this review section will be removed.
