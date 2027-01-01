
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| search-command-001 | status-line, status-no-model, status-opens | `status --db <new path>` | exit 0; one line with `documents` 0, `passages` 0, `pending` null, `stamp` null, `model` `no --model given` |
| search-command-002 | status-line | `status --db <new path> --model <path>`, an embedder that loads | `pending` 0, the embedder's `stamp`, `model` `ok` |
| search-command-003 | status-line, status-no-vectors-made | the same on a database with two documents staged and no vector | `documents` 2, `passages` 2, `pending` 2, twice in a row |
| search-command-004 | status-model-failure | `--model <path>`, a function that throws | exit 0; `pending` and `stamp` null, the error's text in `model` |
| search-command-005 | bad-command-line, error-event | no argument; `reindex`; `status --db <path> --bogus`; `status --db`; `status --db <path> --model`; `status`; `index --db <path>`; `index --db <path> --model x --ids` | each exits 2 with one error event, nothing on stdout, and no file at the path |
| search-command-006 | flag-value | `status --db --model x`; `status --db ""` | exit 2 |
| search-command-007 | not-built-yet | `search --db <path>` | exit 2, one error event whose reason names `search`, and no file at the path |
| search-command-008 | database-failure | `status --db <missing directory>/x.db` | exit 4, one error event |
| search-command-009 | version | `--version` with program `p` and version `1.2.3` | `p 1.2.3`, exit 0 |
| search-command-010 | status-ignores-stdin | `status` with input lines that record being read | none is read |
| search-command-011 | status-opens | `status` on a database that also holds a table of another tool | that table and its rows as before, and no new table but the engine's |
| search-command-012 | index-stages, index-embeds, embedded-event, index-summary | `index` of two new one-passage documents | exit 0; one event with `done` 2 and `pending` 0; `added` 2, `removed` 0, `unchanged` 0, `embedded` 2, `pending` 0, and `seconds` |
| search-command-013 | index-stages, entries-replaced, content-omitted | the same two again, one with its content and one without, each with other entries | `added` 0, `unchanged` 2, `embedded` 0, no event; the new entries are held |
| search-command-014 | index-stages, index-removes | one document new, one the same, one with another title, one with other content, one left out | `added` 3, `unchanged` 1, `removed` 1 |
| search-command-015 | index-removes | no line | every document and entry gone |
| search-command-016 | entry-shape, status-ids | entries with different fields, a repeated entry, an entry `{}`, an empty value and non-ASCII text | `status --ids` gives them back as they were, in order |
| search-command-017 | refused-input, refused-changes-nothing | not JSON; an array; an empty line; an empty `id`; a repeated `id`; no `content` for an `id` not held, or held under another title; `entries` null, an object or a list of strings; a value that is a number; an empty field name | each exits 2 and names the line; no model loaded; documents and entries as before |
| search-command-018 | index-model-failure | a model that does not load; one that throws on the third passage | exit 3; the path in the reason; two vectors kept, and the next run embeds the rest |
| search-command-019 | no-progress, database-failure | a trigger that deletes each new vector; the vector table dropped while embedding | exit 4 after one pass; exit 4 |
| search-command-020 | tables-touched, entries-table-made | a database with the engine's tables filled and embedded, and a `search_records` with rows: every document given with no `content` and with entries | `embedded` 0; the engine's rows and `search_records` as before; the entries held |
| search-command-021 | status-ids | `status --ids` on a new database, and on one with documents and no entries table | the status line alone; each document with `entries` `[]`, and no entries table made |
| search-command-022 | keys-once, refused-input, refused-changes-nothing | one entry with `é` in both forms; one entry with the same name twice, once written with an escape; a line with `content` twice; a line with a byte that is not UTF-8 | each exits 2 and names the line, and the key given twice; no model loaded; documents and entries as before |
| search-command-023 | keys-once, entries-replaced | two entries, one with each form of `é`, and the same name in a third | exit 0; `status --ids` gives each name back with the bytes it had |

