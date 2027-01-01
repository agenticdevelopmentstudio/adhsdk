---
title: "Search Command"
type: ingredient
language: en
license: MIT
summary: "The semantic-search command: index and status over a local semantic search database, with caller-named metadata on each document, as JSON lines with fixed exit codes, held in a library behind one entry function that an executable or a native tool calls."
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
version: 1.1.0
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

Three operations are named. `status` and `index` are built. `search` is not: not-built-yet says what the command answers until it is.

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
- **not-built-yet**: `search` MUST be refused like a bad command line, with a reason that says this version does not have it. No flag after the name is read first. What it reads and prints is specified here when it is built.
- **version**: With `--version` as the first argument the command MUST print `<program> <version>`, the two values its caller passed in, and exit 0. Arguments after it are not read.

**Exit codes**

| Code | Meaning |
|---|---|
| 0 | The operation answered. |
| 2 | Bad input: the command line, or a line of stdin. |
| 3 | The embedding model could not be loaded or used, by an operation that needs it. `status` does not need it (status-model-failure). |
| 4 | The database could not be opened, read or written. |

**Output**

- **json-lines**: Each answer MUST be one JSON object on one line of stdout, with its keys in alphabetical order. (`--version` is the one answer that is plain text.)
- **error-event**: A run that exits with a code other than 0 MUST write one line to stderr, `{"event":"error","reason":"<what went wrong>"}`, and the reason MUST NOT be empty.
- **whole-answer**: An operation MUST print its answer only once it has all of it, so a run that exits with a code other than 0 prints nothing on stdout.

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
- **status-opens**: `status` opens the database for writing. A file that does not exist is created, in a directory that must exist, and the engine creates whichever of its own tables are missing. `status` MUST NOT create any other table, and MUST NOT change a document, a passage, a vector or an entry.
- **status-no-vectors-made**: `status` MUST NOT embed a pending passage.
- **status-ignores-stdin**: `status` MUST NOT read stdin.
- **status-ids**: With `--ids`, `status` MUST then print one line per held document, ordered by `id`, with its `id`, its `title` and its `entries`: a list of the objects it was indexed with, in the order they were indexed, empty when it has none.
- **database-failure**: A database that cannot be opened, or that fails while an operation uses it, MUST exit 4.

**Index**

`index` makes the database hold the documents on stdin and no others, then embeds what has no vector.

- **index-line**: Each line of stdin MUST be one JSON object in UTF-8, one per document:

  | Key | Value |
  |---|---|
  | `id` | A string that is not empty. |
  | `title` | A string; it may be empty. |
  | `content` | The document's text, a string. Omitted or null: keep the held text (content-omitted). |
  | `entries` | The document's metadata: a list of objects (entry-shape). Omitted: an empty list. |

  A key that is not in the table is not read.
