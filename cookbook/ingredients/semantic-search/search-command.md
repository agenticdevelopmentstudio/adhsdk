---
title: "Search Command"
type: ingredient
language: en
license: MIT
summary: "The semantic-search command: status over a local semantic search database, as JSON lines with fixed exit codes, held in a library behind one entry function that an executable or a native tool calls."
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
version: 1.0.1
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

Three operations are named. `status` is built. `index`, `search` and the `--ids` switch of `status` are not: not-built-yet says what the command answers until they are.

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

## Appearance

Not applicable: nothing here has a rendered surface.

## States

Not applicable: the command keeps no state between runs but the database, whose tables are the engine's.

## Accessibility

Not applicable: nothing here has a rendered surface.

## Conformance Test Vectors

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

## Edge Cases

- **The database's directory does not exist**: exit 4; the command makes no directory.
- **The file is not a SQLite database**: exit 4.
- **A model path that does not exist**: for `status`, status-model-failure.
- **A run at a terminal**: `status` does not wait for input (status-ignores-stdin).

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
- **Storage**: The engine's tables, in the database file the caller names.
- **Transmission**: None.
- **Retention**: `status` deletes nothing.

## Logging

The command keeps no log. What it reports goes to stdout and stderr as Output says.

## Platform Notes

- **Swift**: the framework depends on `AgenticDeveloperHubSDKSemanticSearchStore`, `AgenticDeveloperHubSDKSemanticSearch`, `AgenticDeveloperHubSDKDatabase` and GRDB. Stdin's lines are a sequence read as it is asked for, which is what keeps `status` from waiting on a terminal. The counts are read from the engine's tables `semantic_documents` and `semantic_passages`.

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

## Compliance

Not assessed yet: the recipe is a draft.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Platform Notes name every framework the library depends on |
| 1.0.0 | 2027-01-01 | Mike Fullerton | Initial creation |
