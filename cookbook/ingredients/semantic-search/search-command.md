---
title: "Search Command"
type: ingredient
language: en
license: MIT
summary: "The semantic-search command: index, search and status over a local semantic search database, with caller-named metadata on each document that a query can filter on, as JSON lines with fixed exit codes, held in a library behind one entry function that an executable or a native tool calls."
platforms:
  - swift
  - macos
tags:
  - semantic-search
  - command-line
  - json-lines
  - sqlite
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
id: 3810e147-5dd5-41c2-befa-8d9079525cf2
version: 3.0.0
status: draft
created: 2027-01-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2027 Mike Fullerton
---

# Search Command

A command that answers for a local semantic search database in JSON lines, so a tool in any language can use the engine as a subprocess.

## Overview

`semantic-search` puts a command line in front of `SemanticSearchStore`, the semantic and keyword search engine specified in `docs/specs/ingredients/semantic-search.md`. This ingredient is the whole command: its arguments, its protocol, its exit codes and its operations. It lives in a library, the framework `AgenticDeveloperHubSDKSemanticSearchCLI` (`packages/apple/AgenticDeveloperHubSDK/SemanticSearchCLI/`), behind one entry function.

The executable that connects a process to the library, and the script that builds it, are the recipe `cookbook/ingredients/semantic-search/search-command-build`. The Python wrapper over the built command is `cookbook/ingredients/apt-local/search-client`.

It has three operations: `status` says what a database holds, `index` fills it, and `search` answers queries over it.

## Behavioral Requirements

**Command line**

```
semantic-search status --db PATH [--model PATH] [--ids]
semantic-search index  --db PATH --model PATH
semantic-search search --db PATH [--model PATH]
semantic-search --version
```

- **operation-first**: The first argument MUST be the operation's name or `--version`. The flags after an operation may come in any order; when a flag is repeated its last value counts.
- **db-required**: `--db PATH` MUST be given. It is the database file.
- **model-path**: `--model PATH` is the directory of an embedding model bundle. The command MUST NOT download a model or look for one anywhere else.
- **flag-value**: The value of `--db` and of `--model` is the argument after it. A flag whose next argument is missing, is empty or starts with `--` MUST be refused as a flag with no value. (A path that starts so is written `./--name`.)
- **bad-command-line**: No operation, an unknown operation, a flag the operation does not have (only `status` has `--ids`), a flag with no value, a missing `--db` and an `index` with no `--model` MUST each exit 2 with one error event and nothing on stdout, before stdin is read, the database is opened or the model is loaded.
- **version**: With `--version` as the first argument the command MUST print `<program> <version>`, the two values its caller passed in, and exit 0. Arguments after it are not read.

**Exit codes**

| Code | Meaning |
|---|---|
| 0 | The operation answered. |
| 2 | Bad input: the command line, a line of stdin, or a stdin that cannot be read. |
| 3 | The embedding model could not be loaded or used, by an operation that needs it. `status` does not need it (status-model-failure). |
| 4 | The database could not be opened, read or written. |
| 5 | The answer could not be written to stdout. |

**Output**

- **json-lines**: Each answer MUST be one JSON object on one line of stdout, with its keys in alphabetical order. (`--version` is the one answer that is plain text.)
- **error-event**: A run that exits with a code other than 0 MUST write one line to stderr, `{"event":"error","reason":"<what went wrong>"}`, and the reason MUST NOT be empty.
- **whole-answer**: An operation MUST print its answer only once it has all of it, so a run that exits with 2, 3 or 4 prints nothing on stdout.
- **unwritten-answer**: A line of stdout that cannot be written, the one of `--version` among them, MUST end the run with exit 5. What was written before it stays written, and what `index` committed stays committed.
- **unwritten-event**: A line of stderr that cannot be written MUST be dropped. It changes neither the exit code nor what the run does.
- **closed-stream**: A stream that is closed, and a pipe whose reader is gone, are streams that cannot be written. The process MUST NOT end by a signal for either.

