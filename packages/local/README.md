# apt-local

`apt_local`: standard-library Python for local tools. It runs on Python 3.9 and
later, has no dependency, and is imported from a checkout with nothing installed.

## What it holds

- **A SQLite helper.** `apt_local.database` opens a database at a path the caller
  gives: `open_database(path)` for reading and writing (it creates the file and
  its parent directories), `open_database_readonly(path)` for reading only (it
  returns `None` when nothing is there, and creates nothing). The path always
  comes from the caller; no setting, environment variable or home directory is
  read, and no pragma is set. `apt_local.migrations` applies numbered migrations
  per namespace and keeps each namespace's version in a ledger table in the same
  file, so several tools can share one file; it never reads or writes
  `PRAGMA user_version`. `apt_local.clock` is the UTC clock.
- **A record store**, built on the helper: the tables `records`,
  `record_versions` and `record_links`. It is not in the package yet.

The helper's spec is the recipe
[`cookbook/ingredients/apt-local/sqlite-database`](../../cookbook/ingredients/apt-local/sqlite-database.md).

## Use it from a checkout

Put `packages/local/src` on `sys.path`; there is nothing to install.

```python
import sys
sys.path.insert(0, "/path/to/adhsdk/packages/local/src")

from apt_local.database import open_database
from apt_local.migrations import Migration, apply_migrations


def create_notes(conn):
    conn.execute("CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT NOT NULL)")


conn = open_database("/path/the/caller/chose/store.db")
apply_migrations(conn, "notes", [Migration(1, create_notes)])
```

Or set it for one command: `PYTHONPATH=packages/local/src python3 your_script.py`.

A migration is a function that takes the connection. `apply_migrations` runs each
one not yet applied in a transaction of its own and commits it, so a migration
never commits, rolls back or calls `executescript`. Nothing else in the package
commits: after a write, the transaction is the caller's.

## Tests

The tests use `unittest` from the standard library, and reach a database only
under a temporary directory.

```bash
cd packages/local && PYTHONPATH=src python3 -m unittest discover -s tests
```

Run them under the oldest supported Python too. On macOS that is the system
interpreter:

```bash
cd packages/local && PYTHONPATH=src /usr/bin/python3 -m unittest discover -s tests
```

`deployment/run-local-ci` runs both as its `apt-local` step.
