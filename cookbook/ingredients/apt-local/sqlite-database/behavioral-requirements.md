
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
- **attempt-mark**: Before each migration runs, the helper MUST insert into the table `apt_local_migration_marks` (`mark TEXT PRIMARY KEY`) in the same file, inside the migration's transaction, a mark of that attempt's own: a fresh random value (`uuid4().hex`). The table is the helper's, like the ledger, and is created in that transaction when it is absent. When the migration succeeds, the helper deletes the mark in the same transaction as it writes the ledger row, and drops the table when no mark is left in it. A connection MUST read and delete only its own attempt's mark, never another's. It MUST look its mark up in one statement, and read a marks table that is absent as its mark being absent: another connection drops the table only when it deletes the table's last mark, and a committed mark keeps the table non-empty, so the table is never dropped while this attempt's committed mark is in it. A mark that a failed cleanup left in the file is harmless: it is never counted or listed, and no later attempt reads it.
- **namespaces-apart**: Applying one namespace's migrations MUST leave every other namespace's rows as they were. Two namespaces may use the same numbers.
- **never-user-version**: The helper MUST never read or write `PRAGMA user_version`.
- **one-transaction-each**: Each migration MUST run in a transaction of its own, begun with `BEGIN IMMEDIATE`, that holds the migration's changes and its ledger row, and the helper MUST commit it. What was applied stays in the file when the caller never commits.
- **failure-rolls-back**: When a migration raises, the helper MUST roll back what of it is still uncommitted, its schema statements included, leave the namespace at the version before it, and run no later migration. When nothing of the migration was committed (its attempt's mark is not in the file once what is open is rolled back: SQLite rolled the whole transaction back by itself, as `ON CONFLICT ROLLBACK`, a trigger's `RAISE(ROLLBACK, ...)`, a full disk or an interrupt do, or the migration rolled back before it raised), the migration's own exception MUST reach the caller as itself. A migration that committed before it raised is migration-must-not-commit's. Migrations applied earlier in the call stay applied.
- **too-new**: When the namespace's recorded version is higher than the highest migration given, `apply_migrations` MUST raise `SchemaTooNewError`, whose message names both numbers, and MUST change nothing in the file.
- **no-open-transaction**: `apply_migrations` MUST refuse a connection that already has a transaction open (`MigrationTransactionError`): the helper's commit would commit the caller's work with it.
- **migration-must-not-commit**: A migration MUST NOT commit, roll back or call `executescript`. A commit is told by the attempt's mark (attempt-mark), written before it ran: when that mark is in the file once the helper has rolled back what is open, the migration committed, whatever another connection applied since. The helper MUST then delete the mark in a transaction of its own, record nothing for the migration, and, when the migration raised an `Exception`, raise `MigrationTransactionError` with that exception as its cause, saying that what the migration committed may remain in the file. A migration that ended the helper's transaction (a commit or a rollback) and then returned MUST raise `MigrationTransactionError` too, with nothing recorded, saying that what it committed may remain in the file only when its mark was there. An exception that is not an `Exception` (`KeyboardInterrupt`, `SystemExit`) MUST reach the caller unchanged after that cleanup. A failure of the cleanup MUST NOT hide the migration's error: an `Exception` then reaches the caller as `MigrationTransactionError` with the migration's exception as its cause and the cleanup's failure as its context, and any other exception reaches it unchanged.
- **namespace-name**: A namespace MUST be a non-empty string; anything else is refused with `ValueError` before the database is touched.

**Clock**

- **utc-iso**: `utc_now()` MUST return a string that `datetime.fromisoformat` reads as a time in UTC and that ends `+00:00`.
- **caller-clock**: `apply_migrations` MUST record as each migration's `applied_at` the value its `clock` returned for that migration, called once per applied migration; with no `clock` it uses `utc_now`.
- **clock-returns-text**: A `clock` that returns anything but a non-empty string MUST fail that migration with `TypeError`, rolled back like any other failure.