**Input**

- **unreadable-input**: A stdin that cannot be read, from the start or part way through, MUST exit 2 with a reason that says so, unless a line read before the failure is refused first. It MUST NOT be taken for the end of the input: `index` changes no table and `search` prints no answer. An input that was read to its end and has no line is an empty one (index-removes, queries-checked-first).

**Status**

- **status-line**: `status` MUST print this line first:

  | Key | Value |
  |---|---|
  | `documents` | How many documents the database holds. |
  | `passages` | How many passages those documents are split into. |
  | `pending` | How many passages have no vector from the loaded model; null when no model is loaded. |
  | `stamp` | The loaded model's stamp; null when no model is loaded. |
  | `model` | `ok` when the model loaded; otherwise why none is loaded. |

- **status-no-model**: With no `--model`, `model` MUST be `no --model given`.
- **status-model-failure**: When the model does not load, `status` MUST still exit 0 and print its line, with the failure's text in `model`.
- **status-opens**: `status` opens the database for writing. A file that does not exist is created, in a directory that must exist, and the engine creates whichever of its own tables are missing. Where none is missing, `status` MUST NOT begin a write transaction of its own. The opener writes in two cases: it switches a file that is not in WAL mode to it, and when the file's journal (`-wal`) is missing or empty it makes and drops a table in a transaction that takes the write lock (`BEGIN IMMEDIATE`), because a reader needs a journal that is not empty. The journal is empty or missing once the last connection to the database has closed. So a write lock that another process holds does not stop `status` while the journal holds something, as it does from the moment a running `index` has opened the database. In the two cases `status` waits for that lock, and exits 4 when it does not get it in time (Edge Cases). `status` MUST NOT create any other table, and MUST NOT change a document, a passage, a vector or an entry.
- **status-no-vectors-made**: `status` MUST NOT embed a pending passage.
- **status-ignores-stdin**: `status` MUST NOT read stdin.
- **status-ids**: With `--ids`, `status` MUST then print one line per held document, ordered by `id`, with its `id`, its `title` and its `entries`: a list of the objects it was indexed with, in the order they were indexed, empty when it has none.
- **database-failure**: A database that cannot be opened, or that fails while an operation uses it, MUST exit 4.

**Index**

`index` makes the database hold the documents on stdin and no others, then embeds what has no vector.

- **index-line**: Each line of stdin MUST be one JSON object in UTF-8, one per document, with no key but these:

  | Key | Value |
  |---|---|
  | `id` | A string that is not empty. |
  | `title` | A string; it may be empty. |
  | `content` | The document's text, a string. Omitted or null: keep the held text (content-omitted). |
  | `entries` | The document's metadata: a list of objects (entry-shape). Omitted: an empty list. |
