# apt-local: the SQLite helper and the record store

Status: merged and in the code since apt-local 0.1.4 (`packages/local/pyproject.toml`).
Built by the development contract `python-record-store` (opened 2026-12-30), the
first of six contracts that remove what narratives duplicates. No narratives file
changed: narratives adopts the store in a later contract.

This doc is the *why* and the shape. The rules live elsewhere, and this doc does
not restate them:

- how to use the package, its functions and the tables, column by column:
  [`packages/local/README.md`](../../packages/local/README.md);
- the helper's rules (opening, migrations, the ledger, every failure path):
  the recipe [`cookbook/ingredients/apt-local/sqlite-database`](../../cookbook/ingredients/apt-local/sqlite-database.md)
  (draft);
- the store's rules (tables, upsert, tombstones, links, adopting narratives'
  tables, `adopt-refusals`): the recipe
  [`cookbook/ingredients/apt-local/record-store`](../../cookbook/ingredients/apt-local/record-store.md)
  (draft).

## What it is and where it sits

`apt-local` (folder `packages/local/`, import name `apt_local`) is adhsdk's second
Python package, beside `packages/terminal/` (the `apt` CLI). It is standard
library only, runs on Python 3.9 and later, and is imported from the checkout
with `packages/local/src` on `sys.path`; nothing is installed.
`pyproject.toml` keeps a hatchling `[build-system]` table like the terminal
package's, with `dependencies = []`: the build requirement matters only to
someone building a wheel.

| Module | Holds |
|---|---|
| `database.py` | `open_database`, `open_database_readonly` |
| `migrations.py` | `Migration`, `apply_migrations`, `schema_version`, `migration_history`, the errors `MigrationListError`, `SchemaTooNewError`, `MigrationTransactionError` |
| `clock.py` | `utc_now` |
| `records.py` | the record store: `open_store`, `upsert` and the rest, `NAMESPACE = "apt_local.records"`, `MIGRATIONS` |
| `records_schema.py` | the store's table and index statements, shared by a new database and the rebuild |
| `legacy_records.py` | adopting narratives' record tables (migration 1's legacy branch) |
| `search.py` | the client of the `semantic-search` command, described in [semantic-search-command.md](semantic-search-command.md) |

`__init__.py` re-exports nothing. Registration in the repo:

- abstractr tier `local-toolkit` (`.abstractr.json`), named beside
  `terminal-toolkit` so the tier name stays off an import specifier;
- versionr product `apt-local` (`.versionr.json`);
- cookbook code root `packages/local/src/apt_local` (group `apt-local`, kind
  logic, platform python) in `cookbook/cookbook.json`. The sqlite-database recipe
  owns that location and claims its three files by file rows (`database.py`,
  `migrations.py`, `clock.py`); the record-store recipe claims its three
  (`records.py`, `legacy_records.py`, `records_schema.py`) the same way, and the
  search-client recipe claims `search.py`, because
  `cookbook-project ingredients implements` allows one owner per location. A
  folder row with no trailing `/` claims no file, which is why the
  sqlite-database recipe moved from one folder row to three file rows;
- `deployment/run-local-ci` step `apt-local` (after `no-retired-names`, before
  `install`): unittest discovery in `packages/local` with `PYTHONPATH=src` under
  `python3`, and again under `/usr/bin/python3` (3.9 on macOS) when that file
  exists. `deployment/run_local_ci_test.py` checks the step's commands.

Tests are `unittest`, under `packages/local/tests/`, one file per area
(`test_database.py`, `test_migrations.py`, `test_clock.py`, `test_imports.py`,
`test_records_*.py`, `test_legacy_*.py`, `test_search_*.py`), with shared
builders in `support.py` and `search_support.py` and narratives' schema in
`legacy_fixture.py`. `test_imports.py` allows only listed stdlib modules, which
is why the adopting code's SQL normalizer avoids `re`.

## The SQLite helper: decisions and why

- **The path is always the caller's.** No setting, environment variable or home
  directory is read; a `db_path` setting and the function that resolves it
  belong to the calling tool, not to this package.
