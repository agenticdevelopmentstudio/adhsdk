---
id: bd1000f3-ade6-4da9-a197-542d293d1b13
title: "Browser Extension Tabs"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-31
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "What a web extension sees and can do in a Safari pane: the pane as one browser window, its tabs as that window's tabs, and the events WebKit is told as they open, close, move forward and navigate."
platforms:
  - swift
  - macos
tags:
  - browser
  - web-extensions
  - tabs
  - windows
depends-on: []
related: []
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/SafariExtensions/SafariExtensionAdapters.swift (adhsdk)
approved-by: ""
approved-date: ""
---

# Browser Extension Tabs

## Overview

A web extension asks for windows and tabs (`chrome.windows`, `chrome.tabs`).
This is the pair of adapters that answers for a Safari pane: one window for the
pane, and one tab for each of its tabs. It also tells the extension controller
what happens to them. Opening tabs and windows, and choosing which windows are
offered, belong to the extension host.

## Behavioral Requirements

- **pane-is-a-window**: Each Safari pane on a profile that runs extensions MUST
  appear to them as one window of the normal type.
- **tabs-in-bar-order**: The window's tabs MUST be the pane's tabs, in bar order.
- **one-adapter-per-engine**: A tab MUST keep the same adapter for as long as it
  keeps its engine.
- **webkit-tabs-only**: A tab whose engine is not WebKit's MUST NOT be listed.
- **closing-tab-unnamed**: A tab that is closing MUST NOT be named in any answer
  once WebKit has been told it closed.
- **active-tab-listed**: The active tab MUST be the pane's tab in front when that
  tab is listed, and none otherwise.
- **private-window-hidden**: A private pane's window MUST count as visible only
  to an extension allowed in private browsing.
- **opened-reported**: Adding a tab to the pane MUST be reported as a tab opened.
- **closed-reported**: Closing a tab MUST be reported as a tab closed, with its
  window staying open.
- **activated-reported**: Bringing a tab forward MUST be reported as activated
  and selected, and the tab it replaced, while still listed, as deselected.
- **replaced-reported**: A tab that gets a new engine MUST be reported as the old
  tab replaced by the new one.
- **changes-reported**: A change of a tab's page MUST be reported as a change of
  its title, address and loading state.
- **host-change-rebuilds**: A new engine on another profile, or across private
  browsing, MUST ask for the window to be made again and report nothing else.
- **pending-address**: A tab waiting to load its page, or told to load one while
  its engine has no page yet, MUST report that page as its pending address.
- **load-through-the-pane**: Sending a tab to an address MUST load it through the
  pane, as a load the tab was told to make.
- **load-replaces-pending**: A load into a waiting tab MUST start at once and
  replace the page the tab waited for.
- **navigation**: An extension MUST be able to reload a tab, with or without the
  cache, and to go back and forward in it.
- **activate-tab**: Activating or selecting a tab MUST bring it forward.
- **deselect-ignored**: Deselecting a tab MUST change nothing and report success.
- **duplicate-tab**: Duplicating a tab MUST open the address its engine shows, a
  blank page when it shows none, in a new tab after the front one, and behind it
  unless the extension asks for it active.
- **close-tab**: An extension MUST be able to close a tab, as its close button
  does.
- **window-not-closable**: An extension's request to close the window MUST be
  refused with "This window cannot be closed by an extension."
- **window-state**: An extension MUST be able to minimize, zoom and enter full
  screen with the pane's window, to restore it from minimized or full screen (a
  zoomed window stays zoomed), and to set its frame.
- **focus-window**: Focusing the window MUST bring it to the front as the key
  window.
- **zoom**: An extension MUST be able to read and set a tab's page zoom.
- **language**: A tab's language MUST be the one its page declares, else the one
  detected from the first 4,000 characters of its text.
- **gesture-grants-page**: A click on an extension's button MUST grant it the
  page in front.
- **commands-reach-host**: A tab's page MUST offer its key events to the
  extensions' shortcuts, and its context menu MUST hold the extensions' items.

## Appearance

Not applicable: the adapters draw nothing.

## States

| State | Meaning |
|-------|---------|
| Listed | The pane has the tab and it is not closing. |
| Closing | WebKit has been told; no answer names the tab. |
| Gone | The engine or pane has been released; a request that needs it is refused. |
| Window minimized, full screen, maximized, normal | Read from the pane's window, in that order; normal with no window. |

## Accessibility

Not applicable: the adapters add no control.

## Conformance Test Vectors

