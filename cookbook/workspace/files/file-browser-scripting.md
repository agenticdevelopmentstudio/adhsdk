---
id: 9a93ce5c-a9db-43d6-b941-6a58cace9475
title: "File Browser Scripting"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-08
modified: 2026-12-08
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The file browser window scripting element, read and write: making and closing File Browser windows, reading and setting their root, selection, filter and Hide Excluded Content, and expanding and collapsing folders by path."
platforms:
  - swift
  - macos
tags:
  - files
  - file-browser
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - ccb08e0d-f505-4195-adf8-d8ac9208b24c
  - ab6d7655-9476-4318-8c36-f431686e2d23
  - b307116d-3ab8-422a-b031-885710e11e70
related:
  - 58181fcf-db64-4a9a-801c-bb93268cf76b
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/FileBrowserWindowsFeature.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/Scripting/ScriptableFileBrowserWindow.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/Scripting/FileBrowserCommands.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/Scripting/FileBrowserWindowsFeature.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/ViewControllers/FileBrowser/FileBrowserViewController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/ViewControllers/FileBrowser/Views/FileTreeOutlineViewController.swift (adhsdk)
---

# File Browser Scripting
## Overview

The `file browser window` element of the shared scripting dictionary, with
the `expand folder` and `collapse folder` commands. A script can list the
File Browser windows, make one on a folder and close it; read and set the
folder it browses (`root`), what its tree selects (`selection`), its filter
field (`filter`) and Hide Excluded Content (`hides excluded`); and expand or
collapse a folder's row by path. `open file browser` keeps working unchanged,
and none of it brings the app forward.
## Behavioral Requirements

The names below (`file browser window`, `fileBrowserWindows`, `root`,
`selection`, `filter`, `hides excluded`, `expand folder`, `collapse folder`)
are the AppleScript dictionary vocabulary this surface implements, its
external interface.

- **one-feature**: the element and both commands MUST come from the File Browser windows feature and its one sdef fragment.
- **enumeration**: the application's file browser windows MUST be its open File Browser windows, in the order they opened, recomputed on every read.
- **lookup-by-id**: a window MUST be found by its id case-insensitively, and its object specifier MUST be `file browser window id "<id>"` of the application.
- **make-on-folder**: `make new file browser window with properties {root:P}` MUST open P where `open file browser` would and reply with that window; a missing or empty root, or one that is not a folder, MUST fail with `errAEEventFailed`.
- **root-replaces**: setting `root` MUST browse the new folder in the window's place and frame, as the breadcrumb's Browse does, and the window's `id` MUST become the new window's; a path that is not a folder MUST fail with `errAEEventFailed` and change nothing.
- **selection**: `selection` MUST answer the selected item's path, or empty; setting it to a path inside the window's folders MUST reveal and select it, setting it to empty MUST select nothing, and any other path MUST fail with `errAEEventFailed`.
- **filter**: `filter` MUST answer the filter field's text; setting it MUST filter the tree as typing it would.
- **hides-excluded**: `hides excluded` MUST answer and set Hide Excluded Content.
- **expand-collapse**: `expand folder P [in W]` MUST expand P's row, and its ancestors', in W, and `collapse folder` collapse it, replying whether the row is now so; W is a window or its id, the front File Browser window when omitted; a row still loading MUST be retried for up to three seconds; a path that is not a folder inside W's folders MUST fail with `errAEEventFailed`, and no window with `-1728`.
- **delete-closes**: `delete` MUST close the window.
- **open-file-browser-unchanged**: `open file browser P` (`WptOpFlB`) MUST keep its behaviour and never make the app active.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface; the states it reports are the window's own (its root, selection, filter and exclusion setting).
## Accessibility
Not applicable: this surface renders nothing. The windows and editors it drives keep their own accessibility elements.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| file-browser-scripting-001 | make-on-folder | `make new file browser window with properties {root:F}`, F a scratch folder | A File Browser window on F; the reply is its specifier. |
| file-browser-scripting-002 | selection | Set `selection` to F/a.txt, then read it | The tree selects a.txt; `selection` is its path. |
| file-browser-scripting-003 | filter | Set `filter` to "b", then read it | The tree shows only matches; `filter` is "b". |
| file-browser-scripting-004 | hides-excluded | Set `hides excluded` to false, then read it | false; excluded items show. |
| file-browser-scripting-005 | expand-collapse | `expand folder F/sub`, then `collapse folder F/sub` | true, then true; the row opens, then closes. |
| file-browser-scripting-006 | root-replaces | Set `root` to G | The window browses G in the same frame; its id changes. |
| file-browser-scripting-007 | delete-closes | `delete file browser window 1` | The window closes. |
| file-browser-scripting-008 | selection | Set `selection` to a path outside the root | `errAEEventFailed`; the selection is unchanged. |
## Edge Cases

- Setting `root` to the folder of another open File Browser window brings that window into this one's frame and closes this one.
- `expand folder` on a folder deep in the tree expands every ancestor first; one whose parent has not loaded its children yet is retried.
- `collapse folder` on a folder already collapsed replies true.
- A path given with `~` or through a symbolic link is matched by its canonical path.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `windows` | project window manager | the shared manager | The manager whose File Browser windows scripts see. |
## Deep Linking
Not applicable: no URL opens a File Browser window through this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates it; every build and channel answers.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy

Everything this surface hands a script is a path already on the user's screen
in a File Browser window. It makes no network transmission.
## Logging

| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes

- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection, with each window an `NSObject` wrapper whose `objectSpecifier`
  is a unique-id specifier on the application; `expand folder` suspends its
  command while it retries a row that is still loading.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/Scripting/ScriptableFileBrowserWindow.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/Scripting/FileBrowserCommands.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/FileBrowserWindow/Scripting/FileBrowserWindowsFeature.sdef-fragment` | unverified |

## Design Decisions

- **`root` replaces the window.** A File Browser window is one folder's window
  (its id is that folder's row), so a new root is the breadcrumb's Browse: the
  window on the new folder takes the old one's frame. Its id changes with it,
  so a reference a script holds by id must be asked for again.
- **Expand and collapse are commands**, not a property, because they act on a
  path inside the tree rather than on the window.
## Compliance

Separation of concerns passes: the feature owns the element and commands, and
the browser and its tree own the filter, selection and expansion. Error
handling passes: every refusal is a script error with a number and a
sentence. Unit-test coverage is pending the Test phase.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-08 | Mike Fullerton | First version (applescript-read-write phase 5): File Browser windows read and write, expand and collapse by path. |
