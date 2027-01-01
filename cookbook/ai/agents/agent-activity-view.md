---
id: 8306b958-44f1-45b9-858d-757bd1d4ed32
title: "Agent Activity View"
type: ingredient
version: 1.1.1
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "An AppKit view controller that lists every change made by the agent, external models and the user, filterable and searchable, with Undo, live from the activity feed."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - activity
  - ui-component
  - undo
depends-on:
  - 2d091eee-b20e-458f-b889-ed958406a9cc
  - 32d23acb-d6c7-4fd6-80bd-e826c6c31f19
  - f9f7ae23-0da9-41fb-a065-968a028d059e
related:
  - d711486e-1195-417b-9baf-7315354dae8d
references: []
approved-by: ""
approved-date: ""
---
# Agent Activity View
## Overview
The Agent Activity view is a window's worth of content that lists every change made to a notice or a display rule by the agent, by an external model over MCP, or by the user, and lets the reader undo one. Its toolbar filters by who made the change (All, Agent, External, You) and searches the text. Its table has three columns: Time, By, and Change. The Change cell shows the tool in bold with its summary, and a quieter second line that says whether the change was approved, who asked for it, whether it ran on arrival, and the reason the actor gave. The last cell of a row is an Undo button, "Undone" with a tooltip, or a dash.

It is an `NSViewController`, `AgentActivityViewController`, created with `init(client: AgentClient, labels: AgentActivityLabels)`. It loads the whole log with the client, stays live from the client's activity feed, and runs Undo through the client, so a host supplies no data and no actions. The labels turn a caller name or a trigger kind into display text. The row logic (the filter, the search and the second line) is a pure `AgentActivityRowModel`, so it is tested without a window.

The log it shows is specified by [Activity Log](cookbook:32d23acb-d6c7-4fd6-80bd-e826c6c31f19), the routes by [Agent Handlers](cookbook:f9f7ae23-0da9-41fb-a065-968a028d059e), the client by [Agent Client](cookbook:2d091eee-b20e-458f-b889-ed958406a9cc), and its undo refusal texts are the chat window's own. The source is Swift/AppKit in `AgenticDeveloperHubSDK`, `macOS/Features/AgentActivity/` (`AgentActivityViewController.swift`, `AgentActivityLabels.swift`, `AgentActivityRowModel.swift`). The tests are `Tests/AgenticDeveloperHubSDKMacOSTests/AgentActivity/AgentActivityRowModelTests.swift` (the row model and the held entries) and `AgentActivityViewControllerTests.swift` (the controller over a scripted transport), each named by its vector number.
## Behavioral Requirements
### Construction and loading

- **init-signature**: `AgentActivityViewController` MUST be created with `init(client: AgentClient, labels: AgentActivityLabels)` and MUST own no data and no action beyond those two.
- **window-title**: The controller's `title` MUST be `Agent Activity`.
- **load-all**: When the view appears, the controller MUST load every entry with `client.activity(limit: -1, agent: nil, session: nil)` and show them newest first.
- **reload-on-key**: The controller MUST load again when its window becomes key, replacing the entries it holds, so a change made while it was in the background is shown.
- **host-reload**: The controller MUST offer `reload()`, which loads again as **reload-on-key** does, for a host whose transport reconnected after the feed may have missed items.
- **live-feed**: While the view is loaded, the controller MUST subscribe to `client.activityFeed()`. A `recorded` item MUST insert its entry in time order, or replace the entry with the same id; an `undone` item MUST replace the entry with the same id, so its row turns to Undone.
- **feed-after-load**: Feed items that arrive while a load is running MUST be applied after the load, not lost and not applied first.
- **undo-entries-hidden**: Entries with `undo_of` set MUST NOT be listed. The controller MUST still keep them, so a row's Undone tooltip can name who undid it.
- **unavailable**: When a load throws, the controller MUST show `labels.unavailableText` in place of the table and the toolbar's filter MUST stay as it was; the next key-window load MUST try again.