- **entry-shape**: Each entry MUST be an object whose keys are field names the caller chooses and whose values are strings. A field name MUST NOT be empty. Entries of one document may have different fields, and no field is declared anywhere.
- **keys-once**: No object on a line (the line itself, or one inside it) may give the same key twice. Two keys are the same when they are canonically equivalent Unicode, as Swift compares strings: `é` as one code point and as `e` with a combining accent are one key. So no value is dropped, and a field name means one field of an entry. Two entries may each use either form, and each keeps the one it was given.
- **content-omitted**: A line with no `content` keeps the text the database holds. It is allowed only when the database holds the `id` under the same `title`.
- **unique-ids**: No two lines may have the same `id`. Ids are the same only when they are the same UTF-8 bytes, and so are titles.
- **refused-input**: A line that breaks one of the five rules above MUST exit 2, with a reason that gives the line's number, counted from 1, and the key when it is an unknown one or is given twice. The number is that of the first such line. An empty line is not a JSON object, so it is refused too.
- **refused-changes-nothing**: Every line MUST be checked before the model is loaded, and the model MUST load before anything is written. A refused run, or one whose model does not load, MUST NOT change any table, and MUST NOT create the database file. (When a line has no `content`, checking it opens an existing database, and the opener may write to it as status-opens says.)
- **index-removes**: A held document that no line names MUST be removed, with its entries. With no line at all that is every document.
- **index-stages**: A document MUST be split into passages again when it is not held, or when its title or its content is not the held one. Otherwise it is unchanged: its passages and their vectors stay.
- **entries-replaced**: The line's entries MUST replace the document's, in the line's order, whether or not the document is unchanged.
- **index-commits**: `index` writes in several transactions. A document's text and its entries MUST be committed in the same one.
- **index-transactions**: A text MUST be split into passages before the transaction that stores it begins. A transaction MUST NOT take another document once it has 32, or once it deletes and adds 1,000 rows or more, counting passages and entries. The time it may take MUST grow with its rows, because one document can have any number of them. So neither many large documents nor one makes every run stop at the same place.
- **index-embeds**: Once the documents are written, `index` MUST embed every passage in the database that has no vector from the loaded model, in passes of at most 64. That includes a passage an interrupted run left, so the next run finishes it, and one whose vector another model made.
- **embedded-event**: After each pass that no error ended, `index` MUST write one line to stderr, `{"done":<n>,"event":"embedded","pending":<n>}`: how many of the passages that waited when embedding began no longer wait, and how many still wait. A run with nothing to embed writes none.
- **no-progress**: A pass that does not lower the number of waiting passages MUST end the run with exit 4.
- **index-summary**: A run that ends well MUST print one line:

  | Key | Value |
  |---|---|
  | `added` | How many documents were split into passages: new ones and changed ones. |
  | `removed` | How many held documents were removed. |
  | `unchanged` | How many documents were unchanged. |
  | `embedded` | How many passages no longer wait for a vector: the last event's `done`, or 0. |
  | `pending` | How many passages wait when the run ends. |
  | `seconds` | How long the writing and the embedding took, in seconds, not counting the reading of stdin and the loading of the model. |

- **index-model-failure**: A model that does not load MUST exit 3 with a reason that holds the path given with `--model`. A model that fails while embedding, or returns a vector that is not of its own length, MUST exit 3; the vectors stored before that stay.

**Search**

`search` answers the queries on stdin, each in the mode and under the conditions its own line gives.

- **query-line**: Each line of stdin MUST be one JSON object in UTF-8, one per query, with no key but these:

  | Key | Value |
  |---|---|
  | `id` | A string that is not empty. |
  | `text` | What to look for: a string that holds more than whitespace. |
  | `terms` | More texts to look for, a list of strings. Only mode-combined uses it. Omitted: an empty list. |
  | `mode` | `keyword`, `semantic` or `combined`. Omitted: `combined`. |
  | `limit` | The most hits to return, a whole number from 1 to 200. Omitted: 10. |
  | `where` | An object that maps a field name to a list of strings (where-rule). Omitted: an empty object. |
  | `range` | An object that maps a field name to an object with `from`, `to` or both, each a string, and no other key (range-rule). Omitted: an empty object. |

  A null is not an omitted key. A field name MUST NOT be empty.
- **refused-query**: A line that breaks query-line, or keys-once or unique-ids read for query lines, MUST exit 2 with the reason refused-input gives a line of `index`.
- **queries-checked-first**: Every line MUST be checked before the model is loaded, and the model MUST be loaded before the database is opened, so a refused run makes no database file. With no line at all the answer is no line.
- **model-when-needed**: A `semantic` or a `combined` query needs the model; a `keyword` query does not. When any query needs it, `--model` MUST be given, or the run exits 2, and the model MUST be loaded once for the whole run. When none does, it MUST NOT be loaded, whether or not `--model` is given.
- **mode-keyword**: A document matches when one of its passages, taken with the document's title, holds every word of `text`. The best match by bm25 comes first. How a text is cut into words is the engine's rule (`docs/specs/ingredients/semantic-search.md`). No character of `text` is an operator, and a text with no letter or digit matches nothing.
- **mode-semantic**: The documents MUST be ranked by the cosine between the vector of `text` and that of their nearest passage, the highest first. A passage with no vector from the loaded model is not found.
- **mode-combined**: The hits MUST be the engine's reciprocal rank fusion of these lists, in this order: the semantic list for `text`, the keyword list for `text`, and one keyword list for each item of `terms`. Each list is read to `limit` documents or to 20, whichever is more, and the fused list is cut to `limit`. A document in several lists is the hit of the first of them that has it.
- **nul-is-a-space**: U+0000 in `text` or in an item of `terms` MUST be read as a space.

