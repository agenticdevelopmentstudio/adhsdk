---
id: 3bf96b84-7a8c-49ae-a8f7-32d0e53a5a49
title: "Git Scripting"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-09
modified: 2026-12-09
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The Git windows' scripting surface, read and write: git windows (open a repository, close it), their repositories' branches (make, delete, rename, check out, merge), working-copy changes (stage, unstage, discard) and commits; the commands commit, fetch, pull, push, stash, pop stash, undo and refresh; and pull requests, readable, with check out, show, open in browser and create."
platforms:
  - swift
  - macos
tags:
  - git
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - 6a830cf8-0b95-4ffd-b175-f5cf481490c4
  - bdd3a72d-8810-439b-bad7-ec16233cb2a3
  - a2394ca0-3988-410b-9fc8-e0c9e253fc94
  - ccb08e0d-f505-4195-adf8-d8ac9208b24c
related:
  - dc538674-9ebb-444f-a29c-17296857ac8f
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Window/GitWindowFeature.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Window/GitWindowSession.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Window/GitWindowSession+Actions.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Scripting/GitScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Scripting/GitWorkingCopyScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Scripting/GitScriptRunner.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Scripting/ScriptableGitWindow.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Scripting/GitCommands.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Git/Scripting/GitWindowFeature.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/AppShell/Scripting/StandardScriptCommands.swift (adhsdk)
---

# Git Scripting
## Overview
The Git windows' part of the shared scripting dictionary. A script can list,
open and close `git window`s; read each window's `git repository` (its path,
current branch, operation in progress and whether it is busy); make, delete
and rename its `git branch`es, check one out by setting `current` and merge one
with `merge`; stage and unstage its `git change`s by setting `staged` and
discard one by deleting it; read its `git commit`s; and run `commit`, `fetch`,
`pull`, `push`, `stash`, `pop stash`, `undo` and `refresh`. A repository with a
GitHub remote answers its `pull request`s, with `check out`, `show pull
request`, `open in browser` and `create pull request`. Every write runs the
window's own action, the one its menus and buttons send, with the script
answering the questions the window would ask, and none of it brings the app
forward.
## Behavioral Requirements
The names below (`git window`, `git repository`, `git branch`, `git change`,
`git commit`, `pull request`, `gitWindows`, `gitRepositories`, `gitBranches`,
`gitChanges`, `gitCommits`, `pullRequests`, `current branch`, `operation`,
`busy`, `full name`, `current`, `upstream`, `ahead`, `behind`, `target`,
`start point`, `status`, `staged`, `conflicted`, `sha`, `subject`, `message`,
`author name`, `commit date`, `number`, `draft`, `head branch`, `base branch`,
`checks`, `review`, `commit`, `fetch`, `pull`, `push`, `stash`, `pop stash`,
`undo`, `refresh`, `merge`, `check out`, `show pull request`, `open in
browser`, `create pull request`) are the AppleScript dictionary vocabulary this
surface implements, its external interface.

- **one-feature**: every element and command MUST come from the Git window feature and its one sdef fragment, so an app composes all of it or none of it.
- **one-funnel**: every write MUST run through the window session's `perform(_:)` with the request the window's own views send; the surface MUST NOT run git itself.
- **answers-not-sheets**: a question the action would ask (a branch name, a stash message, a confirmation, a pull request form) MUST be answered by the script's values, never shown; a question the script cannot answer MUST fail the command with `errAEEventFailed` naming it, and nothing MUST change.
- **window-enumeration**: the application's git windows MUST be its open Git windows, recomputed on every read; a window's id MUST be its repository's.
- **window-make**: `make new git window with properties {path:P}` MUST open (or find) the window of the repository holding P, quietly, and answer it once it exists; a P in no repository MUST fail with `errAEEventFailed`; `path` MUST be refused once the window exists.
- **window-delete**: `delete` MUST close the window.
- **branch-enumeration**: a repository's git branches MUST be its local and remote branches, tags excluded, each with id `<repository id>:<full ref name>`.
- **branch-make**: `make new git branch … with properties {name:N}` MUST create N at HEAD, or at `start point` when given, and check it out, as New Branch does; a missing name or an unknown start point MUST fail.
- **branch-delete**: `delete` MUST delete the branch as Delete does; the checked-out branch MUST be refused; an unmerged branch's force confirmation MUST be declined and reported.
- **branch-current**: setting `current` to true MUST check the branch out; false MUST be refused.
- **branch-rename**: setting `name` of a local branch MUST rename it; a remote branch MUST be refused.
- **merge**: `merge B` MUST merge B into the checked-out branch, fast forward allowed; conflicts MUST leave the merge in progress, with `operation` reading `merge`.
- **changes**: a repository's git changes MUST be its staged then its unstaged files; setting `staged` MUST stage or unstage the file; deleting an unstaged change MUST discard it, and a staged one MUST be refused.
- **commits**: a repository's git commits MUST be the history its window shows, newest first, read only.
- **repository-commands**: `commit`, `fetch`, `pull`, `push`, `stash`, `pop stash`, `undo`, `refresh` and `create pull request` MUST act on the given repository, window or id, or the front Git window's repository; each MUST answer only once the action and the window's refresh end, with the action's failure as the script error.
- **commit**: `commit … with message M` MUST commit what is staged; nothing staged (without `amending`) or an empty message MUST fail; it MUST answer the new commit.
- **busy**: a write sent while the window runs another action MUST fail at once with `errAEEventFailed`.
- **pull-requests**: a repository's pull requests MUST be its window's Pull Requests list, none without a GitHub remote; `check out`, `show pull request` and `open in browser` MUST act on one; `create pull request` MUST fail without a GitHub remote and otherwise answer the new pull request.
- **never-foreground**: no read, write or command of this surface MUST bring the app, a window or the browser forward.
- **main-actor**: every read, write and command MUST run on the main actor.

## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface; the states it reports are the Git window's own (its repository, branches, working copy, history, operation and pull requests).
## Accessibility
Not applicable: this surface renders nothing. The Git windows it drives keep their own accessibility elements.
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| git-scripting-001 | window-make | `make new git window with properties {path:"/tmp/repo"}` | The repository's Git window opens behind the front app; the reply is its specifier. |
| git-scripting-002 | branch-make, branch-current | `make new git branch at end of git branches of git repository 1 with properties {name:"topic"}`, then read `current` of that branch | `topic` exists and is checked out. |
| git-scripting-003 | changes, commit | Set `staged of git change 1` to true, then `commit git repository 1 with message "m"` | The change is committed; the reply is the commit, subject `m`. |
| git-scripting-004 | branch-delete | `delete` the checked-out branch | `errAEEventFailed`; the branch remains. |
| git-scripting-005 | answers-not-sheets | `undo` with nothing to undo | `errAEEventFailed` naming why; nothing changes. |
| git-scripting-006 | pull-requests | `create pull request git repository 1` in a repository with no GitHub remote | `errAEEventFailed` naming the missing remote; nothing is pushed. |
| git-scripting-007 | busy | A second write while a push runs | `errAEEventFailed`: the window is busy. |
| git-scripting-008 | changes | `delete` an unstaged change | The file is back to its committed contents. |
## Edge Cases
- A branch, change or pull request gone between a script reading it and acting on it answers `errAEEventFailed` ("the branch is gone"), or `-1728` when the specifier no longer resolves.
- A file staged and then changed again is two changes, one staged and one not, with different ids.
- `make new git window` on a folder already open answers that window.
- A branch made with a `start point` that names a remote branch starts from its commit.
- `push` with no upstream sets it, as Push does.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `sources` | `GitScripting.Sources` | the feature's open Git windows, its open and close, and a quiet URL opener | Where the collections read and what they open, close and show, swappable in tests. |
## Deep Linking
Not applicable: no URL opens a Git window through this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates the surface.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy
The repository a script reads is the one its window shows. Network actions
(fetch, pull, push, the pull request commands) reach the repository's own
remotes and GitHub through `git` and `gh`, as the window's buttons do. This
surface makes no network transmission of its own.
## Logging
| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes
- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collections; windows, repositories, branches, changes, commits and pull
  requests are `NSObject` wrappers whose `objectSpecifier` is a unique-id
  specifier on the application. Commands suspend their Apple Event while the
  action runs.
## Design Decisions
- **The script answers the window's questions.** A write swaps the session's
  presenter for one that answers from the script's values for that one action,
  so the script runs exactly the code the menus run, and a question it did not
  answer is a script error rather than a sheet.
- **Ids carry their window.** Every element's id starts with its repository's
  (its window's) id, so a branch or change names one repository even with
  several windows open.
- **Pending elements.** `make`, `set` and `delete` are synchronous in Cocoa
  Scripting; the git action is not, so the element holds the action's task
  and the command waits for it before answering.
- **No rebase editor.** An interactive rebase needs its editor; a script
  cannot answer it, so the surface has no rebase command.
## Compliance

Separation of concerns passes: the feature owns the elements and commands,
and the window session owns the git actions. Error handling passes: every
refusal is a script error with a number and a sentence. Unit-test coverage is
pending the Test phase.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-09 | Mike Fullerton | First version (applescript-read-write phase 7): git windows, repositories, branches, changes, commits, the repository commands and pull requests. |
