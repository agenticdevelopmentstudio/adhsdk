---
title: "SQLite Database"
type: ingredient
language: en
license: MIT
summary: "apt_local's SQLite helper: open a database file at a path the caller gives (or read-only, None when it is missing), apply numbered migrations per namespace, each committed in its own transaction and recorded in a ledger table that leaves PRAGMA user_version alone, and a UTC clock the caller can replace."
platforms:
  - python
tags:
  - sqlite
  - migrations
  - database
  - python
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
id: 14853ef3-f4a2-428d-b77a-749bc5f001c5
version: 2.0.1
status: draft
created: 2026-12-30
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# SQLite Database

A SQLite helper for local tools: open a database file at a path the caller gives, and apply numbered migrations per namespace.
## Overview

`apt_local` (package `apt-local`, `packages/local/`) is a Python package that uses only the standard library, runs on Python 3.9 and later, and is imported from the checkout by putting `packages/local/src` on `sys.path`. This ingredient is its SQLite helper, in three modules:

- **`apt_local/database.py`**: `open_database(path)` opens a database for reading and writing, creating the file and its parent directories; `open_database_readonly(path)` opens one that can only be read, and returns `None` when nothing is at the path. Both return a `sqlite3.Connection` whose rows are `sqlite3.Row`.
- **`apt_local/migrations.py`**: `apply_migrations(conn, namespace, migrations, clock=None)` applies a namespace's numbered migrations in order, each in a transaction of its own that the helper commits, and records each one in a ledger table in the same file. `schema_version(conn, namespace)` reads a namespace's version and `migration_history(conn, namespace)` its ledger rows. A migration is a `Migration(number, apply)`, where `apply` is a function that takes the connection.
- **`apt_local/clock.py`**: `utc_now()` returns the current time as an ISO-8601 UTC string. It is the clock `apply_migrations` uses when the caller gives none.

Several tools can keep their tables in one file: each takes a namespace of its own, and a namespace's version is independent of every other namespace's and of `PRAGMA user_version`, which the helper never reads or writes. The path always comes from the caller; the helper reads no setting, no environment variable and no home directory.
## Behavioral Requirements

**Package**

- **stdlib-only**: Every module under `src/apt_local/` MUST import only the standard library and `apt_local` itself.
- **python-3-9**: The package MUST import and run under Python 3.9; `pyproject.toml` declares `requires-python = ">=3.9"` and no dependency.
- **no-install**: `import apt_local` MUST work with `packages/local/src` on `sys.path` and nothing installed.

**Opening**

- **path-from-caller**: Both open functions MUST use the path the caller passes (a `str` or a `pathlib.Path`) and MUST read no path from a setting, an environment variable or the user's home directory.
- **open-creates**: `open_database` MUST create the file's missing parent directories, at any depth, and the file itself.
- **open-leaves-existing**: `open_database` on an existing database MUST leave its tables, its rows and its `PRAGMA user_version` as they were.
- **rows-by-name**: A connection from either open function MUST return rows whose values are read by column name (`sqlite3.Row`).
- **no-pragma**: Neither open function sets a pragma: `foreign_keys`, `journal_mode` and the rest stay as SQLite gives them.
- **lock-timeout**: Both open functions MUST wait up to `timeout` seconds for another connection's lock before failing; the default is `DEFAULT_TIMEOUT`, 60 seconds.
- **readonly-missing**: `open_database_readonly` MUST return `None` when nothing is at the path, and MUST create neither the file nor a directory.
- **readonly-refuses-writes**: A connection from `open_database_readonly` MUST refuse every statement that writes (`sqlite3.OperationalError`) and MUST leave the file's bytes as they were.
- **readonly-any-path**: `open_database_readonly` MUST open a path that holds spaces, `?`, `#` or `%`, and a relative path, as the same file `open_database` opens.
- **not-a-database**: Either open function MUST raise `sqlite3.DatabaseError` at once, with the connection closed, when the path holds something that is not a SQLite database (a directory, a file of other bytes), not at the caller's first query.

**Migrations**

