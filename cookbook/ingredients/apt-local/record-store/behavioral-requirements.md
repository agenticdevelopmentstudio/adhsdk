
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
