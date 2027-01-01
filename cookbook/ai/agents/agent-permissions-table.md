---
id: c375f3e3-aa14-49d3-a325-8b00eab62713
title: "Agent Permissions Table"
type: ingredient
version: 1.0.5
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "An AppKit table of tool groups against permission sets, with Allow, Ask, Never and Use default popups, a Mixed cell for groups whose tools differ, and set-all behavior."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - permissions
  - ui-component
  - settings
depends-on:
  - d711486e-1195-417b-9baf-7315354dae8d
  - f9f7ae23-0da9-41fb-a065-968a028d059e
  - 2d091eee-b20e-458f-b889-ed958406a9cc
related:
  - 86788f50-7b85-4659-b7df-8c560e082f76
references: []
approved-by: ""
approved-date: ""
---
# Agent Permissions Table
## Overview
The Agent Permissions table is the part of the agent settings that lets the user decide, tool group by tool group, what an agent and an external model may do: Allow, Ask or Never. Rows are groups of tools, such as "Read notices" or "Change global rules", each with its tool names in a quiet line. The columns are permission sets, such as "Agent" and "External (MCP)", and each cell is a popup. A group whose tools differ in a set reads "Mixed"; choosing a value sets every tool in the group, and "Use default" clears the overrides.

The view is `AgentPermissionsTableView`, an `NSView`, and the group logic is `AgentPermissionGroup`, a pure type that resolves a host's groups against the tools the daemon reports, works out each cell's value and says what to write. The view makes no request: the host passes in the tool list and each set's permissions and gets a callback with the set, the tools and the new value, then writes through [Agent Client](cookbook:2d091eee-b20e-458f-b889-ed958406a9cc) and reloads.

The permission model it edits (`auto`, `ask`, `never`, overrides, defaults, the `external` set) is in [Agent Host](cookbook:d711486e-1195-417b-9baf-7315354dae8d) and the routes are in [Agent Handlers](cookbook:f9f7ae23-0da9-41fb-a065-968a028d059e). The source is Swift/AppKit in `AgenticDeveloperHubSDK`, `macOS/Features/AgentSettings/` (`AgentPermissionsTableView.swift`, `AgentPermissionGroup.swift`). The tests are `Tests/AgenticDeveloperHubSDKMacOSTests/AgentSettings/AgentPermissionGroupTests.swift`, one per vector below.
## Behavioral Requirements
### Inputs and callback

- **sets**: The view MUST be created with an ordered list of permission sets, each an id (an agent id or `external`) and a column title, for example `notifications` as `Agent` and `external` as `External (MCP)`.
- **groups**: The view MUST be created with an ordered list of `AgentPermissionGroup` values, each a title and an ordered list of tool names.
- **update**: The view MUST expose `update(tools:permissions:)`, taking the tool infos the daemon reports and, for each set id, its `[ToolPermissionInfo]`, and MUST redraw from them alone, replacing any state the user changed in a popup that was not confirmed by a later update.
- **callback**: The view MUST report a choice through `onChange: (setId: String, tools: [String], permission: ToolPermission?) -> Void`, with every tool of the group and `nil` for "Use default"; it MUST make no request itself.
- **enabled**: `isEnabled` false MUST disable every popup and MUST dim the rows without hiding them.

### Group resolution

- **resolve-reported-only**: A group MUST list only the tools the daemon reports, in the group's own order, and a group left with none MUST be hidden.
- **resolve-other**: A reported tool that is in no group MUST go into one last group titled `Other`, in the order reported, shown only when it has a tool.
- **resolve-duplicates**: A tool named by more than one group MUST appear in the first group that names it only.
- **resolve-empty**: With no reported tools the view MUST show no group rows.
- **resolve-undo-only**: A tool the daemon does not report (an undo-only tool such as `restore_notices`) MUST NOT appear, even when a group names it.

### Cells