Conditions:

- **where-rule**: An entry passes `where` for a field when it has the field and its value is in the list. An entry that does not have the field does not pass, even when the list holds an empty string.
- **range-rule**: An entry passes `range` for a field when it does not have the field, or its value there is empty. Otherwise its value, cut to the length of the bound, MUST be at or after `from` and at or before `to`. A value shorter than the bound is compared as it is: `2026` is before `2026-04`.
- **compared-as-bytes**: Field names, values and bounds are compared by their UTF-8 bytes, as `id`s are, and a value is cut to the bound's number of bytes. Nothing folds case or Unicode normalization: a name or a value with `é` as one code point is another than the one with `e` and a combining accent.
- **no-condition**: An empty list in `where`, an empty string as a bound, and an object in `range` with no bound do not narrow. A query with nothing else has no condition, and every document passes it.
- **one-entry-passes-all**: A document passes a query's conditions when at least one of its entries passes every one of them. Conditions met by two different entries do not count together, and a document with no entries passes no condition.
- **filter-before-limit**: The conditions MUST be applied inside each list that a mode reads, before it is cut, so a document that does not pass takes no place in it.

What is printed:

- **result-line**: `search` MUST print one line for each query, in the order of the lines on stdin:

  | Key | Value |
  |---|---|
  | `id` | The query's `id`. |
  | `hits` | A list of the hits, the best first, at most `limit`, empty when nothing matches. |

- **hit-shape**: Each hit MUST hold:

  | Key | Value |
  |---|---|
  | `document_id` | The document's `id`. |
  | `chunk` | The place of the matching passage in the document, from 0. |
  | `similarity` | The cosine of mode-semantic, a number; null for a hit that came from a keyword list. |
  | `content` | The passage's text. |
  | `entries` | The document's entries that passed every condition, or all of them when the query has none, in the order they were indexed. |

- **one-hit-per-document**: A document MUST appear at most once in the hits of a query, with its best passage in the list it came from.
- **search-model-failure**: A model that does not load MUST exit 3 with a reason that holds the path given with `--model`. A model that fails on a query, or returns a vector that is not of its own length, MUST exit 3 too.
- **search-opens**: `search` opens the database for writing, as `status` does, and a file that does not exist is created. In a database without the engine's documents table every query has no hits, and `search` MUST NOT create a table. In any other the engine creates whichever of its own tables are missing, and where none is missing `search` MUST NOT begin a write transaction of its own. Its opener writes, and waits for another process's write lock, in the two cases status-opens gives. `search` MUST NOT create the entries table, and MUST NOT change a document, a passage, a vector or an entry.
- **search-without-entries**: Where the entries table is missing, `entries` is an empty list, and a query with a condition has no hits.

**Entries table**

- **entries-table**: The entries MUST be kept in one table, `semantic_search_entries`, one row per entry:

  | Column | Type | Value |
  |---|---|---|
  | `document_id` | `TEXT NOT NULL` | The document's `id`. References `semantic_documents(document_id)` with `ON DELETE CASCADE`. |
  | `position` | `INTEGER NOT NULL` | The entry's place in the line's list, from 0. |
  | `fields` | `TEXT NOT NULL` | The entry, as one JSON object of strings. |

  The primary key is (`document_id`, `position`).
