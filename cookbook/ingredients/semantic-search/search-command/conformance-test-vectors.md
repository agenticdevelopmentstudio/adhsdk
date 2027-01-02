
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| search-command-001 | status-line, status-no-model, status-opens | `status --db <new path>` | exit 0; one line with `documents` 0, `passages` 0, `pending` null, `stamp` null, `model` `no --model given` |
| search-command-002 | status-line | `status --db <new path> --model <path>`, an embedder that loads | `pending` 0, the embedder's `stamp`, `model` `ok` |
| search-command-003 | status-line, status-no-vectors-made | the same on a database with two documents staged and no vector | `documents` 2, `passages` 2, `pending` 2, twice in a row |
| search-command-004 | status-model-failure | `--model <path>`, a function that throws | exit 0; `pending` and `stamp` null, the error's text in `model` |
| search-command-005 | bad-command-line, error-event | no argument; `reindex`; `status --db <path> --bogus`; `status --db`; `status --db <path> --model`; `status`; `index --db <path>`; `index --db <path> --model x --ids` | each exits 2 with one error event, nothing on stdout, and no file at the path |
| search-command-006 | flag-value | `status --db --model x`; `status --db ""` | exit 2 |
| search-command-007 | model-when-needed, queries-checked-first | `search --db <path>` with a keyword query and then a semantic one; with a query that has no `mode` | exit 2, one error event whose reason names `--model`, and no file at the path |
| search-command-008 | database-failure | `status --db <missing directory>/x.db` | exit 4, one error event |
| search-command-009 | version | `--version` with program `p` and version `1.2.3` | `p 1.2.3`, exit 0 |
| search-command-010 | status-ignores-stdin | `status` with input lines that record being read | none is read |
| search-command-011 | status-opens | `status` on a database that also holds a table of another tool | that table and its rows as before, and no new table but the engine's |
| search-command-012 | index-stages, index-embeds, embedded-event, index-summary | `index` of two new one-passage documents | exit 0; one event with `done` 2 and `pending` 0; `added` 2, `removed` 0, `unchanged` 0, `embedded` 2, `pending` 0, and `seconds` |
| search-command-013 | index-stages, entries-replaced, content-omitted | the same two again, one with its content and one without, each with other entries | `added` 0, `unchanged` 2, `embedded` 0, no event; the new entries are held |
| search-command-014 | index-stages, index-removes | one document new, one the same, one with another title, one with other content, one left out | `added` 3, `unchanged` 1, `removed` 1 |
| search-command-015 | index-removes | no line | every document and entry gone |
| search-command-016 | entry-shape, status-ids | entries with different fields, a repeated entry, an entry `{}`, an empty value and non-ASCII text | `status --ids` gives them back as they were, in order |
| search-command-017 | refused-input, refused-changes-nothing | not JSON; an array; an empty line; an empty `id`; a repeated `id`; no `content` for an `id` not held, or held under another title; `entries` null, an object or a list of strings; a value that is a number; an empty field name; `entires` for `entries`; `contnet` for `content` | each exits 2 and names the line; no model loaded; documents and entries as before |
| search-command-018 | index-model-failure | a model that does not load; one that throws on the third passage | exit 3; the path in the reason; two vectors kept, and the next run embeds the rest |
| search-command-019 | no-progress, database-failure | a trigger that deletes each new vector; the vector table dropped while embedding | exit 4 after one pass; exit 4 |
| search-command-020 | tables-touched, entries-table-made | a database with the engine's tables filled and embedded, and a `search_records` with rows: every document given with no `content` and with entries | `embedded` 0; the engine's rows and `search_records` as before; the entries held |
| search-command-021 | status-ids | `status --ids` on a new database, and on one with documents and no entries table | the status line alone; each document with `entries` `[]`, and no entries table made |
| search-command-022 | keys-once, refused-input, refused-changes-nothing | one entry with `é` in both forms; one entry with the same name twice, once written with an escape; a line with `content` twice; a line with a byte that is not UTF-8 | each exits 2 and names the line, and the key given twice; no model loaded; documents and entries as before |
| search-command-023 | keys-once, entries-replaced | two entries, one with each form of `é`, and the same name in a third | exit 0; `status --ids` gives each name back with the bytes it had |
| search-command-024 | mode-keyword, hit-shape, model-when-needed | a keyword query of two words, with `--model` and without; a document with both words, one with the first | the first document alone, `similarity` null; no model loaded |
| search-command-025 | mode-semantic | a semantic query that shares no word with the nearest document | that document first; `similarity` a number that falls from hit to hit |
| search-command-026 | mode-combined, one-hit-per-document | no `mode`; one document in the semantic list alone, one in the list of a `terms` item, one in all | each once; the one in all lists first |
| search-command-027 | model-when-needed, result-line | keyword, semantic and combined queries in one run | the model loaded once; one line each, in the order given |
| search-command-028 | query-line, filter-before-limit | 210 matching documents: no `limit`, 1, 200; `limit` 1 under a condition only the last-ranked document passes | 10, 1 and 200 hits; that document |
| search-command-029 | mode-keyword, nul-is-a-space | `sync-engine`, `"rewrite`, `a:b`, `(x`, `foo*`, `OR`, `"`, `***`, two words joined by U+0000 | exit 0 for each |
| search-command-030 | where-rule, range-rule, one-entry-passes-all, hit-shape | D1 with entries `team` `a`, `day` `2026-03-05` and `team` `b`, `day` empty; D2 with `team` `b`, `day` `2026-04-01`; D3 with none. No condition; `team` in `a`; in `a`, `b`; in `a` with `day` from `2026-04`; in `b` with `day` from `2026-04`; `day` to `2026-03` | all three, each with all its entries; D1 with its first entry; D1 and D2; none; D1 with its second entry, and D2; D1 with both |
| search-command-031 | no-condition | `where` `{}`, `{"team":[]}`; `range` `{}`, `{"day":{}}`, `{"day":{"from":"","to":""}}` | the hits of a query with neither |
| search-command-032 | compared-as-bytes, where-rule, range-rule | names, values and bounds in both forms of `é`, in two cases, with quotes, `%`, `_`, a backslash, SQL text and U+0000 | only the same bytes match |
| search-command-033 | one-entry-passes-all, hit-shape | generated entries and conditions | a document is a hit exactly when its hit has an entry to carry, and both are what the rules say |
| search-command-034 | refused-query, queries-checked-first | not JSON; an array; bytes that are not UTF-8; an unknown key; a key given twice; an empty, a repeated or a missing `id`; a blank `text`; another `mode`; `limit` 0, 201, 1.5 and `"10"`; a null for any key; `where` and `range` of another shape; an empty field name | each exits 2 and names the line; no model loaded and no answer |
| search-command-035 | search-model-failure, whole-answer | a model that does not load; one that throws on the second query | exit 3; nothing on stdout |
| search-command-036 | search-without-entries, search-opens | a database with the engine's tables filled and no entries table, with and without a condition | no hits; hits with `entries` `[]`; the same tables and rows after |
| search-command-037 | search-opens | a path with no file | exit 0, no hits, and a database with no table |
| search-command-038 | unique-ids, one-hit-per-document | two documents whose `id`s are the two forms of `é`, in each mode | both are hits |
| search-command-039 | unreadable-input, input-end, refused-changes-nothing | `index` and `search` with a stdin that fails at the start, and after two good lines; a descriptor that is a directory, one that is closed, a pipe that fails after one line | exit 2, one error event that names stdin; no model loaded, no answer; documents and entries as before |
| search-command-040 | unwritten-answer, unwritten-event | each operation with a stdout that cannot be written; a bad command line and an `index` of two passes with a stderr that cannot | exit 5 and one error event; exit 2, and exit 0 with the summary |
| search-command-041 | index-transactions | a document of 1,200 passages, then one the database refuses; another process writing while a text is split | exit 4 with the first document held; the other process's write is not kept out |
| search-command-042 | status-opens, search-opens | `status` and `search` on a filled database while another connection, whose writes are in the journal, holds a write transaction | exit 0 |

