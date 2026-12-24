# Bash DBMS — Zero to Hero

**Target:** 5 days × 2 hours × 2 developers = 20 person-hours. Optional day 6 for recovery or enhancements. Assumes both developers know basic Bash, Git and awk.

## Scope

Build a persistent, menu-driven DBMS using Bash and standard Linux utilities, without an external database engine.

- Database: create, list, connect, drop.
- Table: create, list, describe, drop.
- Records: insert, select all/by condition, update, delete.
- Validation: integer/string types, primary key uniqueness, required fields, valid identifiers.
- Persistence, safe file updates, error handling, tests and README.

## Ownership

| Member | Approach | Responsibility |
|---|---|---|
| A | Top-down | Menus, input/output, database lifecycle, integration, README |
| B | Bottom-up | Storage, schema, table lifecycle, CRUD, validation |
| Both | Contract-first | Architecture, interface agreement, review, tests and demo |

A owns database lifecycle to balance the workload; B owns table and record logic. Neither engine module prompts for input.

## Timeline (120 minutes per member per day)

| Day | Member A | Member B | Exit milestone |
|---|---|---|---|
| 1 — Foundation | 25m shared design; 20m Git setup; 55m main/database menus and stubs; 20m review | 25m shared design; 20m storage setup; 55m schema parsing and identifier validation; 20m review | Repository, contract, storage format and menu skeleton ready |
| 2 — Database & tables | 50m create/list/connect/drop database; 50m table menus and schema input; 20m integration | 60m create/list/describe/drop table; 40m type and PK schema validation; 20m integration | Create a database and table through menus |
| 3 — Insert & select | 45m insert form; 45m select/filter UI and formatted output; 30m integration tests | 55m insert and record validation; 45m select all/by equality; 20m tests | Insert valid records, reject invalid ones, display results |
| 4 — Update & delete | 45m update/delete menus and confirmations; 45m error handling and database tests; 30m integration | 50m update with revalidation; 40m delete and atomic rewrite; 30m locking and tests | Full CRUD working end to end |
| 5 — Release | 45m end-to-end tests; 35m README and demo; 20m fixes; 20m shared release | 45m edge-case and persistence tests; 35m fixes; 20m cleanup; 20m shared release | Tested MVP, documented usage, tagged v1.0.0 |

**Optional day 6 (2h each):** finish incomplete acceptance tests first; if all pass, A adds backup/restore and B adds float/UNIQUE support. Transactions, joins, indexes and SQL parsing are out of scope for the five-day MVP.

## Architecture and files

```text
BashDBMS/
├── main.sh
├── ui/                  # A: menus.sh, display.sh
├── engine/
│   ├── database.sh      # A
│   ├── table.sh         # B
│   ├── schema.sh        # B
│   ├── validation.sh    # B
│   ├── storage.sh       # B
│   └── crud.sh          # B
├── databases/           # Runtime data; ignored by Git
├── tests/               # Both
├── docs/contract.md     # Both
├── README.md            # A
└── .gitignore
```

Each database is a directory. Each table has `table.schema` and `table.data` files. Example:

```text
# students.schema (no comment/header in actual file)
id:int:PK:NOT_NULL
name:string:NONE:NOT_NULL

# students.data (no comment/header in actual file)
1|Ahmed Ali
2|Omar Mohamed
```

Schema uses `:`; records use `|`. Reject pipe/newline characters in values. Require exactly one primary key per table. For MVP, all fields are required; no NULL representation is needed. Validate database/table/column names against `^[a-zA-Z_][a-zA-Z0-9_]*$`.

## Shared function contract (agree before coding)

| Function | Arguments | Owner |
|---|---|---|
| `create_database`, `drop_database` | db | A |
| `list_databases` | none | A |
| `connect_database` | db (validate existence; UI tracks selection) | A |
| `create_table` | db, table, schema_file | B |
| `list_tables` | db | B |
| `get_schema`, `drop_table` | db, table | B |
| `insert_record` | db, table, values... | B |
| `select_records` | db, table, optional column and value | B |
| `update_record` | db, table, PK value, column, new value | B |
| `delete_record` | db, table, PK value | B |

- Pass values as quoted arguments, not shell code; never use `eval` on user input.
- Successful read/list functions print raw results to stdout; mutation functions are silent on success. Errors go to stderr.
- Exit codes: 0 success; 1 I/O/general failure; 2 database missing; 3 table missing; 4 already exists; 5 invalid type; 6 duplicate PK; 7 constraint violation; 8 invalid argument; 9 record not found.
- `DB_ROOT` is an absolute path initialized by `main.sh`; tests override it with a temporary directory.
- Use a stable lock file for each database (outside its deletable directory); serialize mutations, including validation and write, under that lock. Coordinate reads with shared locks. Protect database creation/deletion using a consistent root-lock protocol. Use `mktemp` in the target directory and `mv` for atomic record rewrites; clean up temporary files on failure. Do not claim full transaction or crash-durability guarantees.

## Git and daily workflow

1. A initializes the repo, both approve the contract, and create short-lived branches from `main`.
2. A uses temporary UI stubs until B's engine functions are ready. Keep stubs separate from production files.
3. Each member implements and tests owned tasks; commit small changes (`feat:`, `fix:`, `test:`, `docs:`).
4. Integrate daily through pull requests and mutual review. Run `bash -n` on scripts and ShellCheck if installed.
5. Never commit runtime databases or test artifacts. Keep sample fixtures under `tests/`.

## Release acceptance checklist

- [ ] Fresh clone runs with `bash main.sh` and initializes storage.
- [ ] Create/list/connect/drop databases; reject invalid and duplicate names.
- [ ] Create/list/describe/drop tables; reject malformed schemas and duplicate columns.
- [ ] Insert valid records; reject wrong types, missing fields, extra fields and duplicate PKs.
- [ ] Select all or filter by exact column value; handle empty results.
- [ ] Update/delete by PK; handle missing records and reject invalid updates.
- [ ] Preserve spaces and literal backslashes in strings; reject unsupported delimiters/newlines.
- [ ] Data survives restart; failed updates leave original data unchanged.
- [ ] Destructive actions require UI confirmation; concurrent writes do not lose records or create duplicate PKs.
- [ ] Tests use isolated temporary storage and pass; README explains setup, commands and limitations.
- [ ] Both members review final code and demonstrate create → insert → select → update → delete → restart.

**Definition of done:** all acceptance checks pass, no production stubs remain, main is stable and the release is tagged. Five days is an aggressive estimate, not a guarantee; use the optional day if integration or safety checks need more time.
