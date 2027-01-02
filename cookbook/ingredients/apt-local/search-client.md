---
title: "Search Client"
type: ingredient
language: en
license: MIT
summary: "apt_local.search: runs the semantic-search command from Python with its three streams drained at once, sends it the documents to index and relays its progress, sends it queries and checks that the answers are theirs, returns what each operation prints, and reports a failure as SearchUnavailable or SearchFailed with the command's own reason."
platforms:
  - python
tags:
  - semantic-search
  - subprocess
  - json-lines
  - python
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
id: 191a70ba-9be4-4367-8dd4-216bba6b6eea
version: 1.2.1
status: draft
created: 2027-01-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2027 Mike Fullerton
---

# Search Client

Python access to the semantic-search command: one function per operation, each running the command once.

## Overview

`apt_local.search` (`packages/local/src/apt_local/search.py`) is the Python side of the command specified in `cookbook/ingredients/semantic-search/search-command`. That recipe owns the protocol, what each field means and the exit codes; this one says how Python runs the command and what it gives back or raises.

It has the calls `index`, `search` and `status`.

Like the rest of `apt_local` it uses only the standard library and runs on Python 3.9 and later (the SQLite helper's recipe, `cookbook/ingredients/apt-local/sqlite-database`, states those rules for the package).

## Behavioral Requirements

**Paths**

- **paths-from-caller**: The command's path, the database's path and the model's path MUST come from the caller, each a `str` or a `pathlib.Path`. The module MUST NOT read a setting, an environment variable or a home directory for them.
- **path-not-searched**: A command path with no directory in it means a file in the working directory, never one found on `PATH`.

**Running the command**

- **runner-contract**: A runner is a function `run(argv, stdin_lines, on_stderr)`: the command and its arguments as a list of strings, the lines to write to stdin without their newlines, and a function called with each stderr line, or `None`. It returns `(exit status, stdout, stderr)`, the two outputs as text. It raises `SearchUnavailable` when the command cannot be started.
- **runner-replaceable**: Each call MUST take the runner as its `run` argument, so a test passes its own. The default is `run_command`.
- **streams-at-once**: `run_command` MUST write stdin on one thread and read stdout on another while it reads stderr, so that none of the three can fill up and stop the command.
- **stderr-as-it-comes**: `run_command` MUST pass each stderr line to `on_stderr`, without its newline, when it arrives.
- **stdin-closed**: `run_command` MUST close stdin once the lines are written, and when the command closes its end before that. The second is not an error: the command's exit status says what happened.
- **callback-raises**: When `on_stderr` raises, `run_command` MUST kill the command, wait for it and let the exception reach the caller. An exception from producing a stdin line is treated the same.
- **text-utf-8**: The three streams are UTF-8. Bytes of an output that are not valid UTF-8 are replaced, not raised.

**Errors**

| Class | Raised when |
|---|---|
| `SearchError` | Never itself: the base class of the other two. `reason` holds the text. |
| `SearchUnavailable` | The command's path is not a file, the command cannot be started, or it exits 3. |
| `SearchFailed` | The command exits with any other status but 0, or its stdout is not what the call expects. |

- **reason-from-event**: For a non-zero exit, `reason` MUST be the reason of the last error event on stderr. When there is none, or that reason is empty, `reason` MUST name the exit status, and MUST include the last stderr line that is not JSON when there is one.
- **lines-by-newline**: Output is split at line endings (a newline, a carriage return or the two together), and at no other character that Python's `splitlines` breaks at: a JSON string may hold those, but never a bare line ending.

**Index**

- **index-call**: `index(binary, db, model, documents, *, on_progress=None, progress_interval=None, clock=time.monotonic, run=run_command)` MUST run `<binary> index --db <db> --model <model>` and write each of `documents` to its stdin as one line of JSON, in the order given. A document is a `dict` in the shape of the command's index line; the module does not check it.
- **documents-read-first**: `documents` may be any iterable. It MUST be read to its end, and every line made, on the caller's thread before the command is started. An exception from either reaches the caller.
- **index-summary**: The call MUST return the command's summary object as a `dict`. It MUST raise `SearchFailed` when stdout is not exactly one JSON object that holds every key of the command's index summary.
- **progress-callback**: For each `embedded` event on stderr, `on_progress(done, pending)` MUST be called with the event's two counts, subject to progress-interval. A stderr line that is not a JSON object with `event` `embedded` and a whole number for both counts is ignored.
- **progress-interval**: With `progress_interval`, a number of seconds, the first event MUST be passed on at once, and a later one only when at least that many seconds have passed since the last call. An event that comes sooner is held back, in place of any held before it. When the command has ended and an event is still held, it MUST be passed on then, whatever the time and the exit status. With `None` every event is passed on as it comes.
- **clock-replaceable**: The time MUST be read only from `clock`, a function that returns seconds, so a test sets the time.

**Search**

- **search-call**: `search(binary, db, queries, *, model=None, run=run_command)` MUST run `<binary> search --db <db>`, with `--model <model>` added only when `model` is given, and write each of `queries` to its stdin as one line of JSON, in the order given. A query is a `dict` in the shape of the command's query line; the module does not check it, and does not change it. Which queries need the model is the command's rule: with one of them and no `model`, the command refuses the run and the call raises `SearchFailed`.
- **queries-read-first**: `queries` may be any iterable, and MUST be read as documents-read-first says of documents.
- **no-queries**: With no query the call MUST return an empty list and start nothing; the command's path is not looked at.
- **search-results**: The call MUST return a list with the command's result object for each query, as a `dict` with the query's `id` and its `hits`, in the order of `queries`.
- **results-match-queries**: The call MUST raise `SearchFailed` when the ids on the result lines are not the queries' ids in the queries' order: one missing, one too many, one repeated, two exchanged or one that no query has. Ids are the same only when they hold the same code points.
- **result-shape**: The call MUST raise `SearchFailed` when a result line is not an object with a string `id` and a list `hits`, or when a hit is not an object that holds every key of the command's hit.

**Status**

- **status-call**: `status(binary, db, *, model=None, ids=False, run=run_command)` MUST run `<binary> status --db <db>`, with `--model <model>` added only when `model` is given and `--ids` only when `ids` is true, and no stdin lines. It MUST return the printed object as a `dict`.
- **status-ids**: With `ids` true, the returned `dict` MUST also hold `ids`: a list of the objects on the lines after the first, each with a string `id`, a string `title` and a list `entries`.
- **status-shape**: The call MUST raise `SearchFailed` when the first line is not a JSON object that holds every key of the command's status line, when a line after it is not what status-ids says, or when there is a line after it and `ids` is false.

## Appearance

Not applicable: nothing here has a rendered surface.

## States

Not applicable: each call runs the command once and keeps nothing.

## Accessibility

Not applicable: nothing here has a rendered surface.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| search-client-001 | streams-at-once, stdin-closed | a child fed 20,000 lines of about 1,000 characters that writes 20,000 lines to stderr and echoes what it read | its exit status, its whole stdout and its whole stderr |
| search-client-002 | stderr-as-it-comes | a child that writes a stderr line and then waits for a file the callback makes | it ends; the callback got the line while the child ran |
| search-client-003 | stdin-closed | a child that exits at once without reading a large input | its exit status; no exception |
| search-client-004 | callback-raises | a callback that raises | the same exception; the child is dead and no thread of the call is left |
| search-client-005 | runner-contract | a path with nothing there, a directory, a file that cannot be executed | `SearchUnavailable` |
| search-client-006 | reason-from-event | exit 3, 2 and 4 with two error events | `SearchUnavailable`, `SearchFailed`, `SearchFailed`, each with the last event's reason |
| search-client-007 | reason-from-event | exit 1 with no error event | `SearchFailed` whose reason names 1 |
| search-client-008 | status-shape | exit 0 with nothing, text, a list, an object without `documents`, or two objects | `SearchFailed` |
| search-client-009 | status-call | a runner that records its arguments; `model` and `ids` each given and not | the arguments status-call gives; the printed object back |
| search-client-010 | status-ids | `ids` true and two document lines | the object with both under `ids` |
| search-client-011 | lines-by-newline | a `model` text holding U+2028 | the text whole |
| search-client-012 | index-call, index-summary | a generator of two documents, one with non-ASCII text and one with no `content` | the arguments index-call gives; two lines, each the document as JSON; the summary back |
| search-client-013 | progress-callback | two `embedded` events among other events, text, and events with a count missing or not a whole number | the callback gets the two pairs and nothing else |
| search-client-014 | progress-interval, clock-replaceable | an interval of 10; events at 0, 4, 9, 10, 15 and 19 seconds | the events at 0 and 10 as they come, and the one at 19 when the command has ended |
| search-client-015 | progress-interval | the last event passed on as it came; the command exits 4 with an event held | no second call for it; the held event, then `SearchFailed` |
| search-client-016 | index-summary | exit 0 with nothing, text, a list, a number, an object without `added`, or two objects | `SearchFailed` |
| search-client-017 | documents-read-first | documents that raise, or that JSON cannot hold | the exception; the command is not started |
| search-client-018 | search-call, search-results | two queries, one with every key and one with non-ASCII text and a newline; `model` given and not | the arguments search-call gives; two lines, each the query as JSON; the results back in order |
| search-client-019 | no-queries | an empty list; an empty generator; a command path with nothing there | `[]`; nothing started |
| search-client-020 | results-match-queries | results exchanged, one missing, none, one too many, one repeated, an unknown id, an id in the other Unicode form | `SearchFailed` |
| search-client-021 | result-shape | exit 0 with text, a list, an object without `id` or `hits`, `hits` that is an object, a hit without `entries` | `SearchFailed` |
| search-client-022 | queries-read-first | a generator; queries that raise, or that JSON cannot hold | the results in its order; the exception, and the command is not started |
| search-client-023 | reason-from-event | `search` that exits 3, 2, 4 and 1 | `SearchUnavailable`, and `SearchFailed` for the others, each with the reason |

## Edge Cases

- **A command killed by a signal** has a negative exit status in Python: `SearchFailed`.
- **A command that cannot load a library** is stopped by the system loader with text on stderr and no error event: `SearchFailed`, with the loader's last line in the reason.
- **Paths with spaces** need no quoting: the command is started from a list, with no shell.
- **Text with half of a surrogate pair**, which a Python `str` can hold: it is written as JSON writes it, and the command refuses the line: `SearchFailed`.
- **No documents**: the command is run with no line, and it removes every document. A caller that does not want that checks first.
- **An exception a caller's own runner raises** reaches the caller as it is.
- **No time limit**: a call waits as long as the command runs.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `on_progress` (`index`) | function | `None` | Called as the command embeds, with the two counts of its `embedded` event, `done` and `pending`. |
| `progress_interval` (`index`) | seconds | `None` | The least time between two calls of `on_progress`; progress-interval gives the one exception. |
| `clock` (`index`) | function | `time.monotonic` | What gives the time. |
| `model` (`search`, `status`) | path | `None` | Passed to the command as `--model`. |
| `ids` (`status`) | `bool` | `False` | Ask for one entry per held document. |
| `run` (every call) | runner | `run_command` | What starts the command. |

## Deep Linking

Not applicable: a library, with no URL scheme or route.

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
- **Storage**: None by the module; the command writes the database the caller names.
- **Transmission**: To the command's process, on this machine.
- **Retention**: None.

## Logging

Not applicable: the module logs nothing; it reports through return values and exceptions.

## Platform Notes

- **Python**: `subprocess`, `threading`, `json`, `pathlib`, `time` and `typing` from the standard library. Written for Python 3.9, as the package's other modules are.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| python | `packages/local/src/apt_local/search.py` | confirmed (1.2.1) |

## Design Decisions

- **The caller passes every path.** Where a consumer installs the command and keeps its database is the consumer's, and a module that looked for them would need a rule per consumer.
- **Two error classes.** A caller can carry on without search when it is unavailable; a failure is a fault to report.
- **One process per call.** No process is kept running between calls.
- **The ids are checked though the command promises them.** A caller pairs each result with its query by place, and a result paired with the wrong query would look like an answer.
- **The documents and the queries are read before the command starts.** `run_command` writes stdin on a thread of its own, and a generator that reads a SQLite connection cannot run on another thread than its connection's. It costs the memory of the whole input, which the command holds too.

## Compliance

Not assessed yet: the recipe is a draft.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.1 | 2027-01-01 | Mike Fullerton | Says whose counts on_progress gets |
| 1.2.0 | 2027-01-01 | Mike Fullerton | Describes the search call and the check of its results |
| 1.1.0 | 2027-01-01 | Mike Fullerton | Describes the index call and how its progress reaches the caller |
| 1.0.1 | 2027-01-01 | Mike Fullerton | Says which line endings the runner's text pipes read |
| 1.0.0 | 2027-01-01 | Mike Fullerton | Initial creation |