- **entries-table-made**: `index` MUST create the table when it is missing. No other operation creates it; where it is missing, no document has entries.
- **tables-touched**: The command MUST NOT read, create or change a table that is neither this one nor the engine's, among them `search_records`. It changes the engine's tables only through the engine.

**Library**

- **one-entry-function**: The library MUST expose the command as one function, `SearchCommand.run`, that takes the arguments, a function that gives the next line of stdin, the program name, the version, a function that receives each stdout line, one that receives each stderr line, and a function that makes the embedder from a model directory. Each of the two that receive a line throws when it cannot write it. It returns the exit status and MUST NOT end the process.
- **lines-without-newline**: Each line handed to either function has no newline at its end; the caller adds it.
- **input-as-read**: The function that gives the next line MUST give it with the bytes it has, without its newline. Bytes that are not UTF-8 are then refused; read as text, they would be replaced in silence.
- **input-end**: That function MUST return nil only when the input was read to its end, and MUST throw when it cannot be read.
- **embedder-from-caller**: The library MUST get the embedder only from the function it is given, so a test passes a fake one.

## Appearance

Not applicable: nothing here has a rendered surface.

## States

Not applicable: the command keeps no state between runs but the database, whose tables are the engine's and the entries table.

## Accessibility

Not applicable: nothing here has a rendered surface.

## Conformance Test Vectors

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

## Edge Cases

- **The database's directory does not exist**: exit 4; the command makes no directory.
- **The file is not a SQLite database**: exit 4.
- **A model path that does not exist**: status-model-failure for `status`, index-model-failure for `index`, and search-model-failure for a `search` that needs the model.
- **A run at a terminal**: `status` does not wait for input (status-ignores-stdin).
- **A `content` that is an empty string**: it is text, not an omitted one. A document whose text is blank is held with no passage, and is unchanged when the next run gives the same text.
- **Two field names in one entry that differ only in Unicode normalization** (one precomposed, one decomposed): refused (keys-once). Two such `id`s are two documents (unique-ids).
- **Two runs of `index` on one database at once**: they are not kept apart. Each commits what it has, and one may exit 4, as it does when a document it found unchanged has another text by the time it stores the entries. The next run that has the database to itself brings it in line with its own input.
- **Several runs that open one new database file at once**, or one run on a file that another process has write-locked while its journal is missing or empty, or while it is not in WAL mode (status-opens): each goes on once it gets the lock, and exits 4 when it does not get it in the time the opener gives it. The busy timeout is five seconds, and the wait can be longer than that (open-retries-busy in `cookbook/data/storage/database`).
- **`search` while `index` runs**: a query sees what has been committed when it reads. It reads the hits and then their entries, so entries replaced between the two can give a hit another list of entries, or an empty one.
- **A database file that cannot be written**: exit 4, for `search` and `status` too, because each operation opens it for writing.
- **A `from` that is after the `to`**: no value passes, so only an entry with an empty value there, or without the field, does.
- **An item of `terms` that is blank, or the same as `text`**: it is a list like any other. A blank one is empty and changes nothing; a repeated one counts again in the fusion.
- **A table named `semantic_search_entries` that something else made, with other columns**: exit 4.

## Configuration

The command line is the whole configuration. The command reads no setting, environment variable or file but the two paths it is given.

## Deep Linking

Not applicable: a command, with no URL scheme or route.

## Localization

Not applicable: reasons are messages for a developer, in English.

## Accessibility Options

Not applicable: nothing here has a rendered surface.

## Feature Flags

Not applicable: no flag gates any of this.

## Analytics

Not applicable: nothing here emits an analytics event.

## Privacy

- **Data collected**: None.
- **Storage**: The engine's tables and the entries table, in the database file the caller names.
- **Transmission**: None.
- **Retention**: `index` removes what index-removes says. `status` and `search` delete nothing.

## Logging

The command keeps no log. What it reports goes to stdout and stderr as Output says.

## Platform Notes

