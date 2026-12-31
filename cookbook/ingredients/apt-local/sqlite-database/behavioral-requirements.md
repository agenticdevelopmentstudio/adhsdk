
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
- **ledger**: Each applied migration MUST be recorded as one row (`namespace`, `version`, `applied_at`) of the table `apt_local_migrations` in the same file, created the first time a migration is applied. A namespace's version is its highest `version` there, and 0 when it has none or the table is absent.
- **namespaces-apart**: Applying one namespace's migrations MUST leave every other namespace's rows as they were. Two namespaces may use the same numbers.
- **never-user-version**: The helper MUST never read or write `PRAGMA user_version`.
- **one-transaction-each**: Each migration MUST run in a transaction of its own, begun with `BEGIN IMMEDIATE`, that holds the migration's changes and its ledger row, and the helper MUST commit it. What was applied stays in the file when the caller never commits.
- **failure-rolls-back**: When a migration raises, the helper MUST roll back that migration whole, its schema statements included, leave the namespace at the version before it, run no later migration, and let the same exception reach the caller, unless the migration ended the helper's transaction (migration-must-not-commit). Migrations applied earlier in the call stay applied.
- **too-new**: When the namespace's recorded version is higher than the highest migration given, `apply_migrations` MUST raise `SchemaTooNewError`, whose message names both numbers, and MUST change nothing in the file.
- **no-open-transaction**: `apply_migrations` MUST refuse a connection that already has a transaction open (`MigrationTransactionError`): the helper's commit would commit the caller's work with it.
- **migration-must-not-commit**: A migration MUST NOT commit, roll back or call `executescript`. When one has ended the helper's transaction, `apply_migrations` MUST raise `MigrationTransactionError` and record nothing for it, whether the migration then returned or raised; when it raised, its exception MUST be the error's cause, and the error MUST say that what the migration committed may remain in the file.
- **namespace-name**: A namespace MUST be a non-empty string; anything else is refused with `ValueError` before the database is touched.

**Clock**

- **utc-iso**: `utc_now()` MUST return a string that `datetime.fromisoformat` reads as a time in UTC and that ends `+00:00`.
- **caller-clock**: `apply_migrations` MUST record as each migration's `applied_at` the value its `clock` returned for that migration, called once per applied migration; with no `clock` it uses `utc_now`.
- **clock-returns-text**: A `clock` that returns anything but a non-empty string MUST fail that migration with `TypeError`, rolled back like any other failure.