### Toolbar

- **filter-segments**: The toolbar MUST have a label `Show` and a segmented control with exactly four segments in this order: `All`, `Agent`, `External`, `You`; `All` MUST be selected when the view first appears.
- **filter-actor**: `Agent`, `External` and `You` MUST show only entries whose `actor` is `agent`, `external` and `user`; `All` MUST show every listed entry.
- **search-field**: The toolbar MUST have a search field with the placeholder `Search`.
- **search-match**: A non-empty search MUST keep an entry when the text is found, ignoring case and diacritics, in its tool, its summary, its reason, its caller's raw name (`agent_id`) or that name's label. Leading and trailing whitespace in the search MUST be ignored.
- **search-and-filter**: The segment and the search MUST both apply, so an entry must pass both.
- **filter-keeps-load**: Changing the segment or the search MUST NOT reload; it MUST re-filter the entries held.

### Table

- **columns**: The table MUST have three columns, in order `Time`, `By` and `Change`, plus a trailing unlabeled action column.
- **time-today**: The Time cell MUST show `HH:mm` (24-hour, zero padded) for an entry from today, in the user's calendar and time zone.
- **time-older**: An entry from an earlier day MUST show a short date and a short time instead, in the user's locale; the cell's tooltip MUST show the full date and time for every entry.
- **by-cell**: The By cell MUST show `Agent` for actor `agent`, `External` for `external` and `You` for `user`.
- **change-first-line**: The Change cell's first line MUST show the tool name in bold, a space, then the summary in the normal weight.
- **change-second-line**: The second line MUST be built from the parts below, in this order, those that apply, joined with ` · `, in the secondary text color; when no part applies the line MUST be absent:
  1. the approval: `approved by you`, `approved by <label>`, `denied by you`, `denied by <label>` or `expired`, where the approver `user` reads as `you` and any other approver reads as its label;
  2. the caller's label (`labels.caller`) for entries whose actor is `external` or `user`, taken from `agent_id`;
  3. `labels.trigger` of the entry's trigger, when the trigger is set and the label is not nil (for `notice`, by default `on arrival`);
  4. the reason, in curly quotes, when it is not nil and not empty.
- **change-no-reason-text**: A nil or empty reason MUST add no part; the "(no reason given)" text is not shown here.
- **no-selection**: Rows MUST NOT be selectable; their text MUST be selectable for copying.
- **order**: Rows MUST be ordered newest first by `at`, and MUST NOT be user-sortable.

### The trailing cell

- **undo-button**: An entry that is undoable MUST show an `Undo` button; undoable means it has an inverse, no `undone_at`, and no approval outcome of `denied` or `expired`.
- **undone-label**: An entry with `undone_at` MUST show the text `Undone`, with a tooltip naming who undid it and when: `Undone by <label> at <date and time>`, where the label is that of the undoing entry's caller, or `Undone <date and time>` when the undoing entry (`undone_by`) is not held.
- **dash**: An entry that is denied or expired, or that has no inverse, MUST show `—` (an em dash) and no button.
- **undo-call**: Pressing Undo MUST call `client.undo(entry:caller:)` with `labels.undoCaller` as the caller, disable the button while the call runs, and on success mark the row Undone from the returned `UndoResult`.
- **undo-refusals**: A refusal MUST be shown in the row's trailing cell, in place of the button, for 4 seconds, then the cell MUST return to what the entry's state says: `already_undone` as `Already undone`, `conflict` as `Changed since — not undone`, `not_invertible` as `Can't be undone`, `target_not_found` and `not_found` as `The notice is gone`; any other failure MUST show the error's description.
- **undo-already-undone-refresh**: After `already_undone` or `conflict` the controller MUST reload the entries, because another client changed them.

### Empty state

- **empty-state**: When no entry is listed because the log is empty, the table MUST be replaced by the text `Nothing yet. Changes the agent, an external model or you make to notices show up here, and each can be undone.`
- **empty-vs-filtered**: When entries exist but the segment and the search hide all of them, the controller MUST show a plain `No matching changes.` line and MUST NOT show the empty-state text.