- **No pragma on open, and no `PRAGMA user_version`.** This overrides two cookbook
  guidelines on purpose: `adc-implementing-data-schema-evolution` (track the
  version in `user_version`) and `adc-implementing-data-database` (turn on WAL).
  Several tools share one file, so the version is kept per namespace, and the
  caller owns the connection's settings.
- **A 60-second lock wait by default** (`timeout=60.0`), not the sqlite3 module's
  5: narratives, the first consumer, opens with 60 after a 5-second wait failed
  a carding run while a read held the lock. It is a connect argument, not a
  pragma.
- **Both opens read `sqlite_master` once**, so a path holding something other
  than a database fails at the open with `sqlite3.DatabaseError`, not at the
  first query. `open_database_readonly` returns `None` only when nothing is at
  the path; it builds its URI with `Path.as_uri`, so spaces and non-ASCII
  characters are percent-encoded.
- **The ledger is one table**, `apt_local_migrations (namespace, version,
  applied_at, PRIMARY KEY (namespace, version))`, one row per applied migration;
  a namespace's version is its highest row, 0 when it has none. It matches the
  Swift `SchemaHistory` (`packages/apple/AgenticDeveloperHubSDK/Database/SchemaHistory.swift`).
  Costly to change later: it is written into every database the helper migrates.
- **A migration is a function taking the connection, never SQL text.** That is
  what lets the store's rebuild run without `executescript`, which commits.
- **One transaction per migration, begun with an explicit `BEGIN IMMEDIATE`.**
  Under Python 3.9 the sqlite3 module opens a transaction by itself only before
  DML, so a `CREATE` or `ALTER` would otherwise commit at once. `COMMIT` and
  `ROLLBACK` run as statements, so `isolation_level` does not matter. The version
  is read once without a lock, so an up-to-date database never takes the write
  lock, and again under the lock, so two processes never apply the same number.
- **A savepoint around each migration** is how a migration that committed,
  rolled back or ran `executescript` is noticed: the helper's release fails.
- **A call with a transaction already open is refused** and that transaction is
  left as it was: the caller owns the transaction, and the helper never commits
  a caller's pending work. Nothing else in the package commits.
- **An out-of-order migration list is applied by number**; a gap, a repeat, a
  first number other than 1 or a non-integer is refused (`MigrationListError`).
- **The helper does not try to tell whether a failed migration committed.**
  Phase 7 built commit detection (a ledger row written first, then a per-attempt
  mark in an `apt_local_migration_marks` table) and narrowed it over many review
  rounds; every round found a case where its proof was false or it changed
  behaviour (SQLite's own rollback, races, a pending cursor, a locked lookup, a
  denying authorizer, `journal_mode=OFF`). It was removed whole: there is no
  marks table, no `uuid`, no `journal_mode` read. A migration that raises reaches
  the caller as its own exception after the helper rolls back what is open; one
  that returns with the savepoint gone is a `MigrationTransactionError` about the
  failed release.
- **One net leaves no transaction open**, or says it may be open. Every failure
  after the helper begins a migration's transaction goes through one choke point
  that runs `ROLLBACK` while a transaction is open. When that rollback fails with
  the transaction still open, the caller gets a `MigrationTransactionError` that
  says the transaction may still be open and what it holds, the original error
  chained. Only an `Exception` is wrapped; `KeyboardInterrupt` and `SystemExit`
  go on as themselves.
- **The docs promise only what holds on every path.** Each absolute claim was
  checked against each code path and narrowed or given its exception. Outcomes
  are promised only for a migration that keeps the recipe's
  `migration-must-not-commit`. An error message names only what the helper
  observed. Nothing is claimed about the file's lock after `ROLLBACK`: that
  follows the connection's `locking_mode`. The docs name every statement the
  helper runs besides the migration's, so a caller's authorizer can allow them.

## The record store: decisions and why

- **Aligned with the backend.** `records` and `record_versions` carry the names
  of the adhub backend's `content.markdown` and `content.markdown_versions`
  columns wherever the backend has one. Columns the backend fills itself (sync
  stamps, ecosystem, owner, author, latest version id, public route) are left
  out. Sync is the sixth contract, in `apt-terminal`.
