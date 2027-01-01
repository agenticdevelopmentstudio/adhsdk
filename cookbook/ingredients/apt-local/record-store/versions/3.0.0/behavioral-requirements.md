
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
