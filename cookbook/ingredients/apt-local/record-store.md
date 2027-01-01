---
title: "Record Store"
type: ingredient
language: en
license: MIT
summary: "apt_local's record store: the SQLite tables records, record_versions and record_links, aligned with the backend's content.markdown and content.markdown_versions, with an upsert that versions each content change, tombstones that can be revived, links from a derived record to the content it rests on, and writes that never commit."
platforms:
  - python
tags:
  - sqlite
  - records
  - versioning
  - python
depends-on:
  - 14853ef3-f4a2-428d-b77a-749bc5f001c5
related: []
references: []
approved-by: ""
approved-date: ""
id: 1df62015-cd2e-4039-b720-f8cccbc0f795
version: 3.0.1
status: draft
created: 2026-12-31
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Record Store

A store of dated, versioned, never-removed records in a SQLite database, in three tables aligned with the backend's markdown documents.
## Overview

`apt_local.records` (package `apt-local`, `packages/local/`) keeps a tool's gathered material as records. A record is one piece of text with a title and JSON frontmatter, found by the project it belongs to, its kind and its ref. Every change to a record's content appends a version; a record whose source has gone is tombstoned, never removed, and a tombstone can be revived; a link ties a record derived from another to the content it was derived from.

The store is built on the SQLite helper ([adhsdk.ingredient.apt-local.sqlite-database](cookbook:14853ef3-f4a2-428d-b77a-749bc5f001c5)): its schema is one numbered migration list under the namespace `apt_local.records`, so it shares a file with other tools' tables and leaves `PRAGMA user_version` alone.

Its tables are `records`, `record_versions` and `record_links`. `records` is aligned with the backend's `content.markdown` and `record_versions` with `content.markdown_versions`: a column that has a backend column carries the backend's name. `record_links` and eleven columns of `records` are local-only. The store holds no column the backend fills itself, and it never talks to the backend: sending records there is the work of a later sync.

The functions:

| Function | What it does |
|---|---|
| `open_store(conn, *, clock=None)` | Applies the store's migrations to the connection's database; returns the numbers applied. |
| `upsert(conn, *, project_id, kind, ref, content, title="", frontmatter=None, occurred_at="", changed_at="", origin_uri="", origin_rev="", collector="", layer="raw", scope="", now=None)` | Inserts or refreshes one record; returns `inserted`, `unchanged`, `updated` or `revived`. |
| `live_refs(conn, project_id, kind)` | The set of refs of a project and kind's live records. |
| `tombstone(conn, record_id, now=None)` | Marks a live record removed; returns 1 when it did, else 0. |
| `revive(conn, record_id, now=None)` | Clears a tombstone; returns 1 when it did, else 0. |
| `tombstone_missing(conn, project_id, kind, seen_refs, now=None)` | Tombstones a project and kind's live records whose ref is not among those seen; returns how many. |
| `get(conn, project_id=None, kind=None, include_deleted=False)` | Records as dicts, ordered by kind then ref. |
| `versions(conn, record_id)` | A record's version rows as dicts, in version order. |
| `link(conn, derived_id, raw_id)` | Ties a derived record to a raw record at the raw record's current content hash. |
| `link_reason(conn, derived_id)` | Why a derived record no longer rests on what it was linked to, or an empty string. |
| `counts(conn)` | Per project and kind: the records live, the records tombstoned, and their bytes. |

No function commits: after a write the transaction is the caller's to commit or roll back. Only `open_store` commits, through the helper, one transaction per migration.

`open_store` also adopts the three tables of the store this one replaces, narratives' `records`, `record_versions` and `record_links` as they are at its schema version 9: the first open of such a database rebuilds `records` and `record_versions` in the aligned shape with every row kept, once and in one transaction, and leaves the rest of the file as it was. The requirements under **Adopting the earlier tables** say what becomes of each column.
## Behavioral Requirements

**Schema**

- **own-namespace**: `open_store` MUST apply the store's migrations through `apply_migrations` under the namespace `apt_local.records`, and MUST never read or write `PRAGMA user_version`.
- **open-once**: `open_store` on a database already at the store's version MUST change nothing and return an empty list.
- **records-columns**: The table `records` MUST have exactly these columns, in this order. A column with a backend column matches `content.markdown`.

  | Column | Type | Backend column |
  |---|---|---|
  | `id` | `TEXT PRIMARY KEY`, a 36-character UUID | `content.markdown.id` |
  | `project_id` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `layer` | `TEXT NOT NULL DEFAULT 'raw'` | local-only |
  | `kind` | `TEXT NOT NULL` | local-only |
  | `ref` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `source_key` | `TEXT NOT NULL` | local-only |
  | `title` | `TEXT NOT NULL DEFAULT ''` | `content.markdown.title` |
  | `content` | `TEXT NOT NULL DEFAULT ''` | `content.markdown.content` |
  | `content_hash` | `TEXT NOT NULL` | `content.markdown.content_hash` |
  | `size_bytes` | `INTEGER NOT NULL DEFAULT 0` | `content.markdown.size_bytes` |
  | `frontmatter` | `TEXT NOT NULL DEFAULT '{}'`, JSON text | `content.markdown.frontmatter` |
  | `visibility` | `TEXT NOT NULL DEFAULT 'private'` | `content.markdown.visibility` |
  | `stage` | `TEXT NOT NULL DEFAULT 'draft'` | `content.markdown.stage` |
  | `current_version` | `INTEGER NOT NULL DEFAULT 1` | `content.markdown.current_version` |
  | `occurred_at` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `changed_at` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `origin_uri` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `origin_rev` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `collector` | `TEXT NOT NULL DEFAULT ''` | local-only |
  | `seen_at` | `TEXT NOT NULL` | local-only |
  | `created_at` | `TEXT NOT NULL` | `content.markdown.created_at` |
  | `updated_at` | `TEXT NOT NULL` | `content.markdown.updated_at` |
  | `deleted_at` | `TEXT`, null while the record is live | `content.markdown.deleted_at` |