### Labels

- **labels-type**: `AgentActivityLabels` MUST be a `Sendable` struct holding `caller: (String) -> String`, `trigger: (String) -> String?`, `undoCaller: String` and `unavailableText: String`.
- **labels-default**: The default labels MUST return a caller name unchanged, map the trigger `notice` to `on arrival` and every other trigger to nil, use `undoCaller` `Agent Activity` and an `unavailableText` of `The agent isn't available.`.
- **labels-host-override**: A host MUST be able to replace every member; Rooster replaces `caller` (`rooster-cli` as `rooster CLI`, `rooster-app` as `Rooster app`), `undoCaller` (`Rooster app`) and `unavailableText`.

### Row model

- **row-model-pure**: `AgentActivityRowModel` MUST be a pure value type, created from an entry, the undoing entry when held, and the labels, and exposing the By text, the Time text for a given date and calendar, the Change lines, the trailing kind (`undo`, `undone` with its tooltip, `none`), and a function that says whether it matches an actor filter and a search string.
- **row-model-no-ui**: The model MUST NOT import AppKit and MUST NOT call the client.

### Side effects

- **no-writes**: The view MUST make no request other than the load and Undo, and MUST write no file, setting or secret.
## Appearance
- **Layout**: a toolbar row above a table filling the window; the toolbar has `Show`, the segmented control, a flexible space, then the search field.
- **Table**: three data columns and a trailing action column, no header separators beyond the standard; row height fits two lines; alternating row backgrounds are off; no grid lines.
- **Time and By**: the Time column is about 56pt wide and By about 80pt; both in the standard table text size, secondary text color for Time.
- **Change cell**: line one in the table text size, tool name semibold then the summary; line two in the secondary text color, one size smaller.
- **Trailing cell**: the `Undo` button is a small bordered button; `Undone` and the refusal texts are secondary text; the refusal text is the error color while it shows.
- **Empty and unavailable text**: centered in the table area, secondary text color.
- **Motion**: rows appear and update with no animation.
## States
| State | Appearance change |
|-------|------------------|
| Filled | The table lists entries; the toolbar is active |
| Empty | The table is replaced by the `Nothing yet.` text; the toolbar stays |
| Filtered to nothing | `No matching changes.` in place of the table |
| Loading | The previous entries stay visible; nothing blocks the view |
| Unavailable | `labels.unavailableText` in place of the table |
| Row, undoable | `Undo` button in the trailing cell |
| Row, undoing | The button is disabled |
| Row, refused | The refusal text for 4 s, then back to the row's state |
| Row, undone | `Undone`, with its tooltip |
| Row, denied, expired or not invertible | `—` |
| Focused | The segmented control, the search field and each `Undo` button take focus in the key-view loop |
## Accessibility
- **Role and labels**: The table is exposed as a table with the columns named Time, By and Change; the segmented control as a radio group labeled `Show`; the search field labeled `Search`.
- **Undo button**: its accessibility label MUST be `Undo <tool> <summary>`, so a list of buttons is distinguishable.
- **Undone and refusal text**: exposed as the cell's value, so a refusal that shows for 4 s is announced when it appears (a polite announcement).
- **Keyboard path**: Tab reaches the segmented control, the search field, then each Undo button; arrow keys move within the segmented control; Space presses a focused Undo.
- **Color dependence**: the state is carried by text (`Undo`, `Undone`, `—`, the refusal wording), not by color.
- **Identifiers**: `agent-activity.filter`, `agent-activity.search`, `agent-activity.table`, and `agent-activity.undo` on each Undo button.
## Conformance Test Vectors
Vectors are derived from the design (section 5) and mockup 4 and test `AgentActivityRowModel` and the controller over a scripted transport. Dates are in a fixed calendar and time zone. Each is a test named by its number: 002–014, 017, 018 and 020 in `AgentActivityRowModelTests.swift`, 001, 015–019 and 021 in `AgentActivityViewControllerTests.swift`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-activity-view-001 | load-all, order | A log of three entries at 10:41, 10:43 and 10:40 today | The table lists 10:43, 10:41, 10:40 |
| agent-activity-view-002 | undo-entries-hidden | An entry with `undo_of` set | It is not listed; the entry it undid shows `Undone` |
| agent-activity-view-003 | time-today, time-older | An entry at 10:43 today; an entry from three days ago | `10:43`; a short date and time; both tooltips show the full date |
| agent-activity-view-004 | by-cell, filter-actor | Entries with actors agent, external, user; the `External` segment | Only the external entry; its By cell reads `External` |
| agent-activity-view-005 | search-match, search-and-filter | Search `  SLACK `; entries mentioning Slack in a summary, a reason and a caller | All three match; with the `You` segment only the user entry matches |
| agent-activity-view-006 | change-second-line | Agent entry, tool `update_overrides`, approval approved by `user`, reason "you asked for CI failures to be full screen" | Line two: `approved by you · “you asked for CI failures to be full screen”` |
| agent-activity-view-007 | change-second-line | External entry, caller `mcp-client`, reason "user is presenting" | `mcp-client · “user is presenting”` |
| agent-activity-view-008 | change-second-line | User entry, caller `rooster-cli`, no reason, labels mapping it to `rooster CLI` | `rooster CLI` |
| agent-activity-view-009 | change-second-line | Agent entry, trigger `notice`, reason "CI failure on main" | `on arrival · “CI failure on main”` |
| agent-activity-view-010 | change-second-line, change-no-reason-text | Agent entry with no approval, no trigger, nil reason | No second line |
| agent-activity-view-011 | change-second-line | Agent entry, approval denied by `user`, no inverse | `denied by you`; the trailing cell is `—` |
| agent-activity-view-012 | change-second-line | Approval outcome `expired` | `expired` |
| agent-activity-view-013 | undo-button, undone-label, dash | Entries: with inverse; undone by an undo entry whose caller is `rooster-cli`; with no inverse | `Undo`; `Undone` with tooltip `Undone by rooster CLI at <time>`; `—` |
| agent-activity-view-014 | undone-label | Undone entry whose undoing entry is not held | Tooltip `Undone <time>` |
| agent-activity-view-015 | undo-call, live-feed | Press Undo; the client answers an `UndoResult` | Called with caller `Rooster app`; the button is disabled meanwhile; the row then shows `Undone` |
| agent-activity-view-016 | undo-refusals | Undo refused with 409 `already_undone`, 409 `conflict`, 409 `not_invertible`, 404 `target_not_found`, 404 `not_found`, 500 | The cell shows `Already undone`, `Changed since — not undone`, `Can't be undone`, `The notice is gone`, `The notice is gone`, the error description; after 4 s it returns to the row's state; after `already_undone` and `conflict` the log reloads |
| agent-activity-view-017 | live-feed, feed-after-load | A `recorded` item arrives during a load; an `undone` item for a listed entry arrives later | The recorded entry appears after the load in time order; the undone entry's row shows `Undone` |
| agent-activity-view-018 | empty-state, empty-vs-filtered | An empty log; then a log whose entries are all hidden by `You` | The `Nothing yet.` text; then `No matching changes.` |
| agent-activity-view-019 | unavailable, reload-on-key | The first load throws unreachable; the window becomes key and the load succeeds | The unavailable text; then the table |
| agent-activity-view-020 | labels-default | Default labels | A caller unchanged; `notice` reads `on arrival`; any other trigger yields no part |
| agent-activity-view-021 | filter-keeps-load | Change the segment | No load request is made |
| agent-activity-view-022 | host-reload | A load, then the daemon holds one more entry and the host calls `reload()` | The table shows both entries, newest first |
## Edge Cases
- **Entry from an older daemon**, with no `actor`: treated as `agent` when its `agent_id` is an agent and as `external` otherwise cannot be known, so it MUST be shown under `All` only, with By text `—`. Level: MUST.
- **Approval outcome with an inverse** (an approved call): shows the approval part and an Undo button. Level: MUST.
- **A refused ask** has no inverse, so its trailing cell is `—`, and an Undo request for it (from another client) would answer 409 `not_invertible`. Level: MUST.
- **Very long summary or reason**: wraps to at most two lines in the cell and shows in full in the tooltip. Level: SHOULD.
- **Search with regex characters**: the search is a plain text match, never a pattern. Level: MUST.
- **Clock change or midnight**: Time text is computed when the cell is made, so a row from yesterday keeps `HH:mm` until it is reloaded; the next key-window load corrects it. Level: not specified beyond that.
- **Two undo presses**: the button is disabled while the call runs, so there is one call; a concurrent undo from another client answers `already_undone`. Level: MUST.
- **Feed item for an entry already held**: replaces it in place; an `undone` item for an entry not held is ignored until the next load. Level: MUST.
- **Window closed while a call runs**: the call finishes and its result is dropped. Level: MUST.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `client` | `AgentClient` | none, required | Loads the log, runs Undo and supplies the live feed |
| `labels.caller` | `(String) -> String` | identity | Display text for a caller name |
| `labels.trigger` | `(String) -> String?` | `notice` reads `on arrival`, others nil | Display text for a trigger kind |
| `labels.undoCaller` | `String` | `Agent Activity` | The caller name sent with Undo |
| `labels.unavailableText` | `String` | `The agent isn't available.` | Shown when the load fails |
## Deep Linking
Not applicable: the view handles no URL scheme, route or deep link; a host opens the window itself.
## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `agent.activity.title` | `Agent Activity` | Window title |
| `agent.activity.show` | `Show` | Toolbar label |
| `agent.activity.filter.all` | `All` | Segment |
| `agent.activity.filter.agent` | `Agent` | Segment, and the By text |
| `agent.activity.filter.external` | `External` | Segment, and the By text |
| `agent.activity.filter.you` | `You` | Segment, and the By text |
| `agent.activity.search` | `Search` | Search field placeholder |
| `agent.activity.column.time` | `Time` | Column title |
| `agent.activity.column.by` | `By` | Column title |
| `agent.activity.column.change` | `Change` | Column title |
| `agent.activity.approved.you` | `approved by you` | Second line |
| `agent.activity.approved.by` | `approved by %@` | Second line; the argument is the label |
| `agent.activity.denied.you` | `denied by you` | Second line |
| `agent.activity.denied.by` | `denied by %@` | Second line |
| `agent.activity.expired` | `expired` | Second line |
| `agent.activity.trigger.notice` | `on arrival` | Second line, default label |
| `agent.activity.undo` | `Undo` | Button |
| `agent.activity.undone` | `Undone` | Trailing cell |
| `agent.activity.undone.by` | `Undone by %@ at %@` | Tooltip |
| `agent.activity.undone.at` | `Undone %@` | Tooltip with no known undoer |
| `agent.activity.refusal.already` | `Already undone` | Refusal |
| `agent.activity.refusal.conflict` | `Changed since — not undone` | Refusal |
| `agent.activity.refusal.not_invertible` | `Can't be undone` | Refusal |
| `agent.activity.refusal.gone` | `The notice is gone` | Refusal |
| `agent.activity.empty` | `Nothing yet. Changes the agent, an external model or you make to notices show up here, and each can be undone.` | Empty state |
| `agent.activity.no_match` | `No matching changes.` | Filtered to nothing |

