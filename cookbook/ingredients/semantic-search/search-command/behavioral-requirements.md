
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

