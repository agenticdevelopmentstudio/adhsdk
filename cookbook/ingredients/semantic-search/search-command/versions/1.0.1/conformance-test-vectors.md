
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| search-command-001 | status-line, status-no-model, status-opens | `status --db <new path>` | exit 0; one line with `documents` 0, `passages` 0, `pending` null, `stamp` null, `model` `no --model given` |
| search-command-002 | status-line | `status --db <new path> --model <path>`, an embedder that loads | `pending` 0, the embedder's `stamp`, `model` `ok` |
| search-command-003 | status-line, status-no-vectors-made | the same on a database with two documents staged and no vector | `documents` 2, `passages` 2, `pending` 2, twice in a row |
| search-command-004 | status-model-failure | `--model <path>`, a function that throws | exit 0; `pending` and `stamp` null, the error's text in `model` |
| search-command-005 | bad-command-line, error-event | no argument; `reindex`; `status --db <path> --bogus`; `status --db`; `status --db <path> --model`; `status` | each exits 2 with one error event, nothing on stdout, and no file at the path |
| search-command-006 | flag-value | `status --db --model x`; `status --db ""` | exit 2 |
| search-command-007 | not-built-yet | `index --db <path> --model x`; `search --db <path>`; `status --db <path> --ids` | exit 2, one error event whose reason names what is missing, and no file at the path |
| search-command-008 | database-failure | `status --db <missing directory>/x.db` | exit 4, one error event |
| search-command-009 | version | `--version` with program `p` and version `1.2.3` | `p 1.2.3`, exit 0 |
| search-command-010 | status-ignores-stdin | `status` with input lines that record being read | none is read |
| search-command-011 | status-opens | `status` on a database that also holds a table of another tool | that table and its rows as before, and no new table but the engine's |

