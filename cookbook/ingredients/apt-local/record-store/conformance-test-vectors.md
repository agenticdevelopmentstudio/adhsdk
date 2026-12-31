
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
