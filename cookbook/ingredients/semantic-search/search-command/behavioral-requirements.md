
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

