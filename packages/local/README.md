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
  `PRAGMA user_version`. Beside the ledger it keeps the table
  `apt_local_migration_marks`, created once and never dropped. A migration that
  succeeds deletes its own mark. A mark can be left behind, for example after a
  cleanup that failed (a read of the journal mode included), a process that ended before its cleanup ran, or a
  migration that commits against the rules and reopens the helper's
  savepoint and returns, when a step after the helper's release of it then
  fails (the clock, for example); such a mark is never counted. `apt_local.clock` is the UTC clock.
- **A record store**, built on the helper: `apt_local.records` keeps dated,
  versioned, never-removed records in the tables `records`, `record_versions`
  and `record_links`. See [The record store](#the-record-store).

The helper's spec is the recipe
[`cookbook/ingredients/apt-local/sqlite-database`](../../cookbook/ingredients/apt-local/sqlite-database.md),
and the store's is
[`cookbook/ingredients/apt-local/record-store`](../../cookbook/ingredients/apt-local/record-store.md).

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
never commits, rolls back, releases the helper's savepoint or calls
`executescript`. Nothing else in the package commits: after a write, the
transaction is the caller's.

Before a migration runs, the helper writes a mark of that attempt's own in its
transaction. A mark still in the file once the helper has rolled back proves
the migration committed against the rules, and then a migration that raised
reaches the caller as `MigrationTransactionError`, saying that what it
committed may still be in the database. The mark proves that only when the
connection's journal mode is not OFF: under a caller's
`PRAGMA journal_mode=OFF` SQLite's rollback is undefined and the mark can
survive it, so the helper reads `PRAGMA journal_mode` before it decides what a
found mark means, and under OFF treats the mark as absent (it neither claims a
commit nor promises the file is as it was; a migration's own error reaches the
caller as itself) and deletes it when it can. An absent mark proves nothing
either way.

Besides the migration's own statements, applying a migration runs
`BEGIN IMMEDIATE`, a savepoint and its release, `COMMIT` or `ROLLBACK`, a
`SELECT` on `sqlite_master`, a read of `PRAGMA journal_mode`, and
`CREATE TABLE IF NOT EXISTS`, `INSERT`, `DELETE` and `SELECT` on the helper's
two tables, `apt_local_migrations` and
`apt_local_migration_marks`. An authorizer the caller sets on the connection
must allow them: one that denies any of them (a `DELETE`, for example) fails
the migration, rolled back with nothing recorded.

A call made with a transaction already open is refused with
`MigrationTransactionError`, and that transaction is left as it was, neither
committed nor rolled back. Whatever fails once `apply_migrations` has begun a
migration's transaction, it rolls back what is open before it raises. Only a
rollback that itself fails can leave a transaction open, and then the
`MigrationTransactionError` that reaches the caller says its transaction may
still be open; one that reaches the caller with no transaction open never says
so.

## The record store

A record is one piece of text with a title and JSON frontmatter, found by the
project it belongs to, its kind and its ref. Every change to its content adds a
version. A record whose source has gone is tombstoned, never removed, and a
tombstone can be revived. A link ties a record derived from another to the
content it was derived from.

```python
from apt_local import records
from apt_local.database import open_database

conn = open_database("/path/the/caller/chose/store.db")
records.open_store(conn)  # creates the tables the first time, or adopts narratives'

result = records.upsert(
    conn,
    project_id="p1",
    kind="doc",
    ref="README.md",
    content="# Title\n",
    title="Title",
    frontmatter={"tags": ["docs"]},
)  # "inserted", then "unchanged", "updated" or "revived" on later calls
conn.commit()  # the store never ends the caller's transaction
```

### Tables

`records` and `record_versions` are aligned with the backend's
`content.markdown` and `content.markdown_versions`: a column the backend has
carries the backend's name. The other columns are local-only, and the store has
no column for what the backend fills itself (its sync stamps, the ecosystem,
the owner and the author, the latest version's id, the public route).

| Table | Columns the backend also has | Local-only columns |
|---|---|---|
| `records` | `id`, `title`, `content`, `content_hash`, `size_bytes`, `frontmatter`, `visibility`, `stage`, `current_version`, `created_at`, `updated_at`, `deleted_at` | `project_id`, `layer`, `kind`, `ref`, `source_key`, `occurred_at`, `changed_at`, `origin_uri`, `origin_rev`, `collector`, `seen_at` |
| `record_versions` | `id`, `document_id`, `version`, `content`, `content_hash`, `size_bytes`, `frontmatter`, `title`, `created_at` | none |
| `record_links` | none | `derived_id`, `raw_id`, `raw_hash` |

- `records` holds one row for a `project_id`, `kind` and `ref`, with an index on
  (`project_id`, `kind`) and one on `source_key`. `record_versions` holds one row
  for a `document_id` (the record's `id`) and `version`; `record_links` one for a
  `derived_id` and `raw_id`.
- `id` is a 36-character UUID, on a record and on each version row.
- `content` is kept byte-exact. `content_hash` is the SHA-256 hex of its UTF-8
  bytes and `size_bytes` their count.
- `frontmatter` is JSON text, `{}` when empty; the functions take and return a
  dict.
- `deleted_at` is null while a record is live, and the time it was tombstoned
  otherwise. Nothing else says whether a record is live.
- `visibility` is `private` and `stage` is `draft` on every record; the store
  has no function that sets them.
- `source_key` is `<scope>:<kind>:<ref>`: the `scope` the caller passes to
  `upsert`, else the `project_id`, else `global`. It is set when the record is
  inserted and never changed.
- A time is an ISO-8601 UTC string with a `+00:00` offset.

The store keeps its schema version under the namespace `apt_local.records` in
the helper's ledger, and never touches `PRAGMA user_version`.

### A database that already holds narratives' tables

`open_store` also adopts the tables this store replaces: narratives' `records`,
`record_versions` and `record_links`, as they are at its schema version 9. The
first open of such a database rebuilds `records` and `record_versions` in the
shape above, in one transaction, and every row is kept:

- `meta` becomes `frontmatter`, `gathered_at` becomes `created_at`, and in
  `record_versions` `record_id` becomes `document_id`. Every other column keeps
  its name and its value, `content` byte for byte.
- A `deleted_at` that was the empty string becomes null; a tombstone keeps its
  time.
- `visibility` is `private`, `stage` is `draft`, and `current_version` is the
  record's highest version number (0 for a record with no version row).
- Each version row gets a UUID `id` of its own, and `size_bytes`, the UTF-8 byte
  count of its content.
- `record_links` already has this shape and is left as it is.
- Every row of `records` and `record_versions` keeps its rowid, gaps left by
  deleted rows included, so an index keyed by those rowids still finds its rows.

The rest of the file is left alone: other tables keep their rows and their
definitions (a column declared `REFERENCES records(id)` still names `records`),
`PRAGMA user_version` is not read or written, and it works with foreign-key
enforcement on or off. The change is recorded as version 1 of
`apt_local.records`, the version a new database gets, so it happens once. When
it fails partway nothing has changed, and the next `open_store` makes it whole.

`open_store` raises `RecordTablesError` (a `MigrationError`) and changes nothing
when the record tables are neither absent nor exactly narratives', and when it
cannot adopt them safely: when the rebuild would lose, break or change something
it does not own (a trigger, an index, a view, a virtual table or a foreign key
that names the tables, for example), or the file holds what the store could not read back. The
full list is the record-store recipe's `adopt-refusals` requirement, and the column-by-column
account is in the recipe, under "Adopting the earlier tables".

### Functions

| Function | What it does |
|---|---|
| `open_store(conn, *, clock=None)` | Applies the store's migrations (the tables on a new database, or narratives' tables rebuilt in this shape); returns the numbers it applied, `[]` when the database is up to date. The connection must have no transaction open. |
| `upsert(conn, *, project_id, kind, ref, content, title="", frontmatter=None, occurred_at="", changed_at="", origin_uri="", origin_rev="", collector="", layer="raw", scope="", now=None)` | Inserts or refreshes one record. Returns `inserted`; `unchanged` when the content is the same (the record is marked seen and takes the new title, frontmatter, times and origin); `updated` when it differs (a version is added); `revived` when the record was tombstoned. |
| `live_refs(conn, project_id, kind)` | The set of the refs of the project and kind's live records. |
| `tombstone(conn, record_id, now=None)` | Marks a live record removed, keeping its content and versions. Returns 1 when it did, 0 when the record was already tombstoned or is unknown. |
| `revive(conn, record_id, now=None)` | Clears a tombstone. Returns 1 when it did, else 0. |
| `tombstone_missing(conn, project_id, kind, seen_refs, now=None)` | Tombstones the project and kind's live records whose ref is not in `seen_refs`; returns how many. |
| `get(conn, project_id=None, kind=None, include_deleted=False)` | Records as dicts, ordered by kind then ref; live ones only unless `include_deleted`. |
| `versions(conn, record_id)` | A record's version rows as dicts, lowest version first. |
| `link(conn, derived_id, raw_id)` | Ties a derived record to a raw record at the raw record's current `content_hash`; a second call for the pair replaces the first. |
| `link_reason(conn, derived_id)` | `a record it rests on was removed` when a linked record is tombstoned or missing, `a record it rests on changed` when one's content changed, else an empty string. |
| `counts(conn)` | One dict for each project and kind: `project_id`, `kind`, `live`, `deleted` and `bytes` (the bytes of live and tombstoned records together). |

A function that writes takes the time it records as `now`, and reads
`apt_local.clock.utc_now()` when none is passed. No function but `open_store`
ends a transaction: after a write the connection is in one, and the caller
commits it or rolls it back.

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
