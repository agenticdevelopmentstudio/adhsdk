---
id: 58181fcf-db64-4a9a-801c-bb93268cf76b
title: "Terminal Sessions Scripting"
type: ingredient
version: 1.0.2
status: review
language: en
created: 2026-12-08
modified: 2026-12-08
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The terminal session scripting element, read and write, shared by every app with terminals: enumerating, making, renaming, selecting, reading and deleting sessions, typing into them, and refusing every private terminal's words."
platforms:
  - swift
  - macos
tags:
  - terminal
  - scripting
  - cocoa-scripting
  - applescript
  - privacy
depends-on:
  - ccb08e0d-f505-4195-adf8-d8ac9208b24c
  - 0ca47bff-576f-4e2a-b3f0-5fc0c73ff859
related:
  - b33dfe6a-991e-4262-9e79-0f29c733beb0
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/Scripting/TerminalSessionsScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/Scripting/TerminalSessionsScripting.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/ScriptableTerminalSession.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/PrivateTerminalViewController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/AppShell/Scripting/ScriptableElementCollection.swift (adhsdk)
---

# Terminal Sessions Scripting
## Overview

The `terminal session` element of the shared scripting dictionary, in one
feature and one sdef fragment, so the Kitchen, ADTerminal and ADGit answer
one vocabulary from one source. A session is reachable from the application
(every session: the terminal windows' first, then each project window's
terminal panes, in window order), from a project window (its panes'
sessions, in every tab) and from a pane (its own sessions). A script can
read a session's name, title, directory, branch, foreground process,
summary, scrollback and screen; rename it; show it; type into it with
`send text`; open one with `make new (terminal session)` (the parentheses are needed: the dictionary's older `new terminal session` command, whose name a saved script may use, would otherwise take the words); and close one with
`delete`. A private terminal's session is listed so a script can see that it
is there, and nothing more: the privacy UI is the one part of the apps that
scripting leaves out.
## Behavioral Requirements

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
## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface. The one state it reports, `running`, is covered under Behavioral Requirements (**send-text**).
## Accessibility
Not applicable: this surface renders nothing. The terminal's own accessibility element is the terminal view's.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| terminal-sessions-scripting-001 | make-in-named-pane, make-name | `make new (terminal session) with properties {pane id:P, name:"build"}` on a loaded terminal pane P | A new session named "build" in P; the reply is its specifier. |
| terminal-sessions-scripting-002 | rename, select | Set `name` to "x", then `selected` to true | The sidebar shows "x", and the pane shows it. |
| terminal-sessions-scripting-003 | send-text | `send text "echo hi" & return to S`, then read `contents of S` | `contents` ends with "hi". |
| terminal-sessions-scripting-004 | delete-closes | `delete` the last session of a pane | `errAEEventFailed`; the session stays. |
| terminal-sessions-scripting-005 | private-listed, private-words-refused | Read `private` and `contents` of a private pane's session | `private` is true; `contents` fails with `NSOperationNotSupportedForKeyScriptError`. |
| terminal-sessions-scripting-006 | private-no-command | `send text "ls" to` a private session | `NSOperationNotSupportedForKeyScriptError`; nothing typed. |
| terminal-sessions-scripting-007 | make-at-container | `make new (terminal session) at P with properties {name:"x"}`, P a loaded terminal pane | A new session in P; its `pane id` is P's id. |
| terminal-sessions-scripting-008 | make-name | `make new (terminal session) with properties {name:"   "}` | `errAEEventFailed`; the count of terminal sessions is unchanged. |
## Edge Cases

- A pane on a tab never shown has no shell and lists no session until it loads.
- A session id may be given in any case and with surrounding whitespace.
- `send text` with no `to` skips a private session even when it is the one shown.
- `send text … to session s`, where `s` holds a session, and `to session (id of s)` reach the command as unevaluated references; each names that session, and one that names no session fails with `-1728`, never typing into the session shown.
- `make` with a blank name opens nothing: the refusal comes before the session is made.
- `make … at` a project window with no terminal pane open fails rather than opening one elsewhere.
- A window that is not in the window list (minimized or ordered out) ranks behind every listed one for the default place.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `windows` | project window manager | the shared manager | The project windows whose terminal panes scripts see. |
| `terminalWindows` | closure | none | The app's terminal windows, front first; an app without them passes none. |
## Deep Linking
Not applicable: no URL opens a session, and none opens a private terminal.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates it; every build and channel answers.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy

A private terminal is the privacy UI, which scripting leaves out on purpose.
Its session is listed, so a script can tell a pane is there, but every value
that carries its words or names what it covers (contents, screen, title,
summary, directory, branch, foreground process) is refused, and no command
types into it, closes it or reveals it. Everything else this surface hands a
script is already on the user's screen. It makes no network transmission.
## Logging

| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes

- **AppKit**: Cocoa Scripting, through the shared scripting router's
  element collection, with the sessions as `NSObject` wrappers whose
  `objectSpecifier` is a unique-id specifier on the application. A refused
  read sets the current script command's error number and string and returns
  nil, since a key-value read cannot throw.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/Scripting/TerminalSessionsScripting.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/Scripting/TerminalSessionsScripting.sdef-fragment` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/TerminalSession/ScriptableTerminalSession.swift` | confirmed (1.0.0) |

## Design Decisions

- **List the private session, refuse its words.** Leaving it out would let a
  script count sessions wrongly and make `delete` and `selected` disagree with
  the screen; listing it with `private` true says it is there and nothing more.
- **`contents` is the scrollback**, the standard text-suite name, so scripts
  written for other terminals' dictionaries read it unchanged.
- **One fragment for every app**, so the Kitchen, ADTerminal and ADGit cannot
  drift apart.
## Compliance

Separation of concerns passes: enumeration, lookup and the commands are one
feature, and the session wrapper only answers values. Error handling passes:
every refusal is a script error with a number and a sentence. Unit-test
coverage is pending the Test phase.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2026-12-08 | Mike Fullerton | make at a container, front-most default place, blank names refused before opening, private sessions not counted for delete |
| 1.0.1 | 2026-12-08 | Mike Fullerton | send text resolves a reference or its id to the session it names |
| 1.0.0 | 2026-12-08 | Mike Fullerton | First version (applescript-read-write phase 4): terminal sessions read and write in every app, private sessions listed and refused. |
