---
id: 888d6d8f-0101-4e94-ba52-c8a4ea6f1d51
title: "Browser Downloads Popover"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-31
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The popover a browser pane's Downloads button opens: a row for each running download with its progress and a cancel button, a row for each download finished in the last 24 hours, and Show All Downloads."
platforms:
  - swift
  - macos
tags:
  - browser
  - downloads
  - popover
  - progress
depends-on: []
related: []
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Downloads/BrowserDownloadsPopover.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/BrowserPopoverAnchorToggle.swift (adhsdk)
approved-by: ""
approved-date: ""
---

# Browser Downloads Popover

## Overview

The Downloads button in a browser pane's bar opens this popover. It lists what
is downloading now, with progress and a way to cancel each one, then what
finished in the last 24 hours, with a way to open each file. Its footer opens
the app's Downloads window. Use it for a glance at recent downloads; the full
history belongs to that window.

## Behavioral Requirements

- **running-rows**: The popover MUST show one row for each running download.
- **running-order**: Running rows MUST come first, in the order the downloads
  started, oldest at the top.
- **running-row-contents**: A running row MUST show the file type's icon, the
  file name, a progress bar, a detail line and a cancel button.
- **determinate-progress**: The progress bar MUST show the fraction received
  when the download's size is known.
- **indeterminate-progress**: The progress bar MUST be indeterminate when the
  size is not known.
- **row-kept-while-running**: A running download MUST keep the same row as its
  bytes arrive.
- **running-detail**: A running row's detail MUST read "<received> of <size> ·
  from <host>".
- **running-detail-unknown-size**: With no known size the detail MUST read
  "<received> · size unknown · from <host>".
- **cancel-one**: A row's cancel button MUST cancel that download and no other.
- **recent-finished-rows**: The popover MUST show one row for each download that
  finished no more than 24 hours ago and whose file is still at its
  destination.
- **recent-order**: Finished rows MUST come after the running rows, the most
  recently finished first.
- **recent-from-history**: Finished rows MUST come from the pane's download
  history, looking at no more than its 100 most recently started entries.
- **no-history-no-finished-rows**: A popover given no history MUST list running
  downloads only.
- **finished-row-contents**: A finished row MUST show the icon, the name and
  "<size> · from <host>", with an Open button and neither a progress bar nor a
  cancel button.
- **trailing-button-position**: The cancel button, or the Open button of a
  finished row, MUST end at the row's right edge.
- **open-finished**: A finished row's Open button MUST open the file in its app.
- **reveal-finished**: A mouse-down on a finished row outside its Open button
  MUST show the file in the Finder, without waiting for the release.
- **leaving-actions-close**: Opening a file, showing one in the Finder and Show
  All Downloads MUST each close the popover.
- **ended-leaves**: A download that ends in any way MUST lose its running row at
  once.
- **finished-returns**: While the popover shows, a download that finishes and is
  recorded in the popover's history MUST get its finished row when that history
  next reports a change.
- **late-start**: A download that starts while the popover shows MUST get a row.
- **no-rows**: With nothing to list, the row area MUST be hidden and Show All
  Downloads MUST still show.
- **show-all**: Show All Downloads MUST call the host's action each time it is
  pressed.
- **show-all-without-host**: While the host has set no action, Show All
  Downloads MUST be disabled.
- **anchor-toggles**: A click on the Downloads button while the popover shows
  MUST close it and not open it again.
- **outside-click-closes**: A click outside the popover MUST close it.
- **stops-when-closed**: Once closed, the popover MUST stop following downloads
  and the history.
## Appearance

- **Width**: 380 points; the height follows the rows.
- **Padding**: 10 points above and below, 14 at each side; 8 between the
  heading, the rows, the separator and the footer.
- **Heading**: "Downloads", the system font at the small size, semibold, in the
  secondary label color.
- **Row**: a 24×24 icon, a 10-point gap, the texts, a 10-point gap, the button.
  7 points above and below the texts, 3 between them.