- **numbered-from-one**: A namespace's migrations MUST be numbered 1, 2, 3 and so on with no gap and no repeat. `apply_migrations` MUST refuse any other list (`MigrationListError`) before it reads or writes the database. The list may be given in any order; migrations are applied by number.
- **apply-in-order**: `apply_migrations` MUST run each migration numbered above the namespace's recorded version, lowest first, and MUST run no other. It returns the numbers it applied, in order.
- **ledger**: Each applied migration MUST be recorded as one row (`namespace`, `version`, `applied_at`) of the table `apt_local_migrations` in the same file, created (`CREATE TABLE IF NOT EXISTS`) inside the first migration's transaction. The helper writes a migration's row in the migration's transaction once the migration has returned and the helper has released its savepoint, with the time its clock gave, and commits it with the migration's changes. The ledger is the only table the helper creates or writes. A namespace's version is its highest `version` there, and 0 when it has none or the table is absent.
- **namespaces-apart**: Applying one namespace's migrations MUST leave every other namespace's rows as they were. Two namespaces may use the same numbers.
- **never-user-version**: The helper MUST never read or write `PRAGMA user_version`.
- **one-transaction-each**: Each migration MUST run in a transaction of its own, begun with `BEGIN IMMEDIATE`, that holds the migration's changes and its ledger row, and the helper MUST commit it. What was applied stays in the file when the caller never commits.
- **failure-rolls-back**: When a migration raises, the helper MUST run `ROLLBACK` while a transaction is still open, record nothing for it in this attempt and run no later migration; for a migration that keeps to migration-must-not-commit it MUST also leave the namespace at the version before it (what one that does not keep to it leaves is as migration-must-not-commit says); and, unless that rollback then fails with the transaction still open or raises something that is not an `Exception` (both below), the migration's own exception object MUST reach the caller, with no error of the helper's put in its place, whatever the migration did before it raised short of closing the connection (migration-must-not-commit). The helper chains nothing to it, except that when its `ROLLBACK` raised an `Exception` and yet left no transaction open, that error may be the exception's `__context__`. For a migration that keeps to migration-must-not-commit, that rollback takes all of its changes, its schema statements included, out of the file (unless the caller set `journal_mode=OFF`, see Edge Cases). Migrations applied earlier in the call stay applied. Whatever fails once the helper has begun a migration's transaction, with any exception (in the migration, the helper's release of its savepoint, the clock, the ledger row, the commit or the helper's own rollback; `KeyboardInterrupt` included), the helper MUST run `ROLLBACK` while a transaction is still open before the exception reaches the caller, so no transaction is left open (what lock SQLite then holds on the file follows the connection's `locking_mode`); which exception reaches the caller, and what is recorded, are as these rules say. One case is not covered: a `KeyboardInterrupt` (or what another signal handler raises) that Python delivers in the helper's own code outside its attempt, for example as `BEGIN IMMEDIATE` returns or in the helper's handler before its `ROLLBACK` runs, reaches the caller as itself with no rollback run, and the transaction may still be open (`conn.in_transaction` says). Apart from that, only a rollback that itself fails can leave a transaction open, and what reaches the caller then is as follows. When the helper's rollback fails with an `Exception` and the transaction is still open, an `Exception` that is not a `MigrationTransactionError` reaches the caller as `MigrationTransactionError` saying that rolling back failed and that the transaction may still be open, with that exception as its cause and the rollback's failure as its context; a `MigrationTransactionError` whose text already says the transaction may still be open goes on as itself, and any other (one saying the helper's release of its savepoint failed, or one the migration raised) reaches the caller as a new `MigrationTransactionError`, with the original's cause as its cause and the original as its context, whose message MUST contain, for a release error, that the migration returned, that the helper's release of its savepoint then failed and that anything already committed is not undone, and, for one the migration raised, that error's message; and, for either, the error the helper's `ROLLBACK` raised, that its transaction may still be open, and what it holds (below); any other exception (a `KeyboardInterrupt`, `SystemExit`) reaches the caller as itself, the rollback's failure as its context, and no `MigrationTransactionError` then says the transaction may still be open, though it may be. An exception from the helper's rollback that is not an `Exception` (a `KeyboardInterrupt` or `SystemExit` raised during the `ROLLBACK`) MUST reach the caller as itself, with the original exception as its context, never caught, replaced or turned into an `Exception`; the transaction may then still be open. Once the helper has begun a migration's transaction, a `MigrationTransactionError` of the helper's that reaches the caller while the connection has a transaction open says the transaction may still be open, and one that reaches the caller with no transaction open never says so (one the migration raised says what its text says); a rollback that fails with an `Exception` and yet leaves no transaction open lets the exception object reach the caller, the rollback's error as its `__context__`. An error that says the transaction may still be open MUST NOT say that anything was or was not recorded, since the failure may be the helper's own `COMMIT`, after its ledger row was written in that transaction: it MUST say that whatever the transaction holds (any work of the migration's, and its ledger row if the helper had written it) is still in it, uncommitted, and that the caller must roll it back or commit it. It MUST name only what the helper observed: the exception that ended its attempt, the error its `ROLLBACK` raised and, for a release error, that the migration returned. It MUST NOT say that a migration ran or failed when the helper did not run it: when another connection applied the number first, none ran, and the error names no migration as having run or failed. Only an error that reaches the caller with no transaction open says this attempt recorded nothing.
- **too-new**: When the namespace's recorded version is higher than the highest migration given, `apply_migrations` MUST raise `SchemaTooNewError`, whose message names both numbers, and MUST change nothing in the file.
- **no-open-transaction**: `apply_migrations` MUST refuse a connection that already has a transaction open (`MigrationTransactionError`), and MUST leave that transaction as it was, neither committed nor rolled back: the helper's commit would commit the caller's work with it.
- **migration-must-not-commit**: A migration MUST NOT commit, roll back, run `executescript` (which commits before it runs), release the helper's savepoint or close the connection; one that closes it gets the closed connection's `sqlite3.ProgrammingError` from the helper's next statement in place of its own exception or the helper's error. The helper does not detect whether a migration did any of these and makes no claim about what such a migration committed. For such a migration the helper's `ROLLBACK` can undo only what is still uncommitted: what the migration committed, and what another connection did meanwhile (for example applying the same number, whose ledger row then stays, as in Two processes migrating at once), stays in the file, and the namespace's version and the ledger are whatever that leaves them. When such a migration then raises, its own exception reaches the caller as failure-rolls-back says, after the helper's `ROLLBACK` of whatever is still open, and this attempt records nothing. When such a migration returns, the helper's `RELEASE` of its savepoint fails, and whatever it raises (any `Exception`: SQLite's `sqlite3.OperationalError`, a `sqlite3.DatabaseError` from an authorizer of the caller's that denies it, a `MemoryError`) the helper MUST raise `MigrationTransactionError` with the release's failure as its cause, run `ROLLBACK` while a transaction is still open, and record nothing for this attempt. The error MUST state only what the helper observed and did: that its release of its savepoint failed after the migration returned, naming causes only as examples (for example because the migration committed, rolled back, ran `executescript` or released it; the release can also fail with the savepoint still there, for example when a progress handler of the caller's interrupts it), that this attempt recorded nothing for the migration, that the helper runs `ROLLBACK` when a transaction is still open, and that anything already committed is not undone; when that rollback fails too and the transaction is still open, the error that reaches the caller is the one failure-rolls-back describes for a release error whose transaction may still be open. It MUST NOT claim whether the migration committed, MUST NOT promise that what the rollback took is gone from the file (under the caller's `journal_mode=OFF` SQLite's rollback is undefined), and MUST NOT say that the migration is not recorded as applied: another connection may have applied the same number meanwhile, and its row is then in the ledger. An exception from the release that is not an `Exception` (`KeyboardInterrupt`, `SystemExit`) MUST reach the caller as itself after that rollback, unless the rollback itself raises something that is not an `Exception`, which then reaches the caller instead (failure-rolls-back). A migration that removes the helper's savepoint and then opens a savepoint of the same name again is not detected: the release then succeeds, and what follows is undefined (see the design decision on a release that fails).
- **namespace-name**: A namespace MUST be a non-empty string; anything else is refused with `ValueError` before the database is touched.

