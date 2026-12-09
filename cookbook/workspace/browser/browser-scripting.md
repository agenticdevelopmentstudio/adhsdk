---
id: dc538674-9ebb-444f-a29c-17296857ac8f
title: "Web Browser Scripting"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-09
modified: 2026-12-09
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The web browser's scripting surface, read and write: browser windows (private or not) and their tabs, with URL, selection, back, forward, reload and stop; the page commands navigate, click element, type text and evaluate JavaScript through the browser tools; the history, the hidden items and the extensions."
platforms:
  - swift
  - macos
tags:
  - browser
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - ccb08e0d-f505-4195-adf8-d8ac9208b24c
  - 497f5d5f-e95b-473e-8798-cbe62ebcc425
  - 31c4c156-8f47-4ad1-9b40-e4ab2d7f4fb7
  - 213f008f-6e11-4d6d-ba91-dbcd7e9330cc
related:
  - 9a93ce5c-a9db-43d6-b941-6a58cace9475
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/WebBrowserWindowsFeature.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/BrowserScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/ScriptableBrowserWindow.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/ScriptableBrowserStores.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/BrowserCommands.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/WebBrowserWindowsFeature.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/WebBrowserPaneViewController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/UI/AppShell/Scripting/ScriptBoundedResult.swift (adhsdk)
---

# Web Browser Scripting
## Overview

The web browser's part of the shared scripting dictionary. A script can list,
make and close `browser window`s, private or not; list, make, close and select
their `browser tab`s, read their `title` and `loading` and read and set their
`URL`; go back, go forward, reload and stop a tab; drive its page with
`navigate`, `click element`, `type text` and `evaluate JavaScript`, which are
the agent's browser tools under the same switches; read and delete `history
item`s and `clear history`; make, delete and turn on and off `hidden item`s;
and read, delete and turn on and off the shared profile's `extension`s. None of
it brings the app forward. A private window's tabs are scriptable, but its
pages are never history and it answers none.
## Behavioral Requirements

The names below (`browser window`, `browser tab`, `history item`, `hidden
item`, `extension`, `browserWindows`, `browserTabs`, `historyItems`,
`hiddenItems`, `browserExtensions`, `private`, `URL`, `loading`, `selected`,
`go back`, `go forward`, `reload`, `stop loading`, `navigate`, `click
element`, `type text`, `evaluate JavaScript`, `clear history`) are the
AppleScript dictionary vocabulary this surface implements, its external
interface.

- **one-feature**: every element and command MUST come from the web browser windows feature and its one sdef fragment, so an app composes all of it or none of it.
- **window-enumeration**: the application's browser windows MUST be its open web browser windows, not the extensions windows, recomputed on every read; each MUST be found by its id case-insensitively, with the specifier `browser window id "<id>"`.
- **window-make**: `make new browser window` MUST open a web browser window quietly; `with properties {private:true}` MUST open a private one; `private` MUST be refused with `errAEEventFailed` once the window exists.
- **window-delete**: `delete` MUST close the window.
- **tab-enumeration**: a window's tabs MUST be its tab strip's tabs in order, and the application's tabs every window's; each MUST be found by its id, with the specifier `browser tab id "<id>"`.
- **tab-make**: `make new browser tab at end of browser tabs of W with properties {URL:U}` MUST open U in a new tab of W, the front browser window when no container is given, in the background unless `selected` is true; a URL that is not a web address MUST fail with `errAEEventFailed`.
- **tab-url**: `URL` MUST answer the tab's page address, empty for a blank tab; setting it MUST load the new address in that tab.
- **tab-selected**: setting `selected` to true MUST bring the tab to the front of its window and nothing else; false MUST be refused.
- **tab-delete**: `delete` MUST close the tab.
- **navigation**: `go back`, `go forward`, `reload` and `stop loading` MUST act on the given tab, or its id, or the front browser window's front tab; going back with no previous page MUST do nothing.
- **sent-to-a-tab**: those four and `navigate` MUST also work when sent to a `browser tab` or a `browser window` (its front tab), each class listing them with `responds-to`, so `reload every browser tab` reloads each tab.
- **page-commands**: `navigate`, `click element`, `type text` and `evaluate JavaScript` MUST call the browser tools on the tab's window (`browser_navigate`, `browser_snapshot` + `browser_find` + `browser_click` / `browser_type`, `browser_evaluate`) and answer the tool's report; a tool refusal (automation off, evaluation not allowed, no matching element) MUST be a script error carrying the tool's message.
- **history**: `history item`s MUST be the newest 1000 visits, newest first; `delete` MUST remove the visit and `clear history` every visit.
- **private-no-history**: a private window MUST record no visit, and its `history item`s MUST be empty.
- **hidden-make**: `make new hidden item with properties {selector:S}` MUST add an item hiding S, `site` defaulting to every page, `label` to S and `for agent` to false; a missing selector MUST fail; `site`, `selector`, `label` and `for agent` are given only at make.
- **hidden-enabled**: `enabled` MUST answer and set whether the item hides its element; `delete` MUST remove it.
- **extensions**: `extension`s MUST be the shared profile's installed extensions (none before macOS 15.4); `enabled` MUST answer and set whether one is on, and `delete` MUST remove it and its data.
- **bounded-waits**: a read that waits on a store MUST give up after ten seconds with a script error rather than hang the main thread.
- **no-main-queue-observers**: nothing a store write posts MAY be observed on the main queue, since the bounded wait holds the main thread and the poster would wait on it; observers take the notification where it is posted and hop to the main actor.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface; the states it reports are the browser's own (its windows, tabs, pages, history, hidden items and extensions).
## Accessibility
Not applicable: this surface renders nothing. The browser windows it drives keep their own accessibility elements.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| browser-scripting-001 | window-make | `make new browser window` | A web browser window opens behind the front app; the reply is its specifier. |
| browser-scripting-002 | tab-make, tab-url | `make new browser tab at end of browser tabs of browser window 1 with properties {URL:"https://example.com"}`, then read its URL | A second tab loads example.com; `URL` is its address. |
| browser-scripting-003 | tab-selected | Set `selected of browser tab 2 of browser window 1` to true | The second tab is the window's front tab. |
| browser-scripting-004 | navigation | `go back browser tab 1` after a second page | The tab shows the first page. |
| browser-scripting-005 | page-commands | `evaluate JavaScript "1+1" in browser tab 1` with evaluation off | A script error naming the Settings switch. |
| browser-scripting-006 | private-no-history | Make a private window, load a page in it, read `history items of browser window 1` and `URL of history items` | Empty, and the page is not among the application's history items. |
| browser-scripting-007 | hidden-make, hidden-enabled | Make a hidden item with selector ".ad", set `enabled` false, then delete it | The item appears, turns off, then is gone. |
| browser-scripting-008 | history | `delete history item 1`, then `clear history` | The newest visit goes, then every visit. |
| browser-scripting-009 | window-make | Set `private of browser window 1` | `errAEEventFailed`; the window is unchanged. |
## Edge Cases

- A tab closed between a script reading it and acting on it answers `-1728` (no such object).
- `URL` given without a scheme (`example.com`) is loaded as `https://example.com`; text with a space is refused.
- `click element` and `type text` bring their tab to the front of its window first, because the tools act on the window's front tab.
- A hidden item made with `for agent:true` is in the agent's list; deleting it removes it from that list.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `sources` | `BrowserScripting.Sources` | the app's windows, history and hidden-item stores, and the global extension host | Where the collections read and write, swappable in tests. |
## Deep Linking
Not applicable: no URL opens a browser window through this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates the surface itself; the page commands keep the browser automation and JavaScript evaluation switches of Settings.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy

