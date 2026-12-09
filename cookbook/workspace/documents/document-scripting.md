---
id: 18c72391-603b-4980-acbe-37634ee684eb
title: "Document Scripting"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-08
modified: 2026-12-08
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The document and document window scripting elements, read and write: listing the files open in Document panes by window, reading and replacing a document's text through its editor, saving, opening and closing documents, and making and closing Document windows."
platforms:
  - swift
  - macos
tags:
  - documents
  - scripting
  - cocoa-scripting
  - applescript
  - editor
depends-on:
  - ccb08e0d-f505-4195-adf8-d8ac9208b24c
  - 4205c688-865a-4d74-890d-f803ee66fdcb
related:
  - 58181fcf-db64-4a9a-801c-bb93268cf76b
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Editor/Scripting/DocumentScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Editor/Scripting/TextDocumentCoordinator.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Editor/TextDocumentCoordinator.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/DocumentWindow/Scripting/ScriptableDocumentWindow.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/DocumentWindow/Scripting/DocumentWindowsFeature.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/DocumentWindow/DocumentWindowsFeature.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/ViewControllers/DocumentPane/DocumentEditorViewController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/ViewControllers/DocumentPane/DocumentTabsViewController.swift (adhsdk)
---

# Document Scripting
## Overview

The `document` and `document window` elements of the shared scripting
dictionary. A document is a file open in a Document pane: a tab of a Document
window or of a project window's Document pane, one element per file however
many editors show it. A script can list the documents of the application, of
a document window (its tabs) and of a project window (its Document panes'
tabs, in every tab of the window); read a document's name, path, text and
whether it is modified; replace its text, which the editor applies as a paste
over everything would be; write it with `save`; open one with `make`; and
close it with `delete`. A document window can be listed, made on a file and
closed. `open document` keeps working unchanged, and none of it brings the
app forward.
## Behavioral Requirements

The names below (`document`, `documents`, `document window`,
`documentWindows`, `text`, `modified`, `path`, `save`) are the AppleScript
dictionary vocabulary this surface implements, its external interface.