**Clock**

- **utc-iso**: `utc_now()` MUST return a string that `datetime.fromisoformat` reads as a time in UTC and that ends `+00:00`.
- **caller-clock**: `apply_migrations` MUST record as each migration's `applied_at` the value its `clock` returned for that migration, called once for each migration that returns and whose savepoint the helper releases (one whose ledger row or commit then fails included); with no `clock` it uses `utc_now`.
- **clock-returns-text**: A `clock` that returns anything but a non-empty string MUST fail that migration with `TypeError`, handled like any other failure (failure-rolls-back).
## Appearance

Not applicable: this is a library with no rendered surface.
## States

Not applicable as a visual-state table. A namespace's only state is its recorded version: 0 (never migrated), then the number of its last applied migration.
## Accessibility

Not applicable: this is a library with no rendered surface.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| sqlite-database-001 | open-creates, rows-by-name | `open_database` on `<tmp>/a/b/c/x.db`, nothing there | the directories and the file exist; a selected row reads by column name |
| sqlite-database-002 | open-leaves-existing | a database with one table, one row and `user_version` 9 | the table, the row and 9 after `open_database` |
| sqlite-database-003 | readonly-missing | `open_database_readonly` on `<tmp>/none/x.db` | `None`; `<tmp>/none` does not exist |
| sqlite-database-004 | readonly-refuses-writes | `INSERT` and `CREATE TABLE` on a read-only connection | `sqlite3.OperationalError`; the file's bytes are unchanged |
| sqlite-database-005 | readonly-any-path | a file named `my data #1?.db` | opens, and reads the row written through `open_database` |
| sqlite-database-006 | not-a-database | a file holding `not a database, just text` repeated | `sqlite3.DatabaseError` from the open call |
| sqlite-database-007 | apply-in-order, ledger | new database, namespace `a`, migrations 1, 2, 3 | they run in the order 1, 2, 3; `schema_version` is 3; the call returns `[1, 2, 3]` |
| sqlite-database-008 | apply-in-order | the same call again | runs none; returns `[]`; the ledger rows are the same |
| sqlite-database-009 | apply-in-order | migrations 1 to 4 on a namespace at 3 | runs only 4; returns `[4]` |
| sqlite-database-010 | namespaces-apart | namespace `a` at 2 and `b` at 5; `a` gains migration 3 | `a` is 3, `b` is 5 |
| sqlite-database-011 | never-user-version | `user_version` 9, then migrations | `user_version` is 9; on a new database it stays 0 |
| sqlite-database-012 | failure-rolls-back | migration 2 of 3 creates a table, inserts a row, then raises `RuntimeError` | `RuntimeError` reaches the caller; version 1; no such table; migration 3 never ran |
| sqlite-database-013 | numbered-from-one | numbers 1, 3; numbers 1, 2, 2; numbers 2, 3 | `MigrationListError` each time; no migration ran and the file has no ledger table |
| sqlite-database-014 | too-new | namespace at 3, migrations 1 and 2 given | `SchemaTooNewError` naming 3 and 2; the file is unchanged |
| sqlite-database-015 | one-transaction-each | apply, then close without committing, then reopen | the tables and the version are there |
| sqlite-database-016 | caller-clock | a clock returning `2026-01-02T03:04:05+00:00` | that string is the migration's `applied_at` |
| sqlite-database-017 | utc-iso | `utc_now()` | parses with `datetime.fromisoformat`, offset zero, ends `+00:00` |
| sqlite-database-018 | migration-must-not-commit | a migration that calls `conn.commit()` | `MigrationTransactionError`; the namespace's version is unchanged |
| sqlite-database-019 | failure-rolls-back | a migration whose `INSERT` breaks a `UNIQUE ON CONFLICT ROLLBACK` column | that `sqlite3.IntegrityError` reaches the caller; version 0; nothing recorded; no transaction open |
| sqlite-database-020 | failure-rolls-back, migration-must-not-commit | a migration that creates a table, calls `conn.commit()`, then raises `RuntimeError` | that `RuntimeError` reaches the caller as itself, with nothing chained to it; no ledger row for it; no transaction open; the table it committed remains |
| sqlite-database-021 | failure-rolls-back, migration-must-not-commit | connection A's migration 1 commits; connection B applies migration 1 of the same namespace to completion; then A's migration raises `RuntimeError` | A's caller gets that `RuntimeError` itself; B returns `[1]`; the ledger holds one row, B's, its `applied_at` text |
| sqlite-database-022 | migration-must-not-commit | the same race, with A's migration returning after B is done | A's caller gets `MigrationTransactionError` saying the helper's release of its savepoint failed and that this attempt recorded nothing for it, and not that it is not recorded as applied nor that what it committed may remain; B returns `[1]`; the ledger holds one row, B's |
| sqlite-database-023 | ledger | migrations 1 and 2, each creating a table, applied to a new database | the file holds `apt_local_migrations` and the two tables, and no other table |
| sqlite-database-024 | failure-rolls-back, migration-must-not-commit | a migration creates a table, calls `conn.commit()`, then raises `KeyboardInterrupt` | that `KeyboardInterrupt` reaches the caller itself; version 0; nothing recorded; no transaction open |
| sqlite-database-025 | migration-must-not-commit | a migration creates a table, calls `conn.rollback()`, then returns | `MigrationTransactionError` saying the helper's release of its savepoint failed; version 0; no table in the file |
| sqlite-database-026 | failure-rolls-back, migration-must-not-commit | the table `t` exists; a migration rolls back, inserts a row into `t`, calls `conn.commit()`, then raises `RuntimeError` | that `RuntimeError` reaches the caller itself; version 0; nothing recorded; no transaction open; the row stays in `t` |
| sqlite-database-027 | failure-rolls-back | a migration rolls back, creates the table `kept`, then raises `ValueError` | that `ValueError` reaches the caller itself; version 0; nothing recorded; no transaction open; `kept` stays |
| sqlite-database-028 | migration-must-not-commit | a migration rolls back, creates the table `kept`, then returns | `MigrationTransactionError` saying that the helper's release of its savepoint failed and that anything already committed is not undone, with no claim about whether it committed; version 0; nothing recorded; no transaction open; `kept` stays |
| sqlite-database-029 | one-transaction-each | a connection with no transaction open and an unfinished `SELECT` cursor, then a migration 1 that creates the table `a` | returns `[1]`; version 1; `a` is in the file |
| sqlite-database-030 | failure-rolls-back, migration-must-not-commit | a migration calls `conn.commit()`; another connection then takes the file's write lock; then the migration raises `RuntimeError` | that `RuntimeError` reaches the caller as itself, with nothing chained to it; version 0; nothing recorded; no transaction open |
| sqlite-database-031 | migration-must-not-commit | a migration that calls `conn.executescript` with a `CREATE TABLE` and an `INSERT` | `MigrationTransactionError` saying the helper's release of its savepoint failed; version 0; no transaction open |
| sqlite-database-032 | failure-rolls-back, migration-must-not-commit | a migration creates a table, calls `conn.commit()`, inserts a row into it, then raises `RuntimeError` | that `RuntimeError` reaches the caller itself; version 0; nothing recorded; no transaction open |
| sqlite-database-033 | migration-must-not-commit | a migration creates a table, runs `RELEASE apt_local_migration`, then returns | `MigrationTransactionError` saying the helper's release of its savepoint failed after the migration returned, naming causes only as examples; version 0; the table is not in the file; no transaction open |
| sqlite-database-034 | failure-rolls-back, migration-must-not-commit | a migration creates a table, commits, runs `SAVEPOINT apt_local_migration`, then raises `RuntimeError` | that `RuntimeError` reaches the caller as itself; version 0; nothing recorded; no transaction open |
| sqlite-database-035 | migration-must-not-commit, clock-returns-text | on a connection from `open_database`, a migration creates a table, commits, runs `SAVEPOINT apt_local_migration`, then returns; the clock returns `5` | the clock's `TypeError` reaches the caller; version 0; nothing recorded; no transaction open |
| sqlite-database-036 | migration-must-not-commit | a migration creates a table and returns; a progress handler of the caller's, armed as it returns, interrupts the helper's `RELEASE` once | `MigrationTransactionError` caused by `sqlite3.OperationalError` (`interrupted`), saying the helper's release of its savepoint failed; the table is not in the file; version 0; no transaction open |
| sqlite-database-037 | migration-must-not-commit, ledger | in a new file, on a connection from `open_database`, a first migration creates a table, rolls back, runs `SAVEPOINT apt_local_migration`, then returns | `sqlite3.OperationalError` reaches the caller; version 0; no table in the file; no transaction open |
| sqlite-database-038 | ledger, never-user-version | an authorizer of the caller's that records every action; migration 1 creates a table and returns | returns `[1]`; besides the migration's own statement the helper touches no table but `sqlite_master` and `apt_local_migrations`, reads no pragma and deletes nothing |
| sqlite-database-039 | migration-must-not-commit, failure-rolls-back | a migration creates a table and returns; an authorizer of the caller's denies only `SAVEPOINT` with `RELEASE` | `MigrationTransactionError` caused by `sqlite3.DatabaseError`, saying the helper's release of its savepoint failed; the table is not in the file; version 0; nothing recorded; no transaction open; a second connection's `BEGIN IMMEDIATE` succeeds |
| sqlite-database-040 | migration-must-not-commit, failure-rolls-back | a migration creates a table and returns; the helper's `RELEASE` raises `MemoryError` | `MigrationTransactionError` caused by that `MemoryError`, saying the helper's release of its savepoint failed; the table is not in the file; version 0; nothing recorded; no transaction open; a second connection's `BEGIN IMMEDIATE` succeeds |
| sqlite-database-041 | failure-rolls-back, ledger | a migration creates a table and returns; an authorizer of the caller's denies `INSERT` into `apt_local_migrations` | that `sqlite3.DatabaseError` reaches the caller; the table is not in the file; version 0; nothing recorded; no transaction open |
| sqlite-database-042 | failure-rolls-back | a migration creates a table and raises `RuntimeError`; an authorizer of the caller's denies `ROLLBACK` | `MigrationTransactionError` caused by that `RuntimeError`, saying that rolling back failed, that its transaction may still be open and that whatever it holds is still in it, uncommitted, for the caller to roll back or commit, and not that this attempt recorded nothing; a transaction is still open; once the authorizer allows it and the caller rolls back, version 0 |
| sqlite-database-043 | failure-rolls-back, migration-must-not-commit | a migration creates a table and returns; an authorizer of the caller's denies `SAVEPOINT` with `RELEASE` and `ROLLBACK` | `MigrationTransactionError` caused by `sqlite3.DatabaseError`, saying the helper's release of its savepoint failed, that its transaction may still be open and that whatever it holds is still in it, uncommitted, for the caller to roll back or commit, and not that this attempt recorded nothing; a transaction is still open; once the authorizer allows it and the caller rolls back, version 0 |
| sqlite-database-044 | ledger | a migration creates a table and returns; an authorizer of the caller's denies every `DELETE` | returns `[1]`; version 1: the helper runs no `DELETE` |
| sqlite-database-045 | failure-rolls-back | on a connection from `open_database` with `PRAGMA journal_mode=OFF` and `PRAGMA cache_size=2`, migration 1 does nothing; migration 2 creates a table, inserts a few hundred 500-byte rows into it and raises `RuntimeError` | that `RuntimeError` reaches the caller as itself; version 1; no transaction open |
| sqlite-database-046 | failure-rolls-back, migration-must-not-commit | on a connection from `open_database` with `PRAGMA journal_mode=OFF`, a migration creates a table, commits and raises `RuntimeError` | that `RuntimeError` reaches the caller as itself; version 0; no transaction open |
| sqlite-database-047 | migration-must-not-commit | on a connection from `open_database` with `PRAGMA journal_mode=OFF`, a migration creates a table, commits and returns | `MigrationTransactionError` saying the helper's release of its savepoint failed, neither that what the migration committed may remain nor that what was open is rolled back; version 0; no transaction open |
| sqlite-database-048 | failure-rolls-back, ledger | a migration creates a table and returns; an authorizer of the caller's denies `COMMIT` and `ROLLBACK` | `MigrationTransactionError` caused by `sqlite3.DatabaseError`, saying that rolling back failed, that its transaction may still be open and that whatever it holds (any work of the migration's, and its ledger row if the helper had written it) is still in it, uncommitted, for the caller to roll back or commit, and not that this attempt recorded nothing; a transaction is still open; once the authorizer allows it and the caller commits, version 1 and the table is in the file |
| sqlite-database-049 | failure-rolls-back | a migration creates a table and raises `RuntimeError`; the connection's `ROLLBACK` raises `KeyboardInterrupt` | that `KeyboardInterrupt` reaches the caller, with that `RuntimeError` as its context |
| sqlite-database-050 | failure-rolls-back | a migration creates a table and raises `KeyboardInterrupt`; an authorizer of the caller's denies `ROLLBACK` | that `KeyboardInterrupt` reaches the caller as itself, with a `sqlite3.DatabaseError` as its context; a transaction is still open; once the authorizer allows it and the caller rolls back, version 0 |
| sqlite-database-051 | failure-rolls-back, ledger | a migration creates a table and returns; an authorizer of the caller's denies only `ROLLBACK` | returns `[1]`; version 1; the table is in the file; no transaction open |
| sqlite-database-052 | failure-rolls-back | on a connection from `open_database`, a migration creates a table, inserts a row, sets a progress handler that interrupts every 3 instructions, then raises `ValueError` | that `ValueError` object reaches the caller, its `__context__` `None` or the rollback's `sqlite3.OperationalError`; no transaction open; once the handler is cleared, version 0 and no table |
| sqlite-database-053 | failure-rolls-back, ledger | a migration creates a table and returns; an authorizer of the caller's arms a progress handler (every 3 instructions) when it sees the helper's `COMMIT` | `sqlite3.OperationalError` reaches the caller; no transaction open; on a fresh connection the version is 1 exactly when the table is in the file |
| sqlite-database-054 | failure-rolls-back, apply-in-order | connection A's authorizer denies `ROLLBACK` and, at A's `BEGIN`, has connection B apply migration 1 of the same namespace | B returns `[1]`; A's migration never runs; A's caller gets `MigrationTransactionError` naming the error A's `ROLLBACK` raised and saying its transaction may still be open, and saying neither that a migration failed nor that one ran; a transaction is open on A; once the authorizer allows it and A rolls back, version 1 |
## Edge Cases