- **entry-shape**: Each entry MUST be an object whose keys are field names the caller chooses and whose values are strings. A field name MUST NOT be empty. Entries of one document may have different fields, and no field is declared anywhere.
- **keys-once**: No object on a line (the line itself, an entry, or one under a key that is not read) may give the same key twice. Two keys are the same when they are canonically equivalent Unicode, as Swift compares strings: `é` as one code point and as `e` with a combining accent are one key. So no value is dropped, and a field name means one field of an entry. Two entries may each use either form, and each keeps the one it was given.
- **content-omitted**: A line with no `content` keeps the text the database holds. It is allowed only when the database holds the `id` under the same `title`.
- **unique-ids**: No two lines may have the same `id`. Ids are the same only when they are the same UTF-8 bytes, and so are titles.
- **refused-input**: A line that breaks one of the five rules above MUST exit 2, with a reason that gives the line's number, counted from 1, and the key when one is given twice. The number is that of the first such line. An empty line is not a JSON object, so it is refused too.
- **refused-changes-nothing**: Every line MUST be checked before the model is loaded, and the model MUST load before anything is written. A refused run, or one whose model does not load, MUST NOT change any table, and MUST NOT create the database file. (When a line has no `content`, checking it opens an existing database, and the opener may switch the file to SQLite's WAL journal, as `status` does.)
- **index-removes**: A held document that no line names MUST be removed, with its entries. With no line at all that is every document.
- **index-stages**: A document MUST be split into passages again when it is not held, or when its title or its content is not the held one. Otherwise it is unchanged: its passages and their vectors stay.
- **entries-replaced**: The line's entries MUST replace the document's, in the line's order, whether or not the document is unchanged.
- **index-commits**: `index` writes in several transactions. A document's text and its entries MUST be committed in the same one.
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

- **one-entry-function**: The library MUST expose the command as one function, `SearchCommand.run`, that takes the arguments, stdin's lines as bytes, the program name, the version, a function that receives each stdout line, one that receives each stderr line, and a function that makes the embedder from a model directory. It returns the exit status and MUST NOT end the process.
- **lines-without-newline**: Each line handed to either function has no newline at its end; the caller adds it.
- **input-as-read**: The caller MUST pass each line of stdin with the bytes it has, without its newline. Bytes that are not UTF-8 are then refused; read as text, they would be replaced in silence.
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

## Edge Cases

- **The database's directory does not exist**: exit 4; the command makes no directory.
- **The file is not a SQLite database**: exit 4.
- **A model path that does not exist**: status-model-failure for `status`, index-model-failure for `index`.
- **A run at a terminal**: `status` does not wait for input (status-ignores-stdin).
- **A `content` that is an empty string**: it is text, not an omitted one. A document whose text is blank is held with no passage, and is unchanged when the next run gives the same text.
- **Two field names in one entry that differ only in Unicode normalization** (one precomposed, one decomposed): refused (keys-once). Two such `id`s are two documents (unique-ids).
- **Two runs of `index` on one database at once**: they are not kept apart. Each commits what it has, and one may exit 4. The next run that has the database to itself brings it in line with its own input.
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
- **Retention**: `index` removes what index-removes says. `status` deletes nothing.

## Logging

The command keeps no log. What it reports goes to stdout and stderr as Output says.

## Platform Notes

- **Swift**: the framework depends on `AgenticDeveloperHubSDKSemanticSearchStore`, `AgenticDeveloperHubSDKSemanticSearch`, `AgenticDeveloperHubSDKDatabase` and GRDB. Stdin's lines are a sequence read as it is asked for, which is what keeps `status` from waiting on a terminal. `status` and `index` also read the engine's tables `semantic_documents` and `semantic_passages` directly. The cascade from `semantic_documents` needs foreign keys enforced on the connection, which is GRDB's default.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/SemanticSearchCLI/` | planned |

## Design Decisions

- **A library with an entry function, and a thin executable.** A test runs the whole command in its own process with a fake embedder, and a native tool can call the command without starting one.
- **An operation that is not built is refused, never answered.** An empty answer would read as an empty index.
- **`status` reports a model that does not load instead of failing.** Its caller is asking what state things are in, and the model's failure is part of the answer.
- **A value that starts with `--` is a missing value.** Otherwise `--db --ids` would create a database file named `--ids`.
- **The input is the whole of what the database should hold.** The caller never says what to remove, and a run that was interrupted is repaired by running it again.
- **Everything is checked before anything is written.** A half-applied input would remove documents the caller still has.
- **One row per entry, its fields as JSON.** A field then needs no column and no declaration, an entry with no field is still an entry, and `position` gives the order back. A condition on fields runs over the table through SQLite's `json_each`. One row per field, with an index on the value, finds entries faster but was measured at over three times the size and fifty times the time to write, for 32,000 entries of five fields that the JSON form filters in about 30 milliseconds.
- **The entries reference the engine's documents.** Whatever removes a document through a connection that enforces foreign keys removes its entries too.

## Compliance

Not assessed yet: the recipe is a draft.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.0 | 2027-01-01 | Mike Fullerton | Describes index, the metadata entries and their table, and status --ids |
| 1.0.1 | 2027-01-01 | Mike Fullerton | Platform Notes name every framework the library depends on |
| 1.0.0 | 2027-01-01 | Mike Fullerton | Initial creation |