- **owner-of-documents**: the `document` element and `save` MUST be registered by the app's one text document coordinator, so an app without documents answers none, and its fragment MUST declare them once for every app that composes it.
- **one-per-file**: the documents of any container MUST be one element per file, by canonical path, in the order the file is first shown, however many editors show it.
- **application-documents**: the application's documents MUST be every Document pane's files across every open window, recomputed on every read.
- **window-documents-are-tabs**: a document window's documents MUST be the files its tabs show, in tab order, and a project window's MUST be the files its Document panes show, in every tab of the window.
- **lookup-by-path**: a document MUST be found by its id, its file's canonical path, and its object specifier MUST be `document id "<path>"` of the application.
- **text-read**: `text` MUST answer the text the editors show (the open document's), and the file's contents only when the store does not hold it.
- **text-write-through-editor**: setting `text` MUST replace the whole text through an editor that shows the document, never through the store or the file, so that it is one undoable change, marks the document modified and is written by the app's autosave a second later as typing would be; it MUST fail with `-1728` when no editor shows the file and with `errAEEventFailed` when none has loaded it.
- **modified**: `modified` MUST be true while the document has changes not yet written, including changes waiting on the autosave.
- **save-writes-now**: `save D` MUST write D's pending changes at once and reply true once they are on disk, or fail with `errAEEventFailed` and reply false when they could not be written; `save` with no document MUST do so for every open document; D may be a document, a reference to one or a path, and a path the store does not hold MUST fail with `-1728`.
- **make-opens**: `make new document with properties {path:P}` MUST open P where `open document` would, or `at` a document window or project window as a tab of that window's Document pane, and MUST reply once an editor shows it; an optional `text` MUST then be applied as a write; a path that is not a file MUST fail with `errAEEventFailed`.
- **path-make-only**: setting `path` on an existing document or document window MUST fail with the read-only error `-10006`.
- **delete-closes-tabs**: `delete` of a document MUST close every tab showing its file, and MUST fail with `-1728` when none does.
- **document-windows**: the application's `document window` elements MUST be its open Document windows, in the order they opened; `make new document window with properties {path:P}` MUST open P as `open document` would and reply with that window; `delete` MUST close the window.
- **open-document-unchanged**: `open document P` (`WptOpDoc`) MUST keep its behaviour and never make the app active.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface. The one state it reports, `modified`, is covered under Behavioral Requirements (**modified**).
## Accessibility
Not applicable: this surface renders nothing. The windows and editors it drives keep their own accessibility elements.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| document-scripting-001 | make-opens | `make new document with properties {path:P}`, P a scratch file | A Document window shows P; the reply is `document id P`. |
| document-scripting-002 | text-write-through-editor, modified | Set `text of document id P` to "x", then read `modified` | `modified` is true; the editor shows "x"; the file is unchanged until the autosave. |
| document-scripting-003 | save-writes-now | `save document id P` after a write | true; the file's contents are "x"; `modified` is false. |
| document-scripting-004 | window-documents-are-tabs | Read `documents of document window 1` | One document per tab, in tab order. |
| document-scripting-005 | delete-closes-tabs | `delete document id P` | Every tab on P closes; P is no longer a document. |
| document-scripting-006 | path-make-only | Set `path of document 1` | `-10006`. |
| document-scripting-007 | document-windows | `make new document window with properties {path:P}`, then `delete` it | The window opens, then closes. |
| document-scripting-008 | open-document-unchanged | `open document P` | P opens as before; the app is not made active. |
## Edge Cases

- A file shown in two tabs, or in a project window and a Document window, is one document; deleting it closes every tab.
- A Markdown file is a document like any other: its text goes through the Markdown editor.
- A document whose tab has never been shown has no loaded editor: writing its text fails rather than editing the file behind the editor.
- `save` with nothing modified replies true and writes nothing.
- A path given with `~` or through a symbolic link names the same document as its canonical path.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `windows` | project window manager | the shared manager | The windows whose Document panes scripts see. |
| (save debounce) | seconds | 1 | The text document coordinator's autosave delay, which a scripted write follows like typing. |
## Deep Linking
Not applicable: no URL opens a document through this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates it; every build and channel answers.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy

Everything this surface hands a script is a file the user has open on screen,
read and written with the user's own permissions. It reads no file the user has
not opened, except a `make` path the script names, and makes no network
transmission.
## Logging

| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes

- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection, with documents and document windows as `NSObject` wrappers
  whose `objectSpecifier` is a unique-id specifier on the application. `make`
  replies with a pending element the router waits on until an editor shows
  the file; `save` suspends its command until the writes finish.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/Editor/Scripting/DocumentScripting.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/Editor/Scripting/TextDocumentCoordinator.sdef-fragment` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/DocumentWindow/Scripting/ScriptableDocumentWindow.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/DocumentWindow/Scripting/DocumentWindowsFeature.sdef-fragment` | unverified |

## Design Decisions

- **A scripted write is typing, not a save.** It goes through the editor so it
  can be undone and is autosaved like any edit. Cancelling the autosave so only
  `save` writes was rejected: the app has no unsaved-changes prompt, so a close
  or quit would lose the script's edits.
- **The text document coordinator owns `document`**, not the Document windows
  feature, because a document is as much a project window's tab as a Document
  window's; the windows feature owns only `document window`.
- **One element per file**, since every editor of a file shares one text
  document; a per-tab element would let two elements disagree about one file.
## Compliance

Separation of concerns passes: the coordinator owns documents, the windows
feature owns document windows, and edits go through the editor that owns the
text. Error handling passes: every refusal is a script error with a number and
a sentence. Unit-test coverage is pending the Test phase.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-08 | Mike Fullerton | First version (applescript-read-write phase 5): documents and document windows read and write. |
