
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