Tool names, summaries, reasons and caller names are data and are not translated. The `“ ”` quotes follow the locale's quotation marks.
## Accessibility Options
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: nothing animates. |
| Increase Contrast | The secondary text and the refusal color come from the palette, which handles it. |
| Differentiate Without Color | Supported: every state is a word or a dash. |
| Reduce Transparency | Not applicable: the view is opaque. |
## Feature Flags
Not applicable: the view has no feature-flag checks.
## Analytics
Not applicable: the view records no events.
## Privacy
The view shows the user's own changes, including summaries and reasons that may describe their notices. It reads them from the client, keeps them in memory only, and writes none to disk or to a log. The Undo request carries the entry id and the caller label.
## Logging
Not applicable: the view performs no logging.
## Platform Notes
- **AppKit**: the source. An `NSViewController` with an `NSTableView` (view-based), an `NSSegmentedControl` and an `NSSearchField`; the row logic is in the AppKit-free `AgentActivityRowModel`. The files are in `macOS/Features/AgentActivity/`.
- **SwiftUI**: a `Table` or `List` over the same row models, a `Picker` with `.segmented` style and `.searchable`.
- **UIKit**: a `UITableView` with the same row models; the segmented control and a search controller replace the toolbar.
- **Compose**: a `LazyColumn` of rows built from the same model, `SingleChoiceSegmentedButtonRow` for the filter and a `TextField` for the search.
- **React/Web**: a table component over the row model, a button group and a search input; the feed is an `EventSource`.
- **WinUI 3**: a `ListView` with an item template, a `SelectorBar` for the filter and an `AutoSuggestBox` for the search.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentActivity/AgentActivityViewController.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentActivity/AgentActivityLabels.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentActivity/AgentActivityRowModel.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKMacOSTests/AgentActivity/AgentActivityRowModelTests.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKMacOSTests/AgentActivity/AgentActivityViewControllerTests.swift` | unverified |

## Design Decisions
**Decision**: The filter and the search run on the client over the entries held.
**Rationale**: The log is small and already loaded whole (`limit: -1`), the live feed keeps it current, and filtering locally keeps typing instant and avoids a query per keystroke.
**Approved**: pending

**Decision**: Undo entries are loaded but not listed.
**Rationale**: A change and its undo would otherwise read as two rows; hiding the undo and marking the original `Undone` says the same thing once, and the held undo entry names who undid it in the tooltip.
**Approved**: pending

**Decision**: The second line has a fixed order: approval, caller, trigger, reason.
**Rationale**: It matches the mockup rows: `approved by you · “…”`, `mcp-client · “…”`, `on arrival · “…”`.
**Approved**: pending

**Decision**: A label struct carries the caller, trigger, undo-caller and unavailable text.
**Rationale**: The view is shared with other apps, so it cannot know that `rooster-cli` reads `rooster CLI`; the host maps its own names and wording.
**Approved**: pending

**Decision**: A refusal shows in the trailing cell for 4 seconds instead of an alert.
**Rationale**: An alert for a refused undo interrupts a list that is meant to be browsed; the cell is where the reader's eyes already are, and the reload after `already_undone` or `conflict` fixes the cause.
**Approved**: pending

**Decision**: The window reloads when it becomes key, in addition to the live feed.
**Rationale**: A feed can miss items while the transport reconnects; a reload on focus bounds how stale the table can be without a reconnect hook.
**Approved**: pending
## Compliance
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |

Every vector has a test. Accessibility stays partial: the toolbar, table and Undo buttons carry identifiers and labels, and a refusal is announced, but VoiceOver and the key-view loop have not been checked on screen. Strings stay partial: every string the view draws is in one place (`AgentActivityText`, plus the host's `AgentActivityLabels`) but is not yet passed through `NSLocalizedString`. Dynamic type is partial because the table follows the system text size, not a Dynamic Type scale.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-12-07 | Claude Opus 5.5 | host-reload: reload() for a host whose transport reconnected (Rooster wires it to the XPC/HTTP reconnect) |
| 1.0.1 | 2026-12-06 | Claude Opus 5.5 | Implemented in AgentActivityViewController.swift, AgentActivityLabels.swift and AgentActivityRowModel.swift; every vector has a test; compliance updated |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (section 5.2); code planned, not yet written |
