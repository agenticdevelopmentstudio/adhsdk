
The names below (`terminal session`, `terminalSessions`, `contents`,
`screen`, `private`, `selected`, `pane id`, `send text`) are the AppleScript
dictionary vocabulary this surface implements, its external interface.

- **one-feature-every-app**: the element, its nested `terminalSessions` keys on project windows and panes, and `send text` MUST come from one feature and one sdef fragment that every app with terminals composes; no app may declare its own copy.
- **application-enumeration-order**: the application's sessions MUST be the terminal windows' sessions, front first, followed by each open project window's terminal-pane sessions in window, tab and pane order, recomputed on every read.
- **unloaded-pane-has-none**: a terminal pane whose view has not loaded MUST contribute no session.
- **lookup-by-id**: a session MUST be found by its id case-insensitively, ignoring surrounding whitespace, and the object specifier of every session MUST be `terminal session id "<id>"` of the application.
- **make-in-named-pane**: `make new (terminal session) with properties {pane id:P}` MUST open the session in the terminal pane P names, and MUST fail with `-1728` when no pane has that id and with `errAEEventFailed` when the pane is not a terminal pane or has not loaded.
- **make-at-container**: without a pane id, `make … at C` MUST open the session in C: a terminal pane (failing with `errAEEventFailed` when it is not a terminal pane or has not loaded), or a project window's first terminal pane (failing with `errAEEventFailed` when it has none); any other container MUST fail with `errAEEventFailed`.
- **make-default-place**: with neither a pane id nor a container, `make` MUST open the session in the frontmost of the terminal windows and the front project window by window order (a terminal window first when they tie), else fail with `errAEEventFailed` saying no terminal is open.
- **make-name**: a non-empty `name` in `make`'s properties MUST name the new session, and an empty or all-whitespace one MUST fail with `errAEEventFailed` before any session is opened; the reply MUST be the new session's specifier.
- **rename**: setting `name` MUST rename the session; an empty or all-whitespace name MUST fail with `errAEEventFailed`.
- **select**: setting `selected` to true MUST show the session in its window or pane; setting it to false MUST fail with `errAEEventFailed`, since a place always shows one session.
- **pane-id-read-only-after-make**: setting `pane id` on an existing session MUST fail with the read-only error `-10006`.
- **delete-closes**: `delete` MUST close the session, and MUST fail with `errAEEventFailed` when it is its window's or pane's last session that is not private (a private session is never counted).
- **send-text**: `send text T to S` MUST type T into S exactly as if typed, S being a session, a reference to one or its id; without `to`, the session shown, not private, in the frontmost of the terminal windows and project windows by window order; an unknown id MUST fail with `-1728` and a session whose shell is not running with `errAEEventFailed`.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward.
- **private-listed**: a private terminal pane's one session MUST be listed in every enumeration, with `private` true and `selected` true.
- **private-words-refused**: a private session's `contents`, `screen`, `title`, `terminal summary`, `current directory`, `current branch` and `foreground process` MUST answer `NSOperationNotSupportedForKeyScriptError` and no value.
- **private-no-command**: `send text` to a private session MUST fail with `NSOperationNotSupportedForKeyScriptError` and type nothing, and `delete` of one MUST fail with `NSOperationNotSupportedForKeyScriptError`; no command reveals a private terminal.
- **main-actor**: every read, write and command MUST run on the main actor.