- **cell-uniform**: A cell whose tools all have the same effective permission in the set MUST show that permission as its title: `Allow` for `auto`, `Ask` for `ask`, `Never` for `never`.
- **cell-mixed**: A cell whose tools differ MUST show the title `Mixed`, as an extra first item that is disabled and selected, present only while the cell is mixed.
- **cell-missing-set**: A set with no information for a tool (the set's permissions did not list it) MUST count that tool as its default permission.
- **cell-items**: A cell's popup MUST offer `Allow`, `Ask`, `Never`, a separator, and `Use default (<default>)`.
- **cell-default-label**: `<default>` MUST be the title of the tools' shared default permission; when the group's tools have different defaults the item MUST read `Use each tool's default`.
- **cell-choose**: Choosing `Allow`, `Ask` or `Never` MUST call `onChange` with that value and every tool of the group; choosing the default item MUST call it with `nil` and every tool of the group.
- **cell-no-op**: Choosing the value a uniform cell already shows MUST still call `onChange`, so the host can clear a stale override; choosing it never changes any other cell.
- **cell-overridden-not-marked**: The cell MUST NOT mark whether a value is an override or a default; the default item names the default and `Use default` clears the override.

### Rows

- **row-title**: A group row MUST show its title, then its tool names joined with `, ` in the secondary text color, wrapping rather than truncating.
- **row-wrap-width**: The tool names MUST take their wrapping width from the row's column, never from their own text, and MUST receive it only after a layout pass, never inside one, so the table's layout converges at any width with no recursive pass and no AppKit exception.
- **column-align**: Each set's cells MUST line up in one column under its heading in every row, whatever the length of the row's title or tool names: the first column takes every point the set columns leave.
- **row-order**: Rows MUST follow the group order, then `Other`.
- **column-heading**: The first column heading MUST be `What it may do`, followed by the set titles in order.
- **no-selection**: Rows MUST NOT be selectable.

### Side effects

- **no-io**: The view and the group type MUST perform no network, file, database or secure-storage access.
- **group-pure**: `AgentPermissionGroup` and its resolution MUST be pure value logic with no AppKit import.
## Appearance
- **Layout**: a header row (`What it may do`, then one title per set) above one row per group; the first column fills the width and each set column is about 120pt.
- **Group row**: the title in the table text size, medium weight; below it the tool names in the secondary text color, one size smaller, wrapping.
- **Cell**: a standard pop-up button, borderless style, showing its current title; a mixed cell shows `Mixed` in the secondary text color.
- **Disabled**: popups disabled and rows at reduced alpha.
- **Separators**: a thin separator under the header and between rows; no cell borders.
- **Motion**: none.
## States
| State | Appearance change |
|-------|------------------|
| Uniform cell | Shows `Allow`, `Ask` or `Never` |
| Mixed cell | Shows `Mixed` |
| No tools reported | No rows |
| Group with no reported tool | Row hidden |
| Reported tool in no group | Last row `Other` |
| Disabled | Popups disabled, rows dimmed |
| Popup open | The platform's menu, with the current item checked and `Mixed` disabled |
| Focused | A popup takes keyboard focus in the key-view loop |
## Accessibility
- **Role and labels**: The view is a table; each popup's accessibility label is `<group title>, <set title>`, and its value is its title (`Allow`, `Ask`, `Never`, `Mixed`).
- **Keyboard path**: Tab moves between popups in reading order; Space or the arrow keys open a popup; Return chooses the highlighted item.
- **Mixed**: the value `Mixed` is read as is; no color is used to mark it.
- **Tool names**: the tool-names line is part of the row's accessibility description, so the group is understood without sight.
- **Identifier**: each popup carries `agent-permissions.<set id>.<group title>`.
## Conformance Test Vectors
Vectors are derived from the design (section 3) and mockup 2. Logic vectors test `AgentPermissionGroup` directly; the rest drive the view. Each is a test in `AgentPermissionGroupTests.swift`, named by its number.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-permissions-table-001 | resolve-reported-only | Groups `Read notices` (`list_notices`, `get_notice`, `notice_stats`), `Answer notices for you` (`respond_to_notice`); reported tools `list_notices`, `notice_stats` | One group, `Read notices`, with `list_notices`, `notice_stats`; the other is hidden |
| agent-permissions-table-002 | resolve-other | Reported tool `custom_tool` in no group | A last group `Other` holding `custom_tool` |
| agent-permissions-table-003 | resolve-duplicates | `hide` named by two groups | It appears in the first only |
| agent-permissions-table-004 | resolve-undo-only | Group names `restore_notices`; the daemon does not report it | It is absent |
| agent-permissions-table-005 | cell-uniform | Three tools, all `auto` in set `notifications` | Cell title `Allow` |
| agent-permissions-table-006 | cell-mixed | Tools `auto`, `ask`, `auto` in `external` | Cell title `Mixed`, a disabled selected first item |
| agent-permissions-table-007 | cell-items, cell-default-label | A group whose tools all default to `auto` | Items `Allow`, `Ask`, `Never`, separator, `Use default (Allow)` |
| agent-permissions-table-008 | cell-default-label | Tools defaulting to `auto` and `ask` | `Use each tool's default` |
| agent-permissions-table-009 | cell-choose | Choose `Never` in the `external` cell of `Change global rules` (three tools) | `onChange("external", [three tools], .never)` once; no request made |
| agent-permissions-table-010 | cell-choose | Choose `Use default` | `onChange(set, tools, nil)` |
| agent-permissions-table-011 | cell-missing-set | A set's permissions omit one tool | That tool counts as its default permission |
| agent-permissions-table-012 | update | Choose `Never`, then call `update` with permissions unchanged | The cell shows what the update says, not the user's pending choice |
| agent-permissions-table-013 | enabled | `isEnabled = false` | Every popup is disabled and the rows are dimmed |
| agent-permissions-table-014 | row-title, column-heading | The mockup's groups | Headings `What it may do`, `Agent`, `External (MCP)`; row `Read notices` with its tool names in a second line |
| agent-permissions-table-015 | row-wrap-width | The table in a window, laid out at a narrow and then a wide width | Layout settles at each width without raising; the tool names' wrapping width is within a point of their column width |
| agent-permissions-table-016 | column-align | The mockup's groups in a window | Each set's popups share one leading x in every row; the last column ends at the trailing inset |
## Edge Cases
- **Group listing a tool the daemon does not know**: ignored (`resolve-reported-only`). Level: MUST.
- **Set the daemon does not know**: `update` with no entry for a set treats every tool in it as its default (`cell-missing-set`). Level: MUST.
- **Write fails**: the host reloads and calls `update`, which restores the cell to the stored value. Level: MUST.
- **Group whose tools are all undo-only or unreported**: hidden. Level: MUST.
- **Very many tools in one group**: the tool-names line wraps; the row grows. Level: SHOULD.
- **Same title for two groups**: both are shown; identifiers use the title, so a host SHOULD give unique titles. Level: SHOULD.
- **Set count other than two**: any count works; the layout adds columns. Level: SHOULD.
- **Permission value from a newer daemon** outside `auto`, `ask`, `never`: refused at decode before the view sees it (`permission-values-decoded`, in Agent Host). Level: not applicable here.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `sets` | list of (id, title) | none, required | The columns, in order |
| `groups` | `[AgentPermissionGroup]` | none, required | The rows: a title and tool names each |
| `otherTitle` | `String` | `Other` | Title of the group that holds tools in no group |
| `onChange` | `(String, [String], ToolPermission?) -> Void` | not set | Receives each choice |
| `isEnabled` | `Bool` | true | Disables and dims the table |
## Deep Linking
Not applicable: the view handles no URL scheme, route or deep link.
## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `agent.permissions.heading` | `What it may do` | First column heading |
| `agent.permissions.allow` | `Allow` | Cell and menu item |
| `agent.permissions.ask` | `Ask` | Cell and menu item |
| `agent.permissions.never` | `Never` | Cell and menu item |
| `agent.permissions.mixed` | `Mixed` | Cell whose tools differ |
| `agent.permissions.default` | `Use default (%@)` | Menu item; the argument is the default's title |
| `agent.permissions.default.varies` | `Use each tool's default` | Menu item when defaults differ |
| `agent.permissions.other` | `Other` | Title of the group of ungrouped tools |

Group titles, set titles and tool names come from the host and the daemon and are not translated by the view. A host that translates group titles passes them already translated.
## Accessibility Options
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: nothing animates. |
| Increase Contrast | The secondary text and dimming come from the palette. |
| Differentiate Without Color | Supported: every value is a word. |
## Feature Flags
Not applicable: the view has no feature-flag checks.
## Analytics
Not applicable: the view records no events.
## Privacy
The view shows tool names and the user's permission choices. It keeps them in memory, makes no request and logs nothing; the host writes the choices to the daemon.
## Logging
Not applicable: the view performs no logging.
## Platform Notes
- **AppKit**: the source. An `NSView` holding an `NSStackView` of rows, each with an `NSTextField` pair and one `NSPopUpButton` per set, or an `NSTableView`; `AgentPermissionGroup` is AppKit-free and lives in the same folder (`macOS/Features/AgentSettings/`) so it can be tested alone. The tool names' wrapping widths go through `WrappingLabelWidths` (`CoreMacOS/WrappingLabelWidths.swift`), which applies them on the run-loop turn after each layout pass (**row-wrap-width**).
- **SwiftUI**: a `Grid` with `Menu` or `Picker` cells over the same resolved groups.
- **UIKit**: a `UITableView` with a `UIButton` menu per cell.
- **Compose**: a `LazyColumn` with a `DropdownMenu` per cell.
- **React/Web**: a table with `<select>` cells; "Mixed" is a disabled option.
- **WinUI 3**: a `ListView` with a `ComboBox` per cell; the disabled first item uses `IsEnabled=false`.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentSettings/AgentPermissionsTableView.swift` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentSettings/AgentPermissionGroup.swift` | unverified |

## Design Decisions
**Decision**: Rows are groups of tools, not single tools, and a cell sets every tool in its group.
**Rationale**: Decision 12: a notices agent has about twenty tools, and a person decides by what a tool does ("change global rules"), not by its name. Groups keep the table to five or six rows.
**Approved**: pending

**Decision**: A group lists only the tools the daemon reports, and a reported tool in no group goes to `Other`.
**Rationale**: It lets one group table serve daemons with different tool sets (the open questions about `respond_to_notice` and the denylist tool's name) and means a new tool is never silently ungoverned.
**Approved**: pending

**Decision**: The view reports a choice and makes no request.
**Rationale**: The host owns the client and the reload after a write, and the view stays a pure function of what it was last given; a failed write is repaired by the next update.
**Approved**: pending

**Decision**: `Mixed` is a disabled first item that exists only while the cell is mixed.
**Rationale**: A popup must show a title for its current state, and a title that is not a choice must not look like one; a disabled, selected item gives the title without offering it.
**Approved**: pending

**Decision**: The cell does not mark overrides; `Use default (<default>)` names the default instead.
**Rationale**: The mockup shows plain values; showing the default in the clearing item tells the reader what clearing will do, which is the only decision the mark would inform.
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
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |

Every vector has a test. Every string the view draws comes from `AgentPermissionStrings` (`NSLocalizedString` with the keys in Localization). Accessibility stays partial: the popups' labels and identifiers are set and tested, but VoiceOver and the key-view loop have not been checked on screen.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.5 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.4 | 2026-12-07 | Claude Opus 5.5 | column-align: rows fill their width, so each set's popups line up under its heading (seen live in Rooster's Agent panel, where each row's popups started where its own text ended) |
| 1.0.3 | 2026-12-06 | Claude Opus 5.5 | row-wrap-width: the tool names' widths go through WrappingLabelWidths (CoreMacOS), applied after the layout pass; the in-pass update still crashed live |
| 1.0.2 | 2026-12-06 | Claude Opus 5.5 | row-wrap-width: the tool names fill their column; a label sized by its own text looped layout until AppKit raised (seen live in Rooster's Agent panel) |
| 1.0.1 | 2026-12-06 | Claude Opus 5.5 | Implemented in AgentPermissionsTableView.swift and AgentPermissionGroup.swift; every vector has a test; compliance updated |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (section 3); code planned, not yet written |
