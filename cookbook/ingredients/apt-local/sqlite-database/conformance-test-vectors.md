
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
| sqlite-database-021 | migration-must-not-commit, attempt-mark | connection A's migration 1 commits; connection B applies migration 1 of the same namespace to completion; then A's migration raises `RuntimeError` | A's caller gets `MigrationTransactionError` from the `RuntimeError`; B returns `[1]`; the ledger holds one row, its `applied_at` text |
| sqlite-database-022 | migration-must-not-commit, attempt-mark | the same race, with A's migration returning after B is done | A's caller gets `MigrationTransactionError` saying what it committed may remain; B returns `[1]`; the ledger holds one row |
| sqlite-database-023 | attempt-mark, ledger | a mark left in `apt_local_migration_marks` by an earlier failed cleanup, then migrations 1 and 2 | both apply and return `[1, 2]`; version 2; the old mark is still there |
| sqlite-database-024 | failure-rolls-back, attempt-mark | connection C's migration commits and waits; connection A's migration raises `ValueError`; after A's rollback, C's migration raises and C's cleanup deletes C's mark, before A looks for its mark | A's caller gets that `ValueError` itself; `a_made` is not in the file; nothing is recorded for A |
| sqlite-database-025 | migration-must-not-commit, attempt-mark | the same, with A's migration rolling back and returning | A's caller gets `MigrationTransactionError` saying that the helper rolled back what was still open and that anything the migration committed is not undone, and not that what it committed may remain |
| sqlite-database-026 | failure-rolls-back, migration-must-not-commit | the table `t` exists; a migration rolls back, inserts a row into `t`, calls `conn.commit()`, then raises `RuntimeError` | that `RuntimeError` reaches the caller itself; version 0; nothing recorded; no transaction open; the row stays in `t` |
| sqlite-database-027 | failure-rolls-back | a migration rolls back, creates the table `kept`, then raises `ValueError` | that `ValueError` reaches the caller itself; version 0; nothing recorded; no transaction open; `kept` stays |
| sqlite-database-028 | migration-must-not-commit | a migration rolls back, creates the table `kept`, then returns | `MigrationTransactionError` saying that the helper rolled back what was still open and that anything the migration committed is not undone, and not that what it committed may remain; version 0; nothing recorded; no transaction open; `kept` stays |
| sqlite-database-029 | attempt-mark, one-transaction-each | a connection with no transaction open and an unfinished `SELECT` cursor, then a migration 1 that creates the table `a` | returns `[1]`; version 1; `a` is in the file |
| sqlite-database-030 | attempt-mark, ledger | migrations 1 and 2 applied to a new database | `apt_local_migration_marks` is in the file beside the ledger, and holds no mark |
| sqlite-database-031 | failure-rolls-back, attempt-mark | a migration creates a table and raises `ValueError`; right after the helper's rollback another connection holds `BEGIN EXCLUSIVE`, so the mark lookup fails with `database is locked` | that `ValueError` reaches the caller itself, with nothing chained to it; version 0; nothing recorded; no transaction open |
| sqlite-database-032 | migration-must-not-commit, attempt-mark | a migration rolls back and returns; right after the helper's rollback another connection holds `BEGIN EXCLUSIVE`, so the mark lookup fails | `MigrationTransactionError` caused by the lookup's `sqlite3.OperationalError`, saying the savepoint was gone and that whether it committed is not known, and not that what it committed may remain; version 0; no transaction open |
| sqlite-database-033 | migration-must-not-commit | a migration creates a table, runs `RELEASE apt_local_migration`, then returns | `MigrationTransactionError` saying the helper's savepoint was gone when the migration returned, naming causes only as examples; version 0; the table is not in the file; no transaction open |