- **versions-columns**: The table `record_versions` MUST have exactly these columns, in this order. Each matches `content.markdown_versions`.

  | Column | Type | Backend column |
  |---|---|---|
  | `id` | `TEXT PRIMARY KEY`, a 36-character UUID of the version row's own | `content.markdown_versions.id` |
  | `document_id` | `TEXT NOT NULL`, the record's `id` | `content.markdown_versions.document_id` |
  | `version` | `INTEGER NOT NULL` | `content.markdown_versions.version` |
  | `content` | `TEXT NOT NULL` | `content.markdown_versions.content` |
  | `content_hash` | `TEXT NOT NULL` | `content.markdown_versions.content_hash` |
  | `size_bytes` | `INTEGER NOT NULL DEFAULT 0` | `content.markdown_versions.size_bytes` |
  | `frontmatter` | `TEXT NOT NULL DEFAULT '{}'`, JSON text | `content.markdown_versions.frontmatter` |
  | `title` | `TEXT NOT NULL DEFAULT ''` | `content.markdown_versions.title` |
  | `created_at` | `TEXT NOT NULL` | `content.markdown_versions.created_at` |

- **links-columns**: The table `record_links` MUST have exactly these columns, in this order. The backend has no table for links.

  | Column | Type | Backend column |
  |---|---|---|
  | `derived_id` | `TEXT NOT NULL`, the `id` of the derived record | local-only |
  | `raw_id` | `TEXT NOT NULL`, the `id` of the record it was derived from | local-only |
  | `raw_hash` | `TEXT NOT NULL`, that record's `content_hash` when the link was made | local-only |

- **renamed-columns**: Three columns carry the backend's name where the store this one replaces had another: `frontmatter` (was `meta`), `created_at` in `records` (was `gathered_at`), and `document_id` in `record_versions` (was `record_id`).
- **one-row-per-key**: `records` MUST hold at most one row for a `project_id`, `kind` and `ref`; `record_versions` at most one for a `document_id` and `version`; `record_links` at most one for a `derived_id` and `raw_id`. A second row is refused by the database.
- **indexes**: `records` MUST have the index `idx_records_project_kind` on (`project_id`, `kind`) and the index `idx_records_source_key` on `source_key`.
- **no-backend-filled-columns**: No table has a column named `sync_version`, `sync_stamped_at`, `sync_txid`, `ecosystem_id`, `owner_kind`, `owner_id`, `author_kind`, `author_id`, `latest_version_id`, `public_route` or `is_deleted`.
- **own-tables-only**: The store MUST read and write no table other than its three.

**Adopting the earlier tables**

The earlier tables are narratives' `records`, `record_versions` and `record_links` at its schema version 9. A database that holds them has no version recorded for the store's namespace, so the store tells it from a new one by its tables.