- **An empty migration list** applies nothing and returns `[]` for a namespace at 0; for a namespace with a recorded version it is the too-new case.
- **A database with no ledger table** reads as version 0 for every namespace, and reading the version creates nothing; the table is made inside the first migration's transaction, so a first migration that keeps to migration-must-not-commit and fails, once its transaction is rolled back, leaves no ledger table either; what one that commits or rolls back the helper's transaction leaves is as migration-must-not-commit and Two processes migrating at once say.
- **A caller with an unfinished `SELECT` on the connection** (and no transaction open) has its migrations applied as on any other connection: the helper runs no statement that SQLite refuses while another statement on the connection is still reading.
- **A caller's open transaction** (pending writes on the connection) is refused (`MigrationTransactionError`) before the helper reads or writes anything, and is left as it was, neither committed nor rolled back.
- **Tables the helper does not own** (another tool's, in the same file) are never read or changed by it.
- **Two processes migrating at once**: `BEGIN IMMEDIATE` takes the write lock before the version is read again, so the second process sees what the first applied and skips it: its helper rolls back the empty transaction it began and goes on, unless that `ROLLBACK` fails (an authorizer that denies it, for example), when the call fails as A rollback that itself fails says, with no migration run. A migration of the first that commits, waits while the second applies the same number to completion, and then raises reaches its caller as its own exception, and the second process's row for that number stays in the ledger (migration-must-not-commit); one that then returns gets `MigrationTransactionError` saying that the helper's release of its savepoint failed and that this attempt recorded nothing for it, and not that the migration is not recorded as applied, since the second process's row for that number is in the ledger.
- **Python 3.9's `sqlite3` module** opens a transaction by itself only before `INSERT`, `UPDATE`, `DELETE` and `REPLACE`, so a schema statement outside a transaction commits at once. The helper's explicit `BEGIN IMMEDIATE` is what puts a migration's schema statements in the transaction that a failure rolls back.
- **`executescript`** commits before it runs, which ends the helper's transaction; a migration runs its statements one `execute` at a time.
- **A migration that rolls the helper's transaction back and then commits** (an `INSERT` and `conn.commit()`, a `CREATE` or `ALTER`, which commits at once outside a transaction, or `executescript`) leaves work outside the helper's transaction. The helper cannot undo that work and makes no claim about it: a raise reaches the caller as itself, a return gets `MigrationTransactionError` saying that the helper's release of its savepoint failed and that anything already committed is not undone, and this attempt records nothing either way.
- **`PRAGMA foreign_keys`** does nothing inside a transaction, so a migration cannot turn enforcement on or off; a caller that needs it changed does so before `apply_migrations`.
- **A connection in a mode that is always inside a transaction** (Python 3.12's `autocommit=False`) is refused as having an open transaction; use a connection from `open_database`. A connection in autocommit mode (`isolation_level=None`) is migrated as any other while its migrations keep to migration-must-not-commit.
- **A read-only connection** can read a namespace's version; applying a migration on one fails with SQLite's own error at the first write (the helper's creation of the ledger when it is absent, else the migration's own first write, else the ledger row); `BEGIN IMMEDIATE` itself succeeds.
- **A dangling symlink** at the path reads as nothing there for `open_database_readonly`.
- **A release interrupted with the savepoint still there** (a progress handler of the caller's that cancels the helper's `RELEASE`) is reported as the release having failed, with SQLite's error as the cause: the helper runs `ROLLBACK` on what is open and records nothing, and does not say the savepoint was gone; when that rollback fails too, the error is as A rollback that itself fails says.
- **A release that fails for another reason** (an authorizer of the caller's that denies the helper's `RELEASE`, which raises `sqlite3.DatabaseError`, or a `MemoryError`) is reported the same way, as the release having failed, with that error as the cause: the helper runs `ROLLBACK` on what is open and records nothing, and no transaction is left open unless that rollback fails too (A rollback that itself fails).
- **A failure after the release**: a failure of the clock or of the ledger `INSERT` (for example an authorizer of the caller's that denies the `INSERT` into the ledger) rolls the whole attempt back: that exception reaches the caller, nothing is recorded, and no transaction is left open, unless that rollback fails too (A rollback that itself fails). A failure that the helper's `COMMIT` reports may leave the attempt committed, as SQLite decides: a progress handler of the caller's that interrupts the `COMMIT`, for example, sends `sqlite3.OperationalError` (`interrupted`) to the caller with no transaction open, and the migration's work and its ledger row are in the file. The helper does not look; the caller reads `schema_version` to know. A `COMMIT` that fails with the transaction still open (one an authorizer of the caller's denies) is rolled back like the rest.
- **A rollback that itself fails** is, besides a signal's interrupt outside the attempt (below), the only failure that can leave a transaction open. When the original exception is an `Exception` and the transaction is still open, the `MigrationTransactionError` that reaches the caller says so (failure-rolls-back): it names the exception that ended the attempt and the error the helper's `ROLLBACK` raised, and names only what the helper observed: it says a migration returned only when the helper saw it return (a release failure's text), and names no migration as having run or failed when none ran (on the race in Two processes migrating at once, another connection applied it first), and says that whatever the transaction holds, any work of the migration's and, when the helper's own `COMMIT` is what failed, its ledger row, is still in it, uncommitted, for the caller to roll back or commit, and never that this attempt recorded nothing. When the rollback raises an `Exception` and yet leaves no transaction open (a progress handler of the caller's that interrupts the `ROLLBACK`, for example), the original exception object reaches the caller, that error as its `__context__`. When the original is not an `Exception` (a `KeyboardInterrupt`, `SystemExit`), it reaches the caller as itself, the rollback's failure as its context, and the transaction may still be open, which `conn.in_transaction` tells the caller; so may it be when the rollback itself raises a `KeyboardInterrupt` or `SystemExit`, which reaches the caller as itself, the original exception as its context.
- **A signal's interrupt outside the attempt**: Python delivers a `KeyboardInterrupt` (or what another signal handler raises) between statements, and one delivered in the helper's own code outside its attempt, for example as `BEGIN IMMEDIATE` returns after waiting for the write lock, or in its handler before its `ROLLBACK` runs, reaches the caller as itself with no rollback run, so the transaction may still be open: `conn.in_transaction` says.
- **`journal_mode` OFF**, set by the caller (the helper sets no pragma): SQLite's rollback is then undefined, so after the helper's `ROLLBACK` what a failed migration wrote may still be in the file, even for a migration that kept to migration-must-not-commit. The helper neither reads the journal mode nor treats OFF apart: a raise reaches the caller as failure-rolls-back says, and a return whose release then fails gets the `MigrationTransactionError` migration-must-not-commit describes, which promises nothing about what the rollback left.
- **An authorizer of the caller's** sees, besides the migration's own statements, every statement the helper runs to apply it: `BEGIN IMMEDIATE`, `SAVEPOINT apt_local_migration` and its `RELEASE`, `COMMIT` or `ROLLBACK`, a `SELECT` on `sqlite_master`, and `CREATE TABLE IF NOT EXISTS`, `INSERT` and `SELECT` on the helper's ledger, `apt_local_migrations`, so the authorizer must allow them. The helper reads no pragma and touches no other table. One that denies `BEGIN IMMEDIATE`, the savepoint or its `RELEASE`, the ledger's `CREATE TABLE IF NOT EXISTS`, `INSERT` or `SELECT`, the `SELECT` on `sqlite_master` or `COMMIT` fails the call like any other failure, with this attempt recording nothing and no transaction left open unless it denies `ROLLBACK` too: for example one that denies the `INSERT` into the ledger fails every migration with `sqlite3.DatabaseError` reaching the caller, this attempt recording nothing and no transaction open. Denying `ROLLBACK` fails a call whenever the helper needs to roll back: when anything fails, and when another connection applied the migration first (Two processes migrating at once), where the helper rolls back the empty transaction it began; its transaction may then still be open, as A rollback that itself fails says. A migration that succeeds with no other connection ahead of it is applied as usual.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `timeout` (both open functions) | seconds, `float` | `DEFAULT_TIMEOUT`, 60.0 | How long the connection waits for another connection's lock before failing. |
| `clock` (`apply_migrations`) | function returning `str` | `utc_now` | The time recorded for each applied migration. |

There is no setting, environment variable or file the helper reads.
## Deep Linking

Not applicable: a library, with no URL scheme or route.
## Localization

Not applicable: the only strings are error messages for the developer, in English.
## Accessibility Options

Not applicable: this is a library with no rendered surface.
## Feature Flags

Not applicable: no flag gates any of this.
## Analytics

Not applicable: nothing here emits an analytics event.
## Privacy

- **Data collected**: None.
- **Storage**: The ledger table holds a namespace name, a migration number and a time per applied migration, in the caller's database file. The helper keeps nothing else.
- **Transmission**: None.
- **Retention**: The helper never deletes a ledger row.
## Logging

Not applicable: the helper logs nothing; it reports through return values and exceptions.
## Platform Notes

- **Python**: `sqlite3`, `pathlib`, `datetime`, `dataclasses` and `typing` from the standard library, with `from __future__ import annotations`, and nothing else. Written for Python 3.9: no `match`, no `X | Y` in an annotation that is evaluated, no parenthesised `with` items. The read-only open is `sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)`; `as_uri` does the percent-encoding.
- **Swift**: the same per-store ledger exists for the Apple stores as `SchemaHistory` (`packages/apple/AgenticDeveloperHubSDK/Database/SchemaHistory.swift`), one table per store; here it is one table with a `namespace` column.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| python | `packages/local/src/apt_local/database.py` | confirmed (2.0.0) |
| python | `packages/local/src/apt_local/migrations.py` | confirmed (2.0.0) |
| python | `packages/local/src/apt_local/clock.py` | confirmed (2.0.0) |

## Design Decisions

- **A ledger table, not `PRAGMA user_version`.** A file has one `user_version`, and a tool that already keeps its schema version there would be disturbed by a second writer. A ledger row per namespace lets several tools share a file.
- **One ledger table with a `namespace` column**, where the Swift stores have one table per store: a namespace is then a value, never part of a table's name.
- **One row per applied migration**, not one row per namespace: the row holds when each migration was applied, and the version is the highest row.
- **The helper commits migrations; nothing else in the package commits.** A migration that is half applied and uncommitted when a process stops would be lost with the rest of the caller's transaction; committing each one makes the schema a fact before any write depends on it.
- **A migration is a function, not SQL text.** A table rebuild needs code between its statements, and running SQL text needs `executescript`, which commits.
- **The helper claims no cause for a release that fails when the migration returns.** The helper opens `SAVEPOINT` before the migration and releases it after; the release fails when the helper's savepoint is gone at the time it runs, for example because the migration committed, rolled back, ran `executescript` or released it, and it can fail with the savepoint still there, for example when a progress handler of the caller's interrupts it, so the helper claims no cause for the failure, and what it raises is as migration-must-not-commit says. A migration that removes it and then opens a savepoint of the same name again is not detected: the release then succeeds, and what follows is undefined. The migration may be recorded as applied, the call may fail with SQLite's own error, or both, for example on a connection in autocommit mode (`isolation_level=None`), where the helper's own statements then commit one by one, so the ledger row is written and the helper's `COMMIT` then fails because no transaction is active. Keeping clear of the helper's transaction and savepoint is the migration's part (migration-must-not-commit).
- **The helper does not try to tell whether a migration committed.** A row written in the helper's transaction before the migration ran, and looked for after the rollback, was tried and rejected: whether it is still in the file depends on what ended the transaction (SQLite's own rollback, the migration's rollback, a commit by the migration) and on the journal mode while the transaction ran, which the caller or another connection can change, and its verdict was found false in case after case. What reaches the caller when a migration raises, or when the helper's release of its savepoint fails, is as failure-rolls-back and migration-must-not-commit say.
- **No pragma on open.** The first consumer sets none today, and a pragma such as `journal_mode=WAL` changes the file for every other tool that opens it.
- **A 60 second lock timeout by default.** The first consumer runs a long writer beside short readers, and the module's 5 second default failed there.
- **The clock is a function for migrations.** One call may apply several migrations, and each records the time of its own turn.
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

Assessed against `packages/local/src/apt_local/`. Separation of concerns passes: `database.py` opens a file, `migrations.py` keeps the ledger and applies migrations, and `clock.py` gives the time, each with no other concern. Unit-test coverage passes: `test_database.py`, `test_migrations.py` and `test_clock.py` hold each requirement with `unittest` and pass under Python 3.9 and 3.13. Explicit error handling passes: the error classes the helper defines are `MigrationError` and its subclasses (`MigrationListError`, `SchemaTooNewError`, `MigrationTransactionError`), what the helper does and what reaches the caller when a migration or the helper's own work on its transaction fails are as failure-rolls-back and migration-must-not-commit say, and a path that holds no database fails as not-a-database says.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-31 | Mike Fullerton | failure-rolls-back, migration-must-not-commit, no-open-transaction, ledger, caller-clock and clock-returns-text are rewritten: what the helper rolls back and records, and what reaches the caller, when a migration or the helper's own work on its transaction fails are as failure-rolls-back and migration-must-not-commit say; the helper does not try to tell whether a migration committed (see the design decision); the statements the helper runs are listed for a caller's authorizer |
| 1.0.1 | 2026-12-31 | Mike Fullerton | Compliance assessed against the code |
| 1.0.0 | 2026-12-30 | Mike Fullerton | Initial creation |