- **Swift**: the framework depends on `AgenticDeveloperHubSDKSemanticSearchStore`, `AgenticDeveloperHubSDKSemanticSearch`, `AgenticDeveloperHubSDKDatabase` and GRDB. Stdin's lines are read as they are asked for, which is what keeps `status` from waiting on a terminal. `DescriptorLines` and `DescriptorWriter` are the library's functions over a file descriptor, for a caller that is a process; such a caller ignores SIGPIPE itself (closed-stream), because that setting is the whole process's. `status` and `index` also read the engine's tables `semantic_documents` and `semantic_passages` directly, and `search` checks that `semantic_documents` is there. The conditions reach the engine as a `SemanticSearchFilter`, a subquery over the entries table. The cascade from `semantic_documents` needs foreign keys enforced on the connection, which is GRDB's default.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/SemanticSearchCLI/` | confirmed (3.0.0) |

## Design Decisions

- **A library with an entry function, and a thin executable.** A test runs the whole command in its own process with a fake embedder, and a native tool can call the command without starting one.
- **`status` reports a model that does not load instead of failing.** Its caller is asking what state things are in, and the model's failure is part of the answer.
- **A value that starts with `--` is a missing value.** Otherwise `--db --ids` would create a database file named `--ids`.
- **The input is the whole of what the database should hold.** The caller never says what to remove, and a run that was interrupted is repaired by running it again.
- **Everything is checked before anything is written.** A half-applied input would remove documents the caller still has.
- **A stdin that cannot be read is a failure of its own.** Read as the end of the input, it would tell `index` to remove every document that comes after it.
- **An unwritten answer has an exit code of its own.** The input, the model and the database may all be good and `index` may have done its work, so none of the other codes would be true. An event that cannot be written is only dropped, because the answer and the exit code do not depend on it.
- **Texts are split outside the transaction.** Splitting counts the tokens of every passage, which took more than a minute for 38 MB with a real model. A transaction that long keeps every other writer out, and the engine's database ends it at its deadline, at the same place in every run.
- **One row per entry, its fields as JSON.** A field then needs no column and no declaration, an entry with no field is still an entry, and `position` gives the order back. A condition on fields runs over the table through SQLite's `json_each`. One row per field, with an index on the value, finds entries faster but was measured at over three times the size and fifty times the time to write, for 32,000 entries of five fields that the JSON form filters in about 30 milliseconds.
- **The entries reference the engine's documents.** Whatever removes a document through a connection that enforces foreign keys removes its entries too.
- **The documents and the entries of a hit are chosen by one condition.** The same SQL text picks the documents inside the engine's search and the entries the hit carries, so both follow the same rules. The two reads are separate, so an `index` that commits between them can still make them differ (Edge Cases).
- **An unknown key is refused, on an index line as on a query line.** Otherwise a misspelled `where` would widen an answer, a misspelled `entries` would replace the held entries with none, and a misspelled `content` would keep the old text, and nobody would see it.
- **The engine's order for short lists is not used.** Combined mode always fuses by reciprocal rank, because it has more than two lists. The engine offers that only for lists of more than 10, which is why each is read to at least 20.
- **Fused by the bytes of the `id`.** The engine fuses by a Swift string, which would take two `id`s that differ only in Unicode normalization for one document.

## Compliance

Not assessed yet: the recipe is a draft.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 3.0.0 | 2027-01-01 | Mike Fullerton | Says when the opener itself takes the write lock, and so when another process's lock stops status and search |
| 2.0.0 | 2027-01-01 | Mike Fullerton | A stdin that cannot be read, an answer that cannot be written, an unknown key on an index line, and what bounds a transaction |
| 1.2.0 | 2027-01-01 | Mike Fullerton | Describes search: the query line, the modes, the conditions and the hits |
| 1.1.0 | 2027-01-01 | Mike Fullerton | Describes index, the metadata entries and their table, and status --ids |
| 1.0.1 | 2027-01-01 | Mike Fullerton | Platform Notes name every framework the library depends on |
| 1.0.0 | 2027-01-01 | Mike Fullerton | Initial creation |
