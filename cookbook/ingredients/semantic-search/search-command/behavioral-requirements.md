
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
- **bad-command-line**: No operation, an unknown operation, an unknown flag, a flag with no value and a missing `--db` MUST each exit 2 with one error event and nothing on stdout, before the database is opened or the model is loaded.
- **not-built-yet**: `index`, `search` and `status --ids` MUST be refused like a bad command line, with a reason that says this version does not have them. For `index` and `search` no flag after the name is read first. What they read and print is specified here when they are built.
- **version**: With `--version` as the first argument the command MUST print `<program> <version>`, the two values its caller passed in, and exit 0. Arguments after it are not read.

**Exit codes**

| Code | Meaning |
|---|---|
| 0 | The operation answered. |
| 2 | Bad input: the command line. |
| 3 | The embedding model could not be loaded or used, by an operation that needs it. `status` does not need it (status-model-failure). |
| 4 | The database could not be opened, read or written. |

**Output**

- **json-lines**: Each answer MUST be one JSON object on one line of stdout, with its keys in alphabetical order. (`--version` is the one answer that is plain text.)
- **error-event**: A run that exits with a code other than 0 MUST write one line to stderr, `{"event":"error","reason":"<what went wrong>"}`, and the reason MUST NOT be empty.

**Status**

- **status-line**: `status` MUST print one line:

  | Key | Value |
  |---|---|
  | `documents` | How many documents the database holds. |
  | `passages` | How many passages those documents are split into. |
  | `pending` | How many passages have no vector from the loaded model; null when no model is loaded. |
  | `stamp` | The loaded model's stamp; null when no model is loaded. |
  | `model` | `ok` when the model loaded; otherwise why none is loaded. |

- **status-no-model**: With no `--model`, `model` MUST be `no --model given`.
- **status-model-failure**: When the model does not load, `status` MUST still exit 0 and print its line, with the failure's text in `model`.
- **status-opens**: `status` opens the database for writing. A file that does not exist is created, in a directory that must exist, and the engine creates whichever of its own tables are missing. `status` MUST NOT create, read or change any other table.
- **status-no-vectors-made**: `status` MUST NOT embed a pending passage.
- **status-ignores-stdin**: `status` MUST NOT read stdin.
- **database-failure**: A database that cannot be opened, or that fails while `status` uses it, MUST exit 4.

**Library**

- **one-entry-function**: The library MUST expose the command as one function, `SearchCommand.run`, that takes the arguments, stdin's lines, the program name, the version, a function that receives each stdout line, one that receives each stderr line, and a function that makes the embedder from a model directory. It returns the exit status and MUST NOT end the process.
- **lines-without-newline**: Each line handed to either function has no newline at its end; the caller adds it.
- **embedder-from-caller**: The library MUST get the embedder only from the function it is given, so a test passes a fake one.

