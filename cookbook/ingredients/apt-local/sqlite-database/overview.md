
`apt_local` (package `apt-local`, `packages/local/`) is a Python package that uses only the standard library, runs on Python 3.9 and later, and is imported from the checkout by putting `packages/local/src` on `sys.path`. This ingredient is its SQLite helper, in three modules:

- **`apt_local/database.py`**: `open_database(path)` opens a database for reading and writing, creating the file and its parent directories; `open_database_readonly(path)` opens one that can only be read, and returns `None` when nothing is at the path. Both return a `sqlite3.Connection` whose rows are `sqlite3.Row`.
- **`apt_local/migrations.py`**: `apply_migrations(conn, namespace, migrations, clock=None)` applies a namespace's numbered migrations in order, each in a transaction of its own that the helper commits, and records each one in a ledger table in the same file. `schema_version(conn, namespace)` reads a namespace's version and `migration_history(conn, namespace)` its ledger rows. A migration is a `Migration(number, apply)`, where `apply` is a function that takes the connection.
- **`apt_local/clock.py`**: `utc_now()` returns the current time as an ISO-8601 UTC string. It is the clock `apply_migrations` uses when the caller gives none.

Several tools can keep their tables in one file: each takes a namespace of its own, and a namespace's version is independent of every other namespace's and of `PRAGMA user_version`, which the helper never reads or writes. The path always comes from the caller; the helper reads no setting, no environment variable and no home directory.