- **Narratives' function signatures are kept**, with `meta` renamed
  `frontmatter` and a `scope` argument added to `upsert`. Narratives' other
  record functions (work stats, inspect state, inspect runs) belong to its
  collectors (the fourth contract); its redaction count stays narratives'.
- **`visibility` and `stage` exist with their defaults** (`private`, `draft`) and
  no setter: a setter waits for the work that needs one.
- **The clock is read as `apt_local.clock.utc_now` at each call** (the module is
  imported, not the function), so a test patches one place.
- **Two departures from narratives, kept on purpose:**
  - reviving a tombstoned record through `upsert` with the same content moves
    `updated_at`, because `updated_at` is the column a later sync reads to find
    changed rows, and narratives' own `revive` already moves it;
  - `link_reason` reports a removed linked record before a changed one, because
    narratives returns whichever problem its unordered query meets first, so the
    same data could give either answer.

## Adopting narratives' record tables

A database holding narratives' `records`, `record_versions` and `record_links`
(as at its schema version 9, narratives commit `fa9b110b`) has no version under
`apt_local.records`, exactly like a new one. So the legacy branch lives **inside
migration 1, not a migration 2**: migration 1 creates the tables when none
exist, rebuilds them when all three are exactly narratives', and otherwise
raises `RecordTablesError` (a `MigrationError`) with nothing changed. Both kinds
of database end at version 1 in the same shape, so the change happens once.

The rebuild's mechanics were chosen so the whole change is one transaction under
the helper's `BEGIN IMMEDIATE` with no pragma the helper would have to set:

- each of `records` and `record_versions` is copied aside, dropped, created again
  from the same statement a new database gets (`records_schema.py`), refilled,
  and the copy dropped once the row counts match;
- no table is renamed, so SQLite never rewrites another table's `REFERENCES`
  clause and `legacy_alter_table` does not matter; the one pragma is
  `defer_foreign_keys = ON`, which SQLite clears when the transaction ends;
- each row keeps its rowid, through an `apt_local_rowid` column in the working
  copy, so an index keyed by rowid (narratives' FTS5 tables) still finds its
  rows;
- an adopted version's `size_bytes` is counted inside SQLite
  (`length(CAST(content AS BLOB))`), which is why a database whose encoding is
  not UTF-8 is refused;
- a record with no version row is adopted with `current_version` 0 and no
  version row is invented: 0 says truthfully that none exists, and narratives
  always writes one, so only a damaged or hand-made file has such a record.

**Refusing rather than guessing.** The rebuild drops and re-creates two tables of
the owner's real story database, so anything it does not know would be lost
without a word. `open_store` accepts the three tables only when every
`sqlite_master` object on them matches narratives' definition after whitespace
and case are normalized, and refuses before writing anything when the rebuild
would lose, break or change something it does not own, or when the file holds
text the store could not read back. The full list is the record-store recipe's
`adopt-refusals`; narratives at `fa9b110b` and the owner's database meet none of
them.

The fixture is a builder, `packages/local/tests/legacy_fixture.py`
(`build_legacy_database(path)`), not a checked-in `.db`, so every test works on
its own new file. Its statements are narratives' `scripts/narratives/db.py`
character for character at `fa9b110b`. If narratives changes those tables before
it adopts the store, the contract that switches narratives over has to bring the
fixture up to date.

## Open

- Narratives does not use `apt_local` yet; a later contract switches it over.
- Sync with the backend (sixth contract, `apt-terminal`) is not built.
- Both recipes are still `draft`.

## Provenance

Derived from the contract's decisions (`devcontract decision list --slug
python-record-store`, D1 to D29) and notes, and from the merged ranges
`4901171f3bec..342600e95337` (phase 1), `342600e95337..426ca44f8d5a` (phase 2),
`bc41643ada8e..6a96e3bc6901` (phase 3), `6a96e3bc6901..396c059125cc` (phase 4)
and `2beeea8998cd..dacdb751d174` (phase 7) on adhsdk main.
