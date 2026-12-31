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
version: 2.0.0
status: draft
created: 2026-12-30
modified: 2026-12-31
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
- **ledger**: Each applied migration MUST be recorded as one row (`namespace`, `version`, `applied_at`) of the table `apt_local_migrations` in the same file, created the first time a migration is applied. The helper writes a migration's row in the migration's transaction once the migration has succeeded, with the time its clock gave, so the ledger holds only rows of applied migrations. A namespace's version is its highest `version` there, and 0 when it has none or the table is absent.
- **attempt-mark**: Before each migration runs, the helper MUST insert into the table `apt_local_migration_marks` (`mark TEXT PRIMARY KEY`) in the same file, inside the migration's transaction, a mark of that attempt's own: a fresh random value (`uuid4().hex`). The table is the helper's, like the ledger: it is created (`CREATE TABLE IF NOT EXISTS`) in that transaction when it is absent, and then kept beside the ledger, never dropped: the helper creates it the first time it applies a migration in the file and keeps it, empty unless a mark was left, so a file migrated by an earlier version of the helper, made before the table existed, holds it only once this helper has applied a migration there. When the migration succeeds, the helper deletes only its own mark, in the same transaction as it writes the ledger row. The helper MUST NOT drop the marks table, and MUST run inside a migration's transaction no statement that SQLite refuses while another statement on the connection is still reading (`DROP TABLE` is one: `SQLITE_LOCKED`, database table is locked), so a caller's unfinished `SELECT` on the connection does not make a correct migration fail. A connection MUST read and delete only its own attempt's mark, never another's. It MUST look its mark up in one statement, and read a marks table that is absent as its mark being absent: in a file that held no marks table before (one made before the table existed, or never migrated), the table was created in the transaction that was rolled back, and went with it. A lookup that fails (for example `database is locked`, when another connection takes the file's lock right after the helper's rollback) proves nothing either way, so the helper then claims no commit: after a raise, the migration's own exception reaches the caller as itself (failure-rolls-back). A mark in the file after the helper's rollback proves that the migration committed inside the helper's transaction when the connection's journal mode is not `OFF`; an absent mark proves nothing either way, because a migration that rolls the helper's transaction back takes the mark with it, and what it commits afterwards leaves none. Under the connection's `PRAGMA journal_mode=OFF`, set by the caller (no-pragma), SQLite's rollback is undefined and the mark can survive it: once per attempt, before it decides what a found mark means, the helper MUST read `PRAGMA journal_mode`, and when it is `off` the outcome MUST be exactly as for an absent mark, the found mark still deleted as cleanup when it can be; a read of the mode that fails proves nothing, like a lookup that fails. A mark can be left in the file, for example after a cleanup that failed (a read of the journal mode that failed included), by a process that ended before its cleanup ran, or by a migration that breaks migration-must-not-commit (one that commits, opens a savepoint of the same name again and returns, when a step after the helper's release of it then fails, such as the clock); such a mark is harmless: it is never counted or listed, and no later attempt reads it.
- **namespaces-apart**: Applying one namespace's migrations MUST leave every other namespace's rows as they were. Two namespaces may use the same numbers.
- **never-user-version**: The helper MUST never read or write `PRAGMA user_version`.
- **one-transaction-each**: Each migration MUST run in a transaction of its own, begun with `BEGIN IMMEDIATE`, that holds the migration's changes and its ledger row, and the helper MUST commit it. What was applied stays in the file when the caller never commits.
- **failure-rolls-back**: When a migration raises, the helper MUST roll back what of it is still uncommitted, its schema statements included, leave the namespace at the version before it, and run no later migration. When its attempt's mark is not in the file once what is open is rolled back, or is there under `journal_mode=OFF`, or looking the mark up or reading the journal mode fails (none of these proves anything, attempt-mark), the migration's own exception MUST reach the caller as itself, with no error of the helper's put in its place or chained to it, and the helper MUST claim only that it rolled back what was still open and recorded nothing. An absent mark proves nothing either way about a commit: SQLite's rollback of the whole transaction by itself (`ON CONFLICT ROLLBACK`, a trigger's `RAISE(ROLLBACK, ...)`, a full disk, an interrupt) takes the mark away, and so does a rollback by the migration, after which what the migration commits (a commit, a schema statement, which commits at once outside a transaction, or `executescript`) is outside the helper's transaction, leaves no mark and is not undone, while what it leaves open and uncommitted the helper still rolls back. A migration whose mark is in the file, with the journal mode not `OFF`, committed inside the helper's transaction, and is migration-must-not-commit's. Migrations applied earlier in the call stay applied. Whatever fails once the helper has begun a migration's transaction, with any exception (in the migration, the helper's release of its savepoint, the clock, deleting the mark, the ledger row, the commit or the helper's own cleanup; `KeyboardInterrupt` included), the helper MUST roll back what is still open before the exception reaches the caller, so no transaction is left open and the write lock is not held; which exception reaches the caller, and what is recorded, are as these rules say. Only a rollback that itself fails can leave a transaction open, and the error then says so. When the helper's last rollback fails and the transaction is still open, an `Exception` that is not a `MigrationTransactionError` reaches the caller as `MigrationTransactionError` saying that rolling back failed and that the transaction may still be open, with that exception as its cause and the rollback's failure as its context; a `MigrationTransactionError` (one saying that rolling back or cleaning up after the migration failed) reaches the caller as a `MigrationTransactionError` that keeps its text and adds that the transaction may still be open, with the original's cause as its cause and the original as its context; any other exception reaches the caller as itself, the rollback's failure as its context. Once the helper has begun a migration's transaction, a `MigrationTransactionError` that reaches the caller while the connection has a transaction open says the transaction may still be open, and one that reaches the caller with no transaction open never says so; a rollback that fails and yet leaves no transaction open lets the exception reach the caller as itself.
- **too-new**: When the namespace's recorded version is higher than the highest migration given, `apply_migrations` MUST raise `SchemaTooNewError`, whose message names both numbers, and MUST change nothing in the file.
- **no-open-transaction**: `apply_migrations` MUST refuse a connection that already has a transaction open (`MigrationTransactionError`), and MUST leave that transaction as it was, neither committed nor rolled back: the helper's commit would commit the caller's work with it.
- **migration-must-not-commit**: A migration MUST NOT commit, roll back, release the helper's savepoint or call `executescript`. The attempt's mark (attempt-mark), written before it ran, proves a commit only by being there: when that mark is in the file once the helper has rolled back what is open, and the connection's journal mode is not `OFF`, the migration committed inside the helper's transaction, whatever another connection applied since. Under `journal_mode=OFF` a found mark proves nothing (attempt-mark): the helper deletes it as cleanup when it can, and the outcome is exactly as for an absent mark. A mark that is absent proves nothing either way, and the helper MUST NOT claim to know whether such a migration committed. The helper MUST then delete the mark in a transaction of its own, record nothing for the migration, and, when the migration raised an `Exception`, raise `MigrationTransactionError` with that exception as its cause, saying that what the migration committed may remain in the file. When the helper's release of its savepoint fails after a migration returned, whatever it raises (any `Exception`: SQLite's `sqlite3.OperationalError`, a `sqlite3.DatabaseError` from an authorizer of the caller's that denies it, a `MemoryError`), the helper MUST raise `MigrationTransactionError` too, with nothing recorded by this attempt and the release's failure as its cause unless a cleanup failure takes its place. Every such error MUST say only that this attempt recorded nothing for the migration, and MUST NOT say that the migration is not recorded as applied: another connection may have applied the same number meanwhile, and its row is then in the ledger. The error MUST state only what the helper observed, that its release of its savepoint failed after the migration returned, and MAY name causes only as examples (for example the savepoint being gone, removed by a commit, a rollback, `executescript`, or releasing it); the release can also fail with the savepoint still there, for example when a progress handler of the caller's interrupts it. When its mark was there and proves a commit, the error MUST say that what it committed may remain in the file; when looking its mark up failed, it MUST make no claim either way about a commit, and has the lookup's failure as its cause; when its mark was absent, it MUST say only that the release failed, that the helper rolled back what was still open, and that anything the migration committed (a commit, a schema statement, which commits at once outside a transaction, or `executescript`) is not undone, with no claim either way about whether it committed. An exception that is not an `Exception` (`KeyboardInterrupt`, `SystemExit`) MUST reach the caller unchanged after that cleanup. After a raise, a lookup of the mark that fails proves nothing, and the migration's own exception reaches the caller as itself (failure-rolls-back). When the mark was found, proving a commit, and deleting it then fails, or when the rollback before the lookup fails, that failure MUST NOT hide the migration's error: an `Exception` then reaches the caller as `MigrationTransactionError` with the migration's exception as its cause and the cleanup's failure as its context, saying, for a found mark, that what the migration committed may remain in the file, and, for a failed rollback, making no claim about a commit; any other exception reaches it unchanged. Whatever fails once the helper has begun a migration's transaction, no transaction is left open unless a rollback itself fails, which the error then says (failure-rolls-back).
- **namespace-name**: A namespace MUST be a non-empty string; anything else is refused with `ValueError` before the database is touched.

**Clock**

- **utc-iso**: `utc_now()` MUST return a string that `datetime.fromisoformat` reads as a time in UTC and that ends `+00:00`.
- **caller-clock**: `apply_migrations` MUST record as each migration's `applied_at` the value its `clock` returned for that migration, called once per applied migration; with no `clock` it uses `utc_now`.
- **clock-returns-text**: A `clock` that returns anything but a non-empty string MUST fail that migration with `TypeError`, rolled back like any other failure.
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
| sqlite-database-020 | migration-must-not-commit | a migration that creates a table, calls `conn.commit()`, then raises `RuntimeError` | `MigrationTransactionError` from the `RuntimeError`; no ledger row for it and no mark left; the table it committed remains |
| sqlite-database-021 | migration-must-not-commit, attempt-mark | connection A's migration 1 commits; connection B applies migration 1 of the same namespace to completion; then A's migration raises `RuntimeError` | A's caller gets `MigrationTransactionError` from the `RuntimeError`, saying this attempt recorded nothing for it and not that it is not recorded as applied; B returns `[1]`; the ledger holds one row, B's, its `applied_at` text |
| sqlite-database-022 | migration-must-not-commit, attempt-mark | the same race, with A's migration returning after B is done | A's caller gets `MigrationTransactionError` saying what it committed may remain and that this attempt recorded nothing for it, and not that it is not recorded as applied; B returns `[1]`; the ledger holds one row, B's |
| sqlite-database-023 | attempt-mark, ledger | a mark left in `apt_local_migration_marks` by an earlier failed cleanup, then migrations 1 and 2 | both apply and return `[1, 2]`; version 2; the old mark is still there |
| sqlite-database-024 | failure-rolls-back, attempt-mark | connection C's migration commits and waits; connection A's migration raises `ValueError`; after A's rollback, C's migration raises and C's cleanup deletes C's mark, before A looks for its mark | A's caller gets that `ValueError` itself; `a_made` is not in the file; nothing is recorded for A |
| sqlite-database-025 | migration-must-not-commit, attempt-mark | the same, with A's migration rolling back and returning | A's caller gets `MigrationTransactionError` saying that the helper rolled back what was still open and that anything the migration committed is not undone, and not that what it committed may remain |
| sqlite-database-026 | failure-rolls-back, migration-must-not-commit | the table `t` exists; a migration rolls back, inserts a row into `t`, calls `conn.commit()`, then raises `RuntimeError` | that `RuntimeError` reaches the caller itself; version 0; nothing recorded; no transaction open; the row stays in `t` |
| sqlite-database-027 | failure-rolls-back | a migration rolls back, creates the table `kept`, then raises `ValueError` | that `ValueError` reaches the caller itself; version 0; nothing recorded; no transaction open; `kept` stays |
| sqlite-database-028 | migration-must-not-commit | a migration rolls back, creates the table `kept`, then returns | `MigrationTransactionError` saying that the helper rolled back what was still open and that anything the migration committed is not undone, and not that what it committed may remain; version 0; nothing recorded; no transaction open; `kept` stays |
| sqlite-database-029 | attempt-mark, one-transaction-each | a connection with no transaction open and an unfinished `SELECT` cursor, then a migration 1 that creates the table `a` | returns `[1]`; version 1; `a` is in the file |
| sqlite-database-030 | attempt-mark, ledger | migrations 1 and 2 applied to a new database | `apt_local_migration_marks` is in the file beside the ledger, and holds no mark |
| sqlite-database-031 | failure-rolls-back, attempt-mark | a migration creates a table and raises `ValueError`; right after the helper's rollback another connection holds `BEGIN EXCLUSIVE`, so the mark lookup fails with `database is locked` | that `ValueError` reaches the caller itself, with nothing chained to it; version 0; nothing recorded; no transaction open |
| sqlite-database-032 | migration-must-not-commit, attempt-mark | a migration rolls back and returns; right after the helper's rollback another connection holds `BEGIN EXCLUSIVE`, so the mark lookup fails | `MigrationTransactionError` caused by the lookup's `sqlite3.OperationalError`, saying the helper's release of its savepoint failed and that whether it committed is not known, and not that what it committed may remain; version 0; no transaction open |
| sqlite-database-033 | migration-must-not-commit | a migration creates a table, runs `RELEASE apt_local_migration`, then returns | `MigrationTransactionError` saying the helper's release of its savepoint failed after the migration returned, naming causes only as examples; version 0; the table is not in the file; no transaction open |
| sqlite-database-034 | migration-must-not-commit, attempt-mark | a migration creates a table, commits, runs `SAVEPOINT apt_local_migration`, then raises `RuntimeError` | `MigrationTransactionError` from the `RuntimeError`, saying what it committed may still be in the database; no mark in `apt_local_migration_marks`; version 0; no transaction open |
| sqlite-database-035 | attempt-mark | on a connection from `open_database`, a migration creates a table, commits, runs `SAVEPOINT apt_local_migration`, then returns; the clock returns `5` | the clock's `TypeError` reaches the caller; one mark is left in `apt_local_migration_marks`; version 0; no transaction open |
| sqlite-database-036 | migration-must-not-commit | a migration creates a table and returns; a progress handler of the caller's, armed as it returns, interrupts the helper's `RELEASE` once | `MigrationTransactionError` caused by `sqlite3.OperationalError` (`interrupted`), saying the helper's release of its savepoint failed; the table is not in the file; version 0; no transaction open |
| sqlite-database-037 | migration-must-not-commit, ledger | in a new file, on a connection from `open_database`, a first migration creates a table, rolls back, runs `SAVEPOINT apt_local_migration`, then returns | `sqlite3.OperationalError` reaches the caller; version 0; no table in the file; no transaction open |
| sqlite-database-038 | attempt-mark, ledger | a file whose ledger was made without the marks table, holding migration 1 of the namespace; then migration 1 alone | returns `[]`; `apt_local_migration_marks` is not in the file |
| sqlite-database-039 | migration-must-not-commit, failure-rolls-back | a migration creates a table and returns; an authorizer of the caller's denies only `SAVEPOINT` with `RELEASE` | `MigrationTransactionError` caused by `sqlite3.DatabaseError`, saying the helper's release of its savepoint failed; the table is not in the file; version 0; nothing recorded; no transaction open; a second connection's `BEGIN IMMEDIATE` succeeds |
| sqlite-database-040 | migration-must-not-commit, failure-rolls-back | a migration creates a table and returns; the helper's `RELEASE` raises `MemoryError` | `MigrationTransactionError` caused by that `MemoryError`, saying the helper's release of its savepoint failed; the table is not in the file; version 0; nothing recorded; no transaction open; a second connection's `BEGIN IMMEDIATE` succeeds |
| sqlite-database-041 | failure-rolls-back, ledger | a migration creates a table and returns; an authorizer of the caller's denies `INSERT` into `apt_local_migrations` | that `sqlite3.DatabaseError` reaches the caller; the table is not in the file; version 0; nothing recorded; no mark left; no transaction open |
| sqlite-database-042 | failure-rolls-back | a migration creates a table and raises `RuntimeError`; an authorizer of the caller's denies `ROLLBACK` | `MigrationTransactionError` caused by that `RuntimeError`, saying that rolling back failed and that its transaction may still be open; a transaction is still open; once the authorizer allows it and the caller rolls back, version 0 |
| sqlite-database-043 | failure-rolls-back, migration-must-not-commit | a migration creates a table and returns; an authorizer of the caller's denies `SAVEPOINT` with `RELEASE` and `ROLLBACK` | `MigrationTransactionError` caused by `sqlite3.DatabaseError`, saying the helper's release of its savepoint failed and that its transaction may still be open; a transaction is still open; once the authorizer allows it and the caller rolls back, version 0 |
| sqlite-database-044 | failure-rolls-back, attempt-mark | a migration creates a table and returns; an authorizer of the caller's denies every `DELETE` | `sqlite3.DatabaseError` (`not authorized`) reaches the caller; the table is not in the file; version 0; nothing recorded; no transaction open |
| sqlite-database-045 | attempt-mark, failure-rolls-back | on a connection from `open_database` with `PRAGMA journal_mode=OFF` and `PRAGMA cache_size=2`, migration 1 does nothing; migration 2 creates a table, inserts a few hundred 500-byte rows into it and raises `RuntimeError` | that `RuntimeError` reaches the caller as itself; version 1; no transaction open |
| sqlite-database-046 | attempt-mark, migration-must-not-commit | on a connection from `open_database` with `PRAGMA journal_mode=OFF`, a migration creates a table, commits and raises `RuntimeError` | that `RuntimeError` reaches the caller as itself, with no claim of a commit; version 0; no transaction open; no mark left |
| sqlite-database-047 | attempt-mark, migration-must-not-commit | on a connection from `open_database` with `PRAGMA journal_mode=OFF`, a migration creates a table, commits and returns | `MigrationTransactionError` saying the helper's release of its savepoint failed, and not that what the migration committed may remain; version 0; no transaction open; no mark left |
## Edge Cases

- **An empty migration list** applies nothing and returns `[]` for a namespace at 0; for a namespace with a recorded version it is the too-new case.
- **A database with no ledger table** reads as version 0 for every namespace, and reading the version creates nothing; the table is made inside the first migration's transaction, so a first migration that fails leaves no ledger table either, unless it committed the helper's transaction, in which case the ledger table remains, empty; one that rolled the helper's transaction back took the ledger table with it, whatever it committed afterwards. The marks table is made and kept the same way, empty unless a mark was left, as attempt-mark says.
- **A caller with an unfinished `SELECT` on the connection** (and no transaction open) has its migrations applied as on any other connection: the helper runs no statement that SQLite refuses while another statement on the connection is still reading.
- **Tables the helper does not own** (another tool's, in the same file) are never read or changed by it.
- **Two processes migrating at once**: `BEGIN IMMEDIATE` takes the write lock before the version is read again, so the second process sees what the first applied and skips it. A migration of the first that commits, waits while the second applies the same number to completion, and then raises or returns is still reported as having committed (`MigrationTransactionError`), because its mark is its own; the error says only that this attempt recorded nothing for it, since the second process's row for that number is in the ledger.
- **Python 3.9's `sqlite3` module** opens a transaction by itself only before `INSERT`, `UPDATE`, `DELETE` and `REPLACE`, so a schema statement outside a transaction commits at once. The helper's explicit `BEGIN IMMEDIATE` is what puts a migration's schema statements in the transaction that a failure rolls back.
- **`executescript`** commits before it runs, which ends the helper's transaction; a migration runs its statements one `execute` at a time.
- **A migration that rolls the helper's transaction back and then commits** (an `INSERT` and `conn.commit()`, a `CREATE` or `ALTER`, which commits at once outside a transaction, or `executescript`) takes its mark away with the rollback, so what it commits afterwards leaves no mark. The helper cannot undo that work and makes no claim about it: a raise reaches the caller as itself, a return gets `MigrationTransactionError` saying that the helper rolled back what was still open and that anything the migration committed is not undone, and this attempt records nothing either way.
- **`PRAGMA foreign_keys`** does nothing inside a transaction, so a migration cannot turn enforcement on or off; a caller that needs it changed does so before `apply_migrations`.
- **A connection in a mode that is always inside a transaction** (Python 3.12's `autocommit=False`) is refused as having an open transaction; use a connection from `open_database`.
- **A read-only connection** can read a namespace's version; applying a migration on one fails with SQLite's own error at the helper's first write (creating the ledger or the marks table when it is absent, else inserting the mark); `BEGIN IMMEDIATE` itself succeeds.
- **A dangling symlink** at the path reads as nothing there for `open_database_readonly`.
- **A release interrupted with the savepoint still there** (a progress handler of the caller's that cancels the helper's `RELEASE`) is reported as the release having failed, with SQLite's error as the cause: the helper rolls back what is open and records nothing, and does not say the savepoint was gone.
- **A release that fails for another reason** (an authorizer of the caller's that denies the helper's `RELEASE`, which raises `sqlite3.DatabaseError`, or a `MemoryError`) is reported the same way, as the release having failed, with that error as the cause: the helper rolls back what is open, so no transaction is left open and the write lock is not held, and records nothing.
- **A failure after the release** (the clock, deleting the mark, the ledger row or the commit; for example an authorizer of the caller's that denies the `INSERT` into the ledger) rolls the whole attempt back: that exception reaches the caller, nothing is recorded, and no transaction is left open.
- **A rollback that itself fails** is the only failure that can leave a transaction open, and the error then says so (failure-rolls-back).
- **`journal_mode` OFF**, set by the caller (the helper sets no pragma): SQLite's rollback is then undefined, so after the helper's rollback what the migration wrote, and its attempt's mark, may or may not still be in the file. The helper reads `PRAGMA journal_mode` before it decides what a found mark means, and under `OFF` a found mark proves nothing: the helper neither claims a commit nor promises the file is as it was. A raise reaches the caller as itself, a return whose release then fails gets `MigrationTransactionError` saying only that the release failed, as for an absent mark, and a found mark is deleted as cleanup when it can be.
- **An authorizer of the caller's** sees, besides the migration's own statements, every statement the helper runs to apply it: `BEGIN IMMEDIATE`, `SAVEPOINT apt_local_migration` and its `RELEASE`, `COMMIT` or `ROLLBACK`, a `SELECT` on `sqlite_master`, a read of `PRAGMA journal_mode`, and `CREATE TABLE IF NOT EXISTS`, `INSERT`, `DELETE` and `SELECT` on the helper's two tables, `apt_local_migrations` and `apt_local_migration_marks`, so the authorizer must allow them. One that denies any of them fails the migration like any other failure: for example one that denies `DELETE` fails every migration at the helper's deletion of its mark, with `sqlite3.DatabaseError` reaching the caller, nothing recorded and no transaction open.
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
- **Storage**: The ledger table holds a namespace name, a migration number and a time per applied migration, in the caller's database file. The marks table, which the helper creates the first time it applies a migration in the file and keeps (a file migrated by an earlier version of the helper holds it only once this helper has applied a migration there), holds a random value per migration being applied, and can keep one afterwards, for example after a cleanup that failed, after a process ended before its cleanup ran, or from a migration that breaks migration-must-not-commit; such a mark is never counted.
- **Transmission**: None.
- **Retention**: Ledger rows are never removed, nor is the marks table; a successful attempt deletes its own mark, and a mark left behind (see Storage) stays.
## Logging

Not applicable: the helper logs nothing; it reports through return values and exceptions.
## Platform Notes

- **Python**: `sqlite3`, `pathlib`, `datetime`, `dataclasses`, `typing` and `uuid` from the standard library, with `from __future__ import annotations`, and nothing else. Written for Python 3.9: no `match`, no `X | Y` in an annotation that is evaluated, no parenthesised `with` items. The read-only open is `sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)`; `as_uri` does the percent-encoding.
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
- **A release that fails when the migration returns is reported.** The helper opens `SAVEPOINT` before the migration and releases it after; the release fails when the helper's savepoint is gone at the time it runs, for example because the migration committed, rolled back or released it, and it can fail with the savepoint still there, for example when a progress handler of the caller's interrupts it, so the helper reports only that its release failed, with the release's error as the cause. A migration that removes it and then opens a savepoint of the same name again is not detected: the release then succeeds, and what follows is not defined by the helper. The migration may be recorded as applied, the call may fail with SQLite's own error, or both, for example on a connection in autocommit mode (`isolation_level=None`), where the helper's own statements then commit one by one, so the ledger row is written and the helper's `COMMIT` then fails because no transaction is active. Keeping clear of the helper's transaction and savepoint is the migration's part (migration-must-not-commit). A commit is proved by a mark of the attempt's own, written before it ran in a table of the helper's beside the ledger: a commit inside the helper's transaction leaves it in the file. Its absence proves nothing: a transaction SQLite rolled back by itself takes the mark with it, but so does a rollback by the migration, and what the migration commits after that leaves no mark. So the helper claims only what the mark proves: a present mark is reported as a commit, and for an absent one the helper says only that it rolled back what was still open and recorded nothing.
- **The mark is not in the ledger.** A ledger row is what every connection reads and acts on: a pending row written before the migration ran was, after the migration's commit, read by a second connection migrating the same file as a row a failed cleanup had left, and deleted, so the first connection's caller was not told that its migration had committed. A mark no other connection ever reads or deletes cannot be taken that way, and the ledger holds only rows of applied migrations. The mark is looked up in one statement, and a missing marks table is read as a missing mark: in a file that held no marks table, the transaction that created it is the one rolled back. A mark can be left behind, for example after a cleanup that failed, by a process that ended before its cleanup ran, or by a migration that breaks migration-must-not-commit; such a mark is never counted.
- **The marks table is created once and kept.** Like the ledger, it is created with `CREATE TABLE IF NOT EXISTS` and never dropped: the helper creates it the first time it applies a migration in the file and keeps it beside the ledger, empty unless a mark was left (a file migrated by an earlier version of the helper, made before the table existed, holds it only once this helper has applied a migration there), and a successful attempt deletes only its own mark. Dropping it once its last mark went was rejected: SQLite refuses `DROP TABLE` (`SQLITE_LOCKED`, database table is locked) while any other statement on the connection is still active, so a caller with an unfinished `SELECT` on the connection had a correct migration rolled back.
- **No pragma on open.** The first consumer sets none today, and a pragma such as `journal_mode=WAL` changes the file for every other tool that opens it.
- **A 60 second lock timeout by default.** The first consumer runs a long writer beside short readers, and the module's 5 second default failed there.
- **The clock is a function for migrations.** One call may apply several migrations, and each records the time of its own turn.
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | passed | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | best-practices |

Assessed against `packages/local/src/apt_local/`. Separation of concerns passes: `database.py` opens a file, `migrations.py` keeps the ledger and applies migrations, and `clock.py` gives the time, each with no other concern. Unit-test coverage passes: `test_database.py`, `test_migrations.py` and `test_clock.py` hold each requirement with `unittest` and pass under Python 3.9 and 3.13. Explicit error handling passes: a failure is a named `MigrationError` (`MigrationListError`, `SchemaTooNewError`, `MigrationTransactionError`) or SQLite's own error, a migration that fails is rolled back before its error reaches the caller, and a path that holds no database fails when it is opened, not at the first query.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-31 | Mike Fullerton | A migration that ends the helper's transaction is a MigrationTransactionError when its attempt's mark proves it committed there, or when it returns and the helper's release of its savepoint then fails; one that raises with its mark absent reaches the caller as its own exception; one that commits, opens a savepoint of the same name again and returns is not detected, and what follows is not defined by the helper (see the design decision on a release that fails); whatever fails once the helper has begun a migration's transaction, no transaction is left open unless a rollback itself fails, which the error says; a call made with a transaction already open is refused and that transaction left as it was |
| 1.0.1 | 2026-12-31 | Mike Fullerton | Compliance assessed against the code |
| 1.0.0 | 2026-12-30 | Mike Fullerton | Initial creation |