The history a script reads is the history the History window shows, and a
private window's pages are never in it. The page commands reach the page only
as the agent's browser tools do, under the same Settings switches. This
surface makes no network transmission of its own.
## Logging

| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes

- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collections; windows, tabs, visits, hidden items and extensions are
  `NSObject` wrappers whose `objectSpecifier` is a unique-id specifier on the
  application. The page commands suspend their Apple Event while the tool
  runs. A hidden item made by a script is pending until its store answers, and
  the make waits for it.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/BrowserScripting.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/BrowserCommands.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/ScriptableBrowserWindow.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/ScriptableBrowserStores.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Scripting/WebBrowserWindowsFeature.sdef-fragment` | unverified |

## Design Decisions

- **The page commands are the agent's tools.** `navigate`, `click element`,
  `type text` and `evaluate JavaScript` call the same `BrowserToolSet` an
  agent does, so a script gets the same element matching, the same reports and
  the same Settings switches, and nothing new reaches into a page.
- **Private is given at make.** A window's private browsing is its data
  store, fixed when it opens, so `private` is a make-only property.
- **Extensions are the global profile's.** A project window's extensions are
  its own library, but the scripting surface answers the shared one, which
  ADBrowser and every non-project browser window use.
## Compliance

Separation of concerns passes: the feature owns the elements and commands,
and the browser pane, its stores and its tools own the behaviour. Error
handling passes: every refusal is a script error with a number and a sentence.
Unit-test coverage is pending the Test phase.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-09 | Mike Fullerton | First version (applescript-read-write phase 6): browser windows and tabs, navigation and page commands, history, hidden items and extensions. |
