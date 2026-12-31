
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