No test covers the adapters by name, except where one is given.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| extension-tabs-001 | pane-is-a-window, tabs-in-bar-order, one-adapter-per-engine | Ask a pane with three tabs for its tabs twice | The same three adapters in bar order, in a normal window |
| extension-tabs-002 | webkit-tabs-only | Ask for the adapter of an engine that is not WebKit's | None |
| extension-tabs-003 | closed-reported, closing-tab-unnamed, active-tab-listed | Close the front tab of two and ask for the tabs and the active tab as WebKit is told | The closing tab is in neither answer |
| extension-tabs-004 | private-window-hidden | A private pane, with an extension not allowed in private browsing | Not visible to it |
| extension-tabs-005 | opened-reported, activated-reported | Open a tab in front | Opened, then activated and selected; the earlier tab deselected |
| extension-tabs-006 | replaced-reported, host-change-rebuilds | Give a tab a new engine on the same profile, then one on another | Replaced; then only a request to make the window again |
| extension-tabs-007 | load-through-the-pane, load-replaces-pending, pending-address | Load a page into a restored tab still waiting for another (`testAnExtensionLoadingAnotherPageIntoAWaitingTabIsRefused` covers the pane's side) | The new page loads at once; the first never does |
| extension-tabs-008 | duplicate-tab | Duplicate a tab showing a page, without asking for it active | A tab on the same address, behind the front one |
| extension-tabs-009 | activate-tab, deselect-ignored | Select a tab behind, then deselect it | It comes forward and stays |
| extension-tabs-010 | window-not-closable | Ask to close the window | The error; the pane stays |
| extension-tabs-011 | window-state, focus-window | Minimize, then ask for normal, then focus | The window goes to the Dock, comes back, and is key |
| extension-tabs-012 | language | A page with `lang="fr"`, then one with French text and no `lang` | French both times |
| extension-tabs-013 | changes-reported, navigation, zoom, close-tab | Reload, go back, zoom to 1.5 and close a tab | Each acts on that tab; the page change is reported |
| extension-tabs-014 | gesture-grants-page, commands-reach-host | Press an extension's shortcut and click its button | The command runs; the extension may read the page in front |

## Edge Cases

- **Null and empty input**: A tab answers its web view's title and address:
  one that has loaded nothing has no address, and a blank one has the blank
  page's. A page that declares no language and has no text answers no language.
- **The tab is gone**: Once its engine is released, each request MUST fail
  with "The tab is gone.", and its title and address answer nothing. A closed
  tab whose engine is still held is not detected: a load, an activation or a
  close does nothing and reports success.
- **The pane has no window**: Changing its state, frame or focus MUST fail with
  "The pane has no window."
- **Boundary value**: The closing mark is dropped on the main queue's next turn,
  after the pane has let the tab go.
- **Closing the pane's only tab**: The pane keeps it as a blank tab, so nothing is
  reported closed.
- **Pane discarded**: The window MUST leave the host and forget its tabs.
- **Duplicate and `window.close()`**: A duplicated tab is not marked as opened by
  a script, so its page closes it only by the one-page rule
  (`workspace/browser/page-close`).
- **Concurrent access**: Not applicable: everything runs on the main actor.
- **Offline**: Not applicable: the adapters use no network; a load that fails is
  the engine's to report.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `pane` | `WebBrowserPaneViewController` | none (required) | The pane the window stands for; held weakly. |
| `host` | `SafariExtensionHost` | none (required) | The profile's extensions; held weakly. |
| `toolbar` | `SafariExtensionToolbar?` | `nil` | The extension buttons, refreshed as the front tab changes. |
| `onHostChange` | `(() -> Void)?` | `nil` | Called when the window must be made again. |

## Deep Linking

Not applicable: it defines no address.

## Localization

Three error messages reach the extension, as English literals with no keys: "The
tab is gone.", "The pane has no window." and "This window cannot be closed by an
extension."

## Accessibility Options

Not applicable: the adapters draw nothing.

## Feature Flags

Not applicable: no flag guards it. It needs macOS 15.4, the first with WebKit's
web extension support.

## Analytics

Not applicable: it sends no analytics event.

## Privacy

- **Data collected**: None. It passes a tab's title, address and declared or
  detected language to the extension controller, which applies the extension's
  permissions.
- **Storage**: None.
- **Transmission**: None of its own.
- **Retention**: None.

## Logging

Not applicable: the adapters log nothing; the extension host logs extension
errors.

## Platform Notes

- **SwiftUI**: No view is involved; the adapters are the same behind a
  `WebView`.
- **AppKit / UIKit**: `SafariExtensionWindow` (`WKWebExtensionWindow`,
  `BrowserPaneTabObserver`) and `SafariExtensionTab` (`WKWebExtensionTab`) in
  `SafariExtensions/SafariExtensionAdapters.swift`. Never name a tab after
  `didCloseTab`: WebKit logs that it does not contain the active tab. `loadURL`
  goes to `WebBrowserPaneViewController.load(_:inTab:)`, never to the engine.
- **Compose**: Android's `WebView` runs no web extensions. GeckoView does, with
  `WebExtension.TabDelegate` on each `GeckoSession`.
- **React/Web**: Not portable: a web page cannot host extensions.
- **WinUI 3**: `CoreWebView2Profile.AddBrowserExtensionAsync` installs
  extensions, but WebView2 gives the host no tab or window adapter, so there is
  nothing to answer through.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/SafariExtensions/SafariExtensionAdapters.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: A pane is a window, not a tab of the app's window.
**Rationale**: A pane has its own tabs and its own profile, which is what an
extension calls a window. Its real window can hold other panes, so an extension
cannot close it.
**Approved**: pending

**Decision**: An extension's load goes through the pane.
**Rationale**: The pane then knows which page the tab was sent to: the page it was
waiting for does not load over the new one, and the page-close rule sees the
change.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best practices |

The adapters translate between the pane and WebKit and hold no page state. They
have no tests of their own; one test covers the pane's side of an extension's
load.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.0 | 2026-12-31 | Mike Fullerton | First version, written from the code, with an extension's load going through the pane |