- **Name**: the system font at 12.5 points, one line, truncated at the tail.
- **Detail**: the system font at the small size, in the secondary label color,
  truncated at the tail.
- **Cancel button**: the `xmark.circle.fill` symbol at 13 points, borderless, in
  the secondary label color.
- **Open and Show All Downloads**: small push buttons, each at the right end.
- **Background, corners, shadow**: the system popover's.

## States

| State | Appearance change |
|-------|------------------|
| Nothing to list | Heading, separator and footer only. |
| Running, size known | A progress bar at the fraction received. |
| Running, size unknown | An indeterminate progress bar. |
| Finished | No progress bar; Open in place of the cancel button. |
| No host action | Show All Downloads is disabled. |
| Pressed, focused | The system controls' own; a finished row itself has neither. |
| Loading | No placeholder: finished rows appear when the history has been read, and a reopened popover shows the last-read ones until then. |

## Accessibility

- **popover-identity**: The popover's content MUST be a group labelled
  "Downloads", identified `browser-downloads.popover`.
- **row-identity**: Each row MUST be a group labelled with the file name,
  identified `browser-downloads.row`.
- **cancel-label**: The cancel button MUST be labelled "Cancel download of
  <file name>", identified `browser-downloads.cancel`.
- **open-label**: The Open button MUST be labelled "Open <file name>",
  identified `browser-downloads.open`.
- **reveal-press**: An accessibility press on a finished row MUST show the file
  in the Finder, and the row's help MUST say so.