- **adopt-detect**: The store's first migration MUST look for the tables `records`, `record_versions` and `record_links`, and every schema object in `sqlite_master` whose `tbl_name` is one of them, the names compared with letter case ignored. When there is none it creates the three tables and the two indexes. It adopts them only when all three tables exist, each one's definition (its `sql`) is narratives' statement for it at schema version 9, and the only other objects on the three are the indexes SQLite makes for a key (`sql` null) and narratives' `idx_records_project_kind` on `records(project_id, kind)` and `idx_records_source_key` on `records(source_key)`, each with narratives' definition. The accepted statements are one constant of the package (`NARRATIVES_SCHEMA` in `legacy_records.py`), and each definition is compared with its whitespace collapsed, no space around a parenthesis or a comma, and letter case ignored; nothing else is normalized, so a definition with an SQL comment differs. In every other case (one or two of the tables; a table with another column, constraint, foreign key, generated column, `COLLATE` or `WITHOUT ROWID`; an index of the same name with another definition; or any other index or trigger on the three) it MUST raise `RecordTablesError` naming each object that differs, before it writes anything.
- **adopt-records**: Adopting MUST rebuild `records` with the columns of **records-columns** and one row for each earlier row. What becomes of each earlier column:

  | Earlier column of `records` | In the rebuilt `records` |
  |---|---|
  | `id` | `id`, the same value |
  | `project_id` | `project_id`, the same value |
  | `layer` | `layer`, the same value |
  | `kind` | `kind`, the same value |
  | `ref` | `ref`, the same value |
  | `source_key` | `source_key`, the same value |
  | `title` | `title`, the same value |
  | `content` | `content`, the same bytes |
  | `content_hash` | `content_hash`, the same value |
  | `size_bytes` | `size_bytes`, the same value |
  | `meta` | `frontmatter`, the same text |
  | `occurred_at` | `occurred_at`, the same value |
  | `changed_at` | `changed_at`, the same value |
  | `origin_uri` | `origin_uri`, the same value |
  | `origin_rev` | `origin_rev`, the same value |
  | `collector` | `collector`, the same value |
  | `gathered_at` | `created_at`, the same value |
  | `seen_at` | `seen_at`, the same value |
  | `updated_at` | `updated_at`, the same value |
  | `deleted_at` | `deleted_at`: null where it was the empty string (a live record), else the same value (a tombstone keeps its time) |

  The three columns the earlier table lacks are filled so: `visibility` is `private` and `stage` is `draft` (the columns' defaults) on every row, and `current_version` is the highest `version` among the record's earlier version rows, 0 for a record that has none.
- **adopt-versions**: Adopting MUST rebuild `record_versions` with the columns of **versions-columns** and one row for each earlier row. What becomes of each earlier column:

  | Earlier column of `record_versions` | In the rebuilt `record_versions` |
  |---|---|
  | `record_id` | `document_id`, the same value |
  | `version` | `version`, the same value |
  | `content` | `content`, the same bytes |
  | `content_hash` | `content_hash`, the same value |
  | `title` | `title`, the same value |
  | `meta` | `frontmatter`, the same text |
  | `created_at` | `created_at`, the same value |

  The two columns the earlier table lacks are filled so: `id` is a new random UUID for each row, 36 characters, no two alike, and `size_bytes` is the number of UTF-8 bytes of the row's `content`, counted inside SQLite.
- **adopt-links**: The earlier `record_links` has the store's own three columns, `derived_id`, `raw_id` and `raw_hash`, and the same primary key. Adopting MUST leave the table and its rows as they are: it is not rebuilt.
- **adopt-same-shape**: After adopting, the columns and the indexes of the three tables MUST be those of a database the store created new, the indexes `idx_records_project_kind` and `idx_records_source_key` included.
- **adopt-once**: Adopting is the store's migration 1, recorded in the helper's ledger as version 1 of `apt_local.records`, the same version a new database gets. A later `open_store` MUST change nothing: no row is rewritten and no version row gets another `id`. A database the store created new is never run through the change.
- **adopt-whole**: The change MUST run whole inside the one transaction the helper gives the migration and MUST never end it, as the SQLite helper recipe's **migration-must-not-commit** says. A step that fails, a refusal included, raises out of the migration, and adopting catches nothing: what the file then holds, what is recorded for the namespace and what reaches the caller are as that recipe's **failure-rolls-back** says. While the namespace has no recorded version, the next `open_store` runs the whole change again.
- **adopt-rest-untouched**: Adopting MUST leave every other table's rows and definition as they are: a column declared `REFERENCES records(id)` in another table still names `records` and still finds its record, and `PRAGMA foreign_key_check` reports no row it did not report before. Every adopted row of `records` and `record_versions` keeps the rowid it had in the earlier table, gaps left by deleted rows included, so anything keyed by those rowids (an FTS5 index with `content_rowid='rowid'`) still finds its rows. It never reads or writes `PRAGMA user_version`, and leaves the connection's `foreign_keys` setting as it found it.
- **adopt-foreign-keys**: Adopting MUST work with foreign-key enforcement on or off. It sets `PRAGMA defer_foreign_keys` for its transaction, which SQLite clears when the transaction ends, and no other pragma.
- **adopt-refusals**: Once **adopt-detect** has found narratives' tables, adopting MUST still raise `RecordTablesError`, before it writes anything, when carrying on would lose or change something outside the three tables that it does not own, which their definitions cannot show: a database whose text encoding is not UTF-8; a value in any column of `records`, `record_versions` or `record_links` that is SQLite text but not valid UTF-8, since the store's reads decode every text column and could never return its row (each value is read as its bytes, a batch of rows at a time, and decoded before anything is written, and the error names the table, the column and up to five of the rows' rowids); a view, a trigger on another table, or a virtual table (a `table` row of `sqlite_master` whose statement begins `CREATE VIRTUAL TABLE`, spacing and letter case ignored, such as an FTS5 table whose `content` is `records`), whose SQL names `records` or `record_versions` as a whole word, letter case ignored, since the renamed columns would break it (the tables a virtual table keeps its own data in, an FTS5 table's `_data`, `_idx`, `_content`, `_docsize` and `_config`, are ordinary tables and are not looked at, so narratives' own FTS5 tables `text_index`, `text_index_sources` and `text_index_facts`, which name no table of the store's, are adopted and left as they are); whether enforcement is on or not, a foreign key in any table, `record_links` among them, that references `record_versions` with any parent columns or none (adopting replaces both its primary key and its `record_id` column), or that references `records` naming parent columns other than exactly `id` (one naming none means `id` and is adopted), each read from `PRAGMA foreign_key_list` with the parent's name compared with letter case ignored, since the rebuilt table would leave it a foreign key mismatch; with foreign-key enforcement on, another table's reference to `records` or `record_versions` with `ON DELETE CASCADE`, `SET NULL` or `SET DEFAULT`; or a name the rebuild would create that another schema object already holds, each found in `sqlite_master` whatever the object's type (table, view, index or trigger) with letter case ignored, and each clash named: `apt_local_legacy_records` or `apt_local_legacy_record_versions`, the names of the copies it works from, held by anything at all, or `idx_records_project_kind` or `idx_records_source_key`, the names the rebuilt `records` gives its indexes, held by anything but narratives' index of that name on `records`, which is dropped with the table. A trigger or another index on the three, a generated column and a table declared `WITHOUT ROWID` never reach these checks: **adopt-detect** refuses them.

**Upsert**

- **upsert-inserted**: `upsert` for a `project_id`, `kind` and `ref` with no row MUST insert the record and return `inserted`. The record has a new UUID `id`, `visibility` `private`, `stage` `draft`, `current_version` 1, a null `deleted_at`, and `created_at`, `seen_at` and `updated_at` equal to the time of the call; and one version row numbered 1 with a UUID `id` of its own and `document_id` equal to the record's `id`.
- **upsert-unchanged**: `upsert` with content whose hash equals the live record's MUST return `unchanged`, add no version row and leave `content`, `current_version`, `updated_at` and `collector` as they were. It sets `seen_at` to the time of the call and `title`, `frontmatter`, `occurred_at`, `changed_at`, `origin_uri` and `origin_rev` to the values given.
- **upsert-updated**: `upsert` with content whose hash differs from the live record's MUST return `updated`, add a version row numbered one above the record's highest version row, and set `current_version` to that number. It sets `content`, `content_hash`, `size_bytes`, `title`, `frontmatter`, `occurred_at`, `changed_at`, `origin_uri`, `origin_rev`, `collector`, `seen_at` and `updated_at`. Earlier version rows are left as they were.
- **upsert-revived**: `upsert` for a tombstoned record MUST return `revived` and set `deleted_at` to null and `updated_at` to the time of the call. With the same content it adds no version row and otherwise does what `unchanged` does; with different content it does what `updated` does.
- **version-snapshot**: A version row's `content`, `content_hash`, `size_bytes`, `frontmatter` and `title` MUST equal the record's at the time the version was written. A later change to the record's `title` or `frontmatter` alone changes no version row.
- **fixed-on-insert**: `id`, `created_at`, `layer`, `source_key`, `visibility` and `stage` are set when the record is inserted, and no later `upsert` changes them.
- **missing-project**: A `project_id` of `None` MUST be stored as the empty string, in every function that takes one to write or to match a project and kind.

**Content**

- **byte-exact**: `content` MUST be stored and read back with the same UTF-8 bytes: no line ending, trailing space, final newline, byte-order mark or other character is added, removed or changed.
- **content-hash**: `content_hash` MUST be the SHA-256 of the content's UTF-8 bytes, as 64 lowercase hex characters, and `size_bytes` MUST be the number of those bytes. Both are computed from the content alone, on the record and on each version row.
- **frontmatter-json**: `frontmatter` MUST be stored as the JSON text of the dict given, `{}` when none or an empty one is given, and read back as a dict by `get` and `versions`.

**Source key**

- **source-key**: `source_key` MUST be `<scope>:<kind>:<ref>`, where the scope is the `scope` the caller passes when it is not empty, else the `project_id` when it is not empty, else `global`. The kind and the ref are used whole, colons included.

**Tombstones**

- **tombstone**: `tombstone` MUST set a live record's `deleted_at` and `updated_at` to the time of the call, leave its content and its version rows, and return 1. On a record already tombstoned, or an id with no record, it MUST change nothing and return 0.
- **revive**: `revive` MUST set a tombstoned record's `deleted_at` to null and `updated_at` to the time of the call, leave its content and its version rows, and return 1. On a live record, or an id with no record, it MUST change nothing and return 0.
- **tombstone-missing**: `tombstone_missing` MUST tombstone each live record of the project and kind whose `ref` is not among the refs given, and return how many it tombstoned. Records whose ref is given, records already tombstoned, and records of another project or kind are left as they were. The refs may be any number.

**Links**

- **link**: `link` MUST store one row for the `derived_id` and `raw_id`, with `raw_hash` the raw record's current `content_hash`, or the empty string when no record has that id. A row already there for the pair is replaced.
- **link-reason**: `link_reason` MUST return `a record it rests on was removed` when a record the derived record is linked to is tombstoned or has no row, else `a record it rests on changed` when a linked record's `content_hash` differs from the link's `raw_hash`, else the empty string. A derived record with no link returns the empty string.

**Reads**

- **get**: `get` MUST return records as dicts keyed by column name, ordered by `kind` then `ref`; only live ones unless `include_deleted` is true; only those of `project_id` when one is given, and of `kind` when one is given. `frontmatter` is a dict, and a live record's `deleted_at` is `None`.
- **versions**: `versions` MUST return a record's version rows as dicts in ascending `version` order, `frontmatter` a dict; an empty list for an id with no version.
- **live-refs**: `live_refs` MUST return the set of the `ref` of each live record of the project and kind.
- **counts**: `counts` MUST return one dict for each `project_id` and `kind` that has a record, ordered by `project_id` then `kind`, with the keys `project_id`, `kind`, `live` (records with a null `deleted_at`), `deleted` (tombstoned records) and `bytes` (the sum of `size_bytes` over both).

**Transactions and time**

- **never-commits**: No function of the store but `open_store` commits or rolls back. After a write the connection is in a transaction, and the caller's rollback undoes the write whole.
- **time-from-caller**: Each write MUST use the `now` the caller passes as the time of the call, and `apt_local.clock.utc_now()` when none is passed. Times are stored as the strings given: ISO-8601 UTC with a `+00:00` offset.
## Appearance

Not applicable: this is a library with no rendered surface.
## States

Not applicable as a visual-state table. A record has two states, told apart by `deleted_at` alone:

| State | `deleted_at` | Reached by |
|-------|--------------|------------|
| Live | null | `upsert` (`inserted`, `revived`), `revive` |
| Tombstoned | the time it was tombstoned | `tombstone`, `tombstone_missing` |
## Accessibility

Not applicable: this is a library with no rendered surface.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| record-store-001 | records-columns, versions-columns, links-columns | `open_store` on a new database | `PRAGMA table_info` of each table lists exactly the columns above, in order |
| record-store-002 | own-namespace | `open_store` on a database whose `user_version` is 9 | `schema_version(conn, "apt_local.records")` is 1; `user_version` is 9 |
| record-store-003 | open-once | `open_store` twice, a record upserted and committed between | the second call returns `[]`; the record is still there |
| record-store-004 | upsert-inserted | `upsert` of project `p1`, kind `doc`, ref `a.md`, content `one`, `now` `2026-01-01T00:00:00+00:00` | `inserted`; `current_version` 1; `created_at`, `seen_at` and `updated_at` are that time; one version row numbered 1 |
| record-store-005 | upsert-unchanged | the same content again with a new title, at a later `now` | `unchanged`; one version row; `updated_at` is the first time, `seen_at` the later one; the title is the new one |
| record-store-006 | upsert-updated, version-snapshot | content `two` at a later `now` | `updated`; `current_version` 2; version 1 still holds `one`, version 2 holds `two` |
| record-store-007 | upsert-revived | tombstone the record, then `upsert` the same content | `revived`; `deleted_at` is null; no version row added |
| record-store-008 | upsert-revived | tombstone the record, then `upsert` different content | `revived`; `deleted_at` is null; a version row added |
| record-store-009 | byte-exact, content-hash | content `"a\r\nb  "` | reads back with the same bytes; `size_bytes` 6 |
| record-store-010 | content-hash | content `"né 日本"` | `size_bytes` 10, the UTF-8 byte count, not 5 |
| record-store-011 | content-hash | empty content | `content_hash` `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`; `size_bytes` 0 |
| record-store-012 | source-key | scope `abc123`, project `p1`, kind `doc`, ref `R.md` | `abc123:doc:R.md` |
| record-store-013 | source-key | no scope, project `p1` | `p1:doc:R.md` |
| record-store-014 | source-key | no scope, empty project, kind `memory`, ref `m.md` | `global:memory:m.md` |
| record-store-015 | tombstone | `tombstone` twice, at two times | `deleted_at` is the first time; the calls return 1, then 0 |
| record-store-016 | revive | `revive` on a tombstoned record, then again | 1, then 0; `deleted_at` is null |
| record-store-017 | tombstone-missing | refs `a`, `b`, `c` live in project `p1` kind `doc`; `tombstone_missing(conn, "p1", "doc", ["a"])` | returns 2; `a` is live; a record of another kind is live |
| record-store-018 | link, link-reason | `link(derived, raw)`, then `link_reason(derived)` | `raw_hash` is the raw record's `content_hash`; the reason is the empty string |
| record-store-019 | link-reason | the raw record's content then changes | `a record it rests on changed` |
| record-store-020 | link-reason | the raw record is then tombstoned; or the link names an id with no record | `a record it rests on was removed` |
| record-store-021 | never-commits | `upsert`, then `conn.rollback()` | `conn.in_transaction` was true; no record and no version row remain |
| record-store-022 | counts | project `p1` kind `doc`: two live records of 3 and 4 bytes, one tombstoned of 5 | `{"project_id": "p1", "kind": "doc", "live": 2, "deleted": 1, "bytes": 12}` |
| record-store-023 | adopt-detect, adopt-same-shape | `open_store` on a database holding the three earlier tables | returns `[1]`; `PRAGMA table_info` and `PRAGMA index_list` of the three tables equal a new database's |
| record-store-024 | adopt-records | an earlier record with `meta` `{"a": 1}`, `gathered_at` `2026-01-01T00:00:00+00:00`, `deleted_at` the empty string, and versions 1 and 2 | `frontmatter` `{"a": 1}`; `created_at` that time; `deleted_at` null; `current_version` 2; `visibility` `private`; `stage` `draft` |
| record-store-025 | adopt-records | an earlier record with `deleted_at` `2026-02-01T00:00:00+00:00` | `deleted_at` is still that time |
| record-store-026 | adopt-versions | an earlier version row of record `r1`, version 1, content `"né 日本"` | `document_id` `r1`; `size_bytes` 10; `id` 36 characters, shared with no other row |
| record-store-027 | adopt-once | `open_store` again on the adopted database | returns `[]`; every row, each version's `id` included, is as it was |
| record-store-028 | adopt-whole | the change made to fail after `records` is rebuilt | the error is raised; the three tables have their earlier columns and rows; `schema_version(conn, "apt_local.records")` is 0; the next `open_store` returns `[1]` |
| record-store-029 | adopt-rest-untouched | another table with a column `REFERENCES records(id)` and a row, `user_version` 9, enforcement on or off | the table's definition and rows are unchanged; `PRAGMA foreign_key_check` returns no row; `user_version` is 9 |
| record-store-030 | adopt-detect | a database whose `records` has neither the earlier columns nor a recorded version | `RecordTablesError`; nothing changes |
## Edge Cases

- **A connection with a transaction open** is refused by `open_store` (the helper's `MigrationTransactionError`): commit or roll back first. Every other function works inside the caller's transaction.
- **A store function called before `open_store`** fails with SQLite's own error for a missing table.
- **A title or frontmatter change with the same content** is `unchanged`: the record takes the new title and frontmatter, and no version row is written for them.
- **A later `upsert` with another scope** leaves `source_key` as it was set when the record was inserted.
- **The next version number** is one above the highest version row of the record, whatever `current_version` holds.
- **A tombstoned record keeps its key.** An `upsert` for the same project, kind and ref revives that record, with its `id` and its versions; it never inserts a second one.
- **A raw record that appears after a link to its id was made** reads as changed: the link's `raw_hash` is the empty string, which no record's hash equals.
- **A raw record revived with the content it had when linked** reads as unchanged again.
- **A derived record linked to several raw records** is reported as resting on a removed record when any one of them is tombstoned or missing, and as resting on a changed one only when none is.
- **`content` that is not valid Unicode text** (a lone surrogate) cannot be encoded as UTF-8 and is refused with `UnicodeEncodeError` before anything is written.
- **Frontmatter text in the database that is null or empty** reads back as an empty dict.
- **Records of no project** have the empty string as `project_id`, and `get(conn, project_id="")` returns them alone; `get(conn)` with no project returns every project's.
- **An earlier record with no version row** is adopted with `current_version` 0. Its first change of content writes version 1.
- **An earlier version row whose record has no row** is adopted like any other: no row is dropped.
- **An earlier record with a null `id`** cannot be held by the rebuilt table. The change fails with SQLite's error, and what that leaves is as **adopt-whole** says; the earlier table allowed a null there, and narratives never wrote one.
- **Earlier content stored as a blob** is copied as it is, and its `size_bytes` in `record_versions` is the number of its bytes.
- **Earlier text that is not valid UTF-8** (bytes SQLite holds as text, such as `CAST(X'66FF6F' AS TEXT)`), in a row of any of the three tables, is refused with `RecordTablesError` naming the table, the column and the rows, before adopting writes anything: `get`, `versions` or `link_reason` could not read such a row. Once the rows are put right, the next `open_store` adopts the tables.
- **Adopting a large database** writes each row of `records` and `record_versions` twice inside one transaction (a copy, then the rebuilt table), so it needs free disk space of about twice those two tables for as long as it runs. The pages the copies used stay in the file as free pages afterwards: the store never vacuums a file it shares.
- **A view, a trigger on another table, or a virtual table that names `records` or `record_versions`** (`CREATE VIRTUAL TABLE records_fts USING fts5(title, meta, content='records', content_rowid='rowid')`) is refused with `RecordTablesError` before adopting writes anything, since it would fail once the columns are renamed. The names are matched as whole words, so one that names only `records_archive` is let through, and so is an FTS5 table that keeps its own content (narratives' `text_index`), whose `_data`, `_idx`, `_content`, `_docsize` and `_config` tables are never looked at.
- **Rows deleted before adopting** (narratives' trim runs `DELETE FROM records WHERE id IN (...)`) leave gaps in the rowids of `records` and `record_versions`. Adopting keeps every row at the rowid it had, gaps included; a row inserted later takes a rowid no adopted row has.
- **A foreign key in another table that names `record_versions`** (`FOREIGN KEY(rid, v) REFERENCES record_versions(record_id, version)`, or a bare `REFERENCES record_versions`, which meant its old primary key) **or names `records` by a column other than `id`** (`REFERENCES records(source_key)`) is refused with `RecordTablesError` before adopting writes anything, with foreign-key enforcement on or off: the rebuilt tables would leave it a foreign key mismatch. Narratives' own `REFERENCES records(id)`, in `fact_runs`, `facts`, `fact_labels` and `label_calls`, is adopted.
- **One of the three tables, or an object on one, that is not as narratives defines it** is refused with `RecordTablesError` before adopting writes anything, with foreign-key enforcement on or off: a table with another column or constraint, a generated column (`GENERATED ALWAYS AS (...) VIRTUAL` or `STORED`), `WITHOUT ROWID`, an SQL comment, or a foreign key of its own (a `record_links` with `FOREIGN KEY (raw_id, raw_hash) REFERENCES record_versions(record_id, version)`), and any index or trigger on the three but narratives' two indexes. Only whitespace and letter case may differ from narratives' statements, so a `records` created as `CREATE TABLE Records (...)` with narratives' columns is adopted, and an index `my_title` on it (`CREATE INDEX my_title ON Records(title)`) is refused.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `now` (each write function) | ISO-8601 UTC `str` | `apt_local.clock.utc_now()` | The time the write records. |
| `scope` (`upsert`) | `str` | the `project_id`, else `global` | The first part of a new record's `source_key`. |
| `layer` (`upsert`) | `str` | `raw` | The layer a new record belongs to. |
| `clock` (`open_store`) | function returning `str` | `utc_now` | The time the helper records for each migration it applies. |

There is no setting, environment variable or file the store reads.
## Deep Linking

Not applicable: a library, with no URL scheme or route.
## Localization

Not applicable for a rendered surface. `link_reason` returns one of two English sentences, `a record it rests on changed` and `a record it rests on was removed`, which callers compare and show as they are.
## Accessibility Options

Not applicable: this is a library with no rendered surface.
## Feature Flags

Not applicable: no flag gates any of this.
## Analytics

Not applicable: nothing here emits an analytics event.
## Privacy

- **Data collected**: None by the store itself; it holds the text, titles and frontmatter its caller gives it.
- **Storage**: The three tables, in the caller's database file.
- **Transmission**: None. The store never opens a network connection.
- **Retention**: A record, its versions and its links are never removed: a record that is gone is tombstoned, and its content stays.
## Logging

Not applicable: the store logs nothing; it reports through return values and exceptions.
## Platform Notes

- **Python**: three modules. `apt_local/records.py` holds the functions and the store's migration list, `apt_local/records_schema.py` the statements that create the three tables and the two indexes, and `apt_local/legacy_records.py` the adopting of the earlier tables. They use `sqlite3`, `hashlib`, `json`, `uuid` and `typing` from the standard library and the package's own `migrations` and `clock`. Written for Python 3.9. The connection is one from `open_database`, whose rows are `sqlite3.Row`: the store reads columns by name. The `sqlite3` module opens a transaction by itself before an `INSERT` or an `UPDATE`, which is the transaction a write leaves open for the caller.
- **Backend**: the tables are aligned with `content.markdown` and `content.markdown_versions` of the hub backend's Postgres schema. The types differ where SQLite's do: `frontmatter` is JSON text where the backend's is `jsonb`, and a time is an ISO-8601 string where the backend's is a timestamp. Converting them is the sync work's.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| python | `packages/local/src/apt_local/records.py` | confirmed (3.0.0) |
| python | `packages/local/src/apt_local/legacy_records.py` | confirmed (3.0.0) |
| python | `packages/local/src/apt_local/records_schema.py` | confirmed (3.0.0) |

## Design Decisions

- **Aligned with the backend now, before any sync exists.** A column the backend has carries the backend's name, so the later sync sends a row without renaming a field, and the rename is paid once, while one tool uses the tables.
- **The local-only columns stay columns.** `kind`, `ref`, `layer`, `source_key`, `occurred_at`, `changed_at`, `origin_uri`, `origin_rev`, `collector`, `seen_at` and `project_id` are what the store is queried by; the backend has no column for them, and a sync can carry them inside `frontmatter`.
- **Nothing the backend fills itself is stored.** The sync stamps, the ecosystem, the owner and author pairs, the latest version's id and the public route are the backend's to decide, so the store has no column for them.
- **`deleted_at` alone says whether a record is live**, null when it is. The backend's `is_deleted` has no local column: two columns for one fact can disagree.
- **A write never commits.** A caller gathers many records in one transaction and commits when the whole run is good; a store that committed would leave half a run behind a failure.
- **Tombstones, never deletes.** Material that vanished from its source is still what earlier work was derived from, and a source that comes back revives its record with its history.
- **A version per content change, and only per content change.** The hash of the content decides: a new title or new frontmatter refreshes the record without a version.
- **The caller passes the scope of `source_key`.** The store reads no table but its own three, so it cannot look up a project's stable id; the caller that knows it passes it.
- **`source_key` is fixed when the record is inserted.** It is the record's name outside this database, and a name that moved with a later call's scope would point two ways.
- **A version row has an id of its own.** The backend's version rows have one, and a row that is sent later needs the same id each time.
- **The title is the caller's.** The backend derives its own title from the content; which one wins on a push is the sync work's concern.
- **No foreign key between the tables.** The helper sets no pragma, so SQLite would not enforce one, and a link may name a raw record that has no row yet.
- **`updated_at` moves when the content or the tombstone changes**, and not when a record is only seen again: it is what a later sync reads to find what changed.
- **`tombstone` returns the number of records it marked**, as `revive` does, so a caller can tell a record it tombstoned from one that was already gone.
- **Adopting is part of migration 1, not a migration 2.** A database with the earlier tables has no version recorded for the store, exactly like a new one, so migration 1 is what runs on both, and it tells them apart by the tables it finds. Both end at version 1 in the same shape, and a database the store created new never meets the change.
- **Unknown tables are refused, never guessed at.** Tables that are neither absent nor exactly the earlier ones may hold columns the change would drop, so the store stops before touching them.
- **A table is rebuilt under its own name.** The rows are copied aside with their rowids, the table is dropped, created again in the aligned shape, and filled from the copy, each row at the rowid it had, so an index keyed by rowid still matches. No table is renamed, because SQLite rewrites other tables' `REFERENCES` clauses when their target is renamed, and the clauses that name `records` must go on naming it.
- **Foreign keys are deferred, not switched off.** `PRAGMA foreign_keys` cannot change inside a transaction, and the helper sets no pragma. With enforcement on, dropping `records` would break every row that references it; deferring the check to the commit lets the rebuilt rows, which have the same ids, satisfy it again.
- **A record with no version row gets `current_version` 0**, not the column's default of 1: no version 1 exists for it, and the change adds no row of its own.
- **A version's `size_bytes` is counted inside SQLite**, as `length(CAST(content AS BLOB))` in the statement that copies the row. That is the UTF-8 byte count in a UTF-8 database, which is why a database in another text encoding is refused.
- **The earlier tables are recognised by their whole definition, not by their columns.** The one database to adopt holds narratives' statements at schema version 9, so the store compares each of the three tables' definitions in `sqlite_master`, and every index and trigger on them, with those statements, and refuses any other shape (another constraint, a foreign key in one of the three, a generated column, `WITHOUT ROWID`, another tool's index) by that one comparison, not by a list of hazards a new shape could slip past. The rebuilt `records` gets the store's own two indexes, which have narratives' names, columns and kind, so narratives' two are let go. What is still checked is what lies outside the three tables: the text encoding, the text itself, the views, triggers and virtual tables elsewhere that name them, and the foreign keys that reference them.
- **Text that is not valid UTF-8 is refused, not kept.** The store's reads decode every text column, so a row holding such text could never be read by `get`, `versions` or `link_reason`. Adopting reads each value as its bytes and decodes it before it writes anything, a batch of rows at a time so a large database is never held in memory at once, and leaves putting the rows right to their owner.
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

Assessed against `records.py`, `records_schema.py` and `legacy_records.py` in `packages/local/src/apt_local/`. Separation of concerns passes: the functions, the statements that create the tables, and the adopting of the earlier tables are three modules, and the store reads no table but its own three. Unit-test coverage passes: the `test_records_*.py` and `test_legacy_records_*.py` suites hold each requirement and edge case with `unittest`, on a new database and on a fixture in narratives' shape, with foreign-key enforcement on and off, and pass under Python 3.9 and 3.13. Explicit error handling passes: what adopting cannot carry over whole is refused with `RecordTablesError`, naming what it found, before adopting writes anything; content that cannot be encoded as UTF-8 raises `UnicodeEncodeError` before a write; and every other failure is SQLite's own error, raised inside the caller's transaction, which the caller ends, or inside the migration's, where what the helper does and what reaches the caller are as the SQLite helper recipe's failure-rolls-back says.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 3.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 3.0.0 | 2026-12-31 | Mike Fullerton | What a failed adopt leaves and what reaches the caller point to the SQLite helper recipe's failure-rolls-back; a refusal says only that adopting writes nothing before it. |
| 2.0.0 | 2026-12-31 | Mike Fullerton | Adopting counts a version's bytes inside SQLite, refuses a non-UTF-8 database, and lets an index on records go only when its definition is narratives' |
| 1.1.0 | 2026-12-31 | Mike Fullerton | Adopting the earlier tables: what becomes of each column of narratives' records, record_versions and record_links |
| 1.0.1 | 2026-12-31 | Mike Fullerton | A removed linked record is reported before a changed one |
| 1.0.0 | 2026-12-31 | Mike Fullerton | Initial creation |