- **reveal-by-keyboard**: NEEDS REVIEW: Not implemented in source. Behavior undefined. A finished row takes no keyboard focus, so showing its file in the Finder has no key; the owner's decision on whether the row or a menu gives one would settle it.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| downloads-popover-001 | running-rows, running-order, running-row-contents, cancel-label, trailing-button-position | Two downloads start, then the popover opens (`testOneRowPerRunningDownload`) | Rows one.zip, two.dmg; the first's button is labelled "Cancel download of one.zip" and ends at the row's right edge |
| downloads-popover-002 | determinate-progress, row-kept-while-running, running-detail | 40 of 100 bytes arrive, then 30 more (`testTheProgressBarAdvances`) | The bar goes 0, 0.4, 0.7 on the same row; the detail ends "from example.com" |
| downloads-popover-003 | indeterminate-progress, running-detail-unknown-size | A download with no announced size (`testAnUnknownSizeIsIndeterminate`) | An indeterminate bar; the detail holds "size unknown" |
| downloads-popover-004 | cancel-one, ended-leaves | Cancel the first of two (`testCancelLeavesThePopoverAndIsRecordedCanceled`) | Only the second row is left, still running; the first is recorded canceled |
| downloads-popover-005 | ended-leaves, no-history-no-finished-rows | With no history given, one download finishes and one fails (`testFinishedAndFailedDownloadsLeave`) | Each row leaves as it ends |
| downloads-popover-006 | recent-finished-rows, recent-order | Entries finished 1, 2, 24 and 25 hours ago, one finished with its file gone, one canceled (`testRecentFinishedKeepsADaysFilesNewestFirst`) | The 1-hour entry, the 2-hour one, then the 24-hour one |
| downloads-popover-007 | recent-from-history, finished-returns | With a history and the popover showing, a download finishes and the history records it | Its running row leaves, then a finished row shows |
| downloads-popover-008 | finished-row-contents, trailing-button-position, open-label | A row shows a finished entry (`testAFinishedRowsOpenButtonIsAtTheRightEnd`) | Open shows and ends at the row's right edge; the cancel button is hidden (the hidden bar and Open's label are from the source; the test asserts neither) |
| downloads-popover-009 | open-finished, leaving-actions-close | Press a finished row's Open button | The file opens in its app; the popover closes |
| downloads-popover-010 | reveal-finished, reveal-press, leaving-actions-close | Click a finished row's name, and in a second run press the row through accessibility | The file is selected in the Finder; the popover closes |
| downloads-popover-011 | late-start | A download starts while the popover shows (`testADownloadThatStartsWhileOpenGetsARow`) | A row late.zip appears |
| downloads-popover-012 | no-rows | Open with nothing running and no history (`testThePopoverWithNothingRunning`) | No rows, the row area hidden, Show All Downloads showing |
| downloads-popover-013 | show-all, show-all-without-host | Press Show All Downloads with no host action, then twice with one (`testShowAllDownloadsCallsTheHostsHook`) | Disabled and nothing happens; then enabled and called twice |
| downloads-popover-014 | anchor-toggles | Press the Downloads button three times (`testTheButtonTogglesThePopover`) | Open, closed, open with the current rows |
| downloads-popover-015 | outside-click-closes, stops-when-closed | Click the page while the popover shows, then start a download | The popover closes and its rows do not change |
| downloads-popover-016 | popover-identity, row-identity | Read the content's and a row's accessibility (`testThePopoversIdentifier` covers the content's identifier and that it is an element) | A group identified `browser-downloads.popover`; a row labelled with its file name (no test reads the role or the row) |

## Edge Cases

- **Null and empty input**: A download with no source host MUST leave "from
  <host>" out of its detail. One with no file extension, or one the system does
  not know, MUST show the generic document icon.
- **Announced size of zero**: The detail MUST read as an unknown size.
- **Boundary value**: A download that finished exactly 24 hours ago is still
  listed.
- **A finished file deleted while the popover shows**: Its row stays until the
  history is next read; opening it hands the system a missing file.
- **History cannot be read**: The error MUST be logged, and the finished rows
  stay as last read. The popover shows no message.
- **Finished rows age out**: The 24 hours are checked when the history is read,
  not on a timer, so a row can outstay them while the popover stays open.
- **A download both running and in the recent list**: It MUST have one row, the
  running one.
- **Many rows**: The rows do not scroll; the popover grows with them.
- **A press on the button released elsewhere**: The press closes the popover,
  and the next click on the button MUST open it.
- **A history change during the first read**: The popover starts listening for
  changes once its first read has returned, so a change in between shows only at
  the next change or the next opening.
- **Closed during a history read**: That read still finishes and updates the
  closed popover's rows once; nothing after it does.
- **A different history given to the pane**: The pane keeps one popover while
  its Downloads button shows, and that popover reads the history it was made
  with.
- **Concurrent access**: The popover, the manager and the rows are used on the
  main actor alone; only the history reads are asynchronous, as above.
- **Offline**: The popover uses no network. A download that loses its connection
  ends through the download manager and leaves.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `manager` | `BrowserDownloadManager` | none (required) | The running downloads and the cancel action. |
| `history` | `BrowserDownloadsStoring?` | `nil` | Where finished downloads are read from. |
| `now` | `() -> Date` | the current time | What the 24 hours are counted back from. |
| `fileExists` | `(String) -> Bool` | the file system | Whether a finished file is still there. |
| `showAllDownloads` | static `(() -> Void)?` | `nil` | What Show All Downloads does; the host sets it once. |

## Deep Linking

Not applicable: the popover has no address.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| — | Downloads | The heading and the popover's label |
| — | Show All Downloads | The footer button |
| — | Open | A finished row's button |
| — | Cancel Download | The cancel button's tooltip |
| — | Cancel | The cancel symbol's accessibility description |
| — | Cancel download of <file name>, Open <file name> | Button labels; the second is also Open's tooltip |
| — | Show in Finder | A finished row's tooltip |
| — | Shows the file in the Finder | A finished row's accessibility help |
| — | of, size unknown, from | Words in the detail line |

The strings are English literals in source with no keys. Sizes are formatted by
the system for the person's locale.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | The popover reads no such setting; the progress bar is the system's. |
| Increase Contrast | System colors, which follow it. |
| Differentiate Without Color | No state is told by color alone: a finished row has a button and no bar. |

## Feature Flags

Not applicable: no flag guards it. The pane shows the Downloads button only when
its host gives it a download history and its engine provides no toolbar of its
own.
## Analytics

Not applicable: it sends no analytics event.

## Privacy

- **Data collected**: None. It reads the running downloads and the download
  history.
- **Storage**: None of its own.
- **Transmission**: None.
- **Retention**: The history's; the popover shows its last 24 hours.

## Logging

Subsystem: `AgenticDeveloperHubSDK` | Category: `BrowserDownloads`

| Event | Level | Message |
|-------|-------|---------|
| Opened | info | `downloads popover opened: <n> running` (the count of all rows) |
| Closed | info | `downloads popover closed` |
| The number of rows changed | info | `downloads popover rows: <n>` |
| Cancel pressed | info | `downloads popover canceled a download` |
| Open pressed | info | `downloads popover opened a finished download` |
| Finished row clicked | info | `downloads popover showed a finished download in the Finder` |
| History read failed | error | `downloads popover could not read the history: <reason>` |

## Platform Notes

- **SwiftUI**: Start from `.popover` on the button, with a `VStack` of rows and
  `ProgressView(value:)`. Setting `isPresented` from the button toggles without
  the press matching AppKit needs.
- **AppKit / UIKit**: `BrowserDownloadsPopover` and
  `BrowserDownloadsPopoverRow` in `Downloads/BrowserDownloadsPopover.swift`,
  over a transient `NSPopover`. A transient popover closes on the mouse-down,
  before the button's action, so `BrowserPopoverAnchorToggle` matches the
  closing press by event number. A row's buttons sit in a stack view, whose own
  hugging priority (`setHuggingPriority`, not the content hugging priority)
  keeps the button at the row's right edge.
- **Compose**: A `DropdownMenu` or `Popup` anchored to an `IconButton`, with
  `LinearProgressIndicator`; open files with an `ACTION_VIEW` intent. There is
  no Finder to show a file in, so open the system's downloads list instead.
- **React/Web**: A popover element anchored to a button, with `<progress>`,
  whose missing `value` makes it indeterminate. A page cannot show a file in
  the file manager.
- **WinUI 3**: A `Flyout` on the bar's `Button` (`Placement="Bottom"`), which
  closes on an outside click. Fill it with an `ItemsRepeater` in a
  `StackPanel` of `Width="380"`. Each row is a `Grid` with columns `24,*,Auto`:
  an `Image`, a stack of `TextBlock` (`TextTrimming="CharacterEllipsis"`) and
  `ProgressBar` (`IsIndeterminate` for an unknown size), then a `Button`
  holding a `FontIcon` or "Open". Set `AutomationProperties.Name` on each
  button. Open a file with `Launcher.LaunchFileAsync` and show one with
  `Launcher.LaunchFolderPathAsync` and `ItemsToSelect`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Downloads/BrowserDownloadsPopover.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/BrowserPopoverAnchorToggle.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: A finished download stays listed for 24 hours, with Open where its
cancel button was.
**Rationale**: The file is what the person wanted, and the popover is where they
last saw it. After a day the Downloads window is the place to look.
**Approved**: pending

**Decision**: A finished download whose file is gone is not listed.
**Rationale**: Both things its row offers need the file.
**Approved**: pending

**Decision**: The Downloads window is the host's, reached through one action.
**Rationale**: The popover works in any app with a browser pane, and an app with
no such window gets a disabled button (`separation-of-concerns`).
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |

The popover draws what the manager and the history hold and owns no download.
Tests cover the running rows, the choice of recent downloads, a finished row's
layout and the toggle; reading finished downloads from a live history, opening
and revealing a file (007, 009, 010) and closing by an outside click (015) have
none. Rows and buttons carry labels. Showing a finished file in the Finder has
no keyboard path. The log lines name no file or address.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.0 | 2026-12-31 | Mike Fullerton | First version, written from the code: running and recent finished rows, cancel, Open, show in the Finder and Show All Downloads |
