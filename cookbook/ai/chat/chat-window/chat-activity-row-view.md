---
id: 64f55cfa-9a46-47a2-8228-5aca3de87509
title: "Chat Activity Row View"
type: ingredient
version: 1.0.3
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A chat transcript card for one agent tool call, with its summary, reason, and an Undo button across running, done, undoable, undone and failed states."
platforms:
  - swift
  - macos
tags:
  - chat
  - messaging
  - ui-component
  - agent
  - activity
depends-on:
  - 24199c9b-53ce-41a7-9cce-3b914f0a424a
  - f305da79-fa03-493e-9c08-7186530943c6
related:
  - 4d0c6859-ed34-46ca-bfe4-ca87234ad684
references: []
approved-by: ""
approved-date: ""
---
# Chat Activity Row View
## Overview
The component renders one tool call the agent made, as a single card in the chat transcript: a gear glyph, the tool's name in bold followed by a one-line summary of what it did, the agent's reason for it in quotes beneath, and an Undo button at the trailing edge. A row has five states: running (a spinning indicator in place of the gear, no Undo), done (no Undo, because the call changed nothing or cannot be undone), undoable (Undo shown), undone (the summary struck through, the row greyed, "Undone" in place of Undo) and failed (the refusal or error text in place of Undo). It is built from a message whose role is activity and whose detail is the activity detail. It reports clicks on Undo to its host and changes state only when the host replaces the row.
## Behavioral Requirements
- **layout-columns**: The component MUST lay out three columns: an 18pt glyph column, a flexible text column, and a trailing action column, with 8pt between columns and 2pt between lines.
- **glyph-gear**: In every state except running, the glyph column MUST show `⚙` in the palette's accent color.
- **glyph-running**: In the running state, the glyph column MUST show `◌` rotating continuously, one revolution per second.
- **title-line**: The text column's first line MUST be the tool name in bold in the primary text color, a space, then the summary in the regular weight.
- **reason-line**: When the row has a non-empty reason, the component MUST show it beneath the title line, in the text column only, in the secondary text color, wrapped in typographic double quotes (`“…”`). With no reason, or an empty one, it MUST show no reason line.
- **undo-shown-when-undoable**: The component MUST show an Undo button in the action column only in the undoable state.
- **undo-invokes-host**: A click on Undo MUST invoke the host's undo callback with the row's message, and MUST NOT change the row's state itself.
- **undo-single-shot**: After a click, the Undo button MUST be disabled until the host replaces the row, so one undo cannot be sent twice.
- **undo-needs-callback**: Without an undo callback, the Undo button MUST be shown disabled.
- **undoable-needs-entry**: A row whose state is undoable but which has no entry id MUST be shown as done, with no Undo.
- **done-no-action**: In the done state, the action column MUST be empty.
- **running-no-action**: In the running state, the action column MUST be empty.
- **undone-presentation**: In the undone state, the summary MUST be struck through and drawn in the tertiary text color, the tool name keeps its bold weight in the tertiary color, the whole row MUST be drawn at reduced emphasis, and the action column MUST show the word `Undone` in the terminal font at 11pt, tertiary color.
- **failed-presentation**: In the failed state, the action column MUST show the failure text in the palette's danger color in place of Undo, wrapping within the column, and the row MUST keep its normal border.
- **card-chrome**: The row MUST be drawn as a card with a 1pt border in the palette's border color, the `surface` fill, an 8pt corner radius and padding of 8pt vertical and 10pt horizontal.
- **terminal-font**: All text in the row MUST use the terminal font at 12pt (line height 1.45), except the `Undone` label.
- **width-cap**: The row MUST be 85% of the width it is offered and sit at the leading edge.
- **no-timestamp**: The row MUST draw no timestamp.
- **state-from-message-only**: The component MUST derive every part of its appearance from the message it is given; two equal messages MUST render identically.
- **text-selectable**: The summary and reason text MUST be selectable and copyable.
- **wrap-width-after-layout**: The component MUST set its wrapping labels' maximum layout width to their laid-out width only after a layout pass, never inside one, so layout converges at any width with no recursive pass and no AppKit exception. On AppKit it does this through `WrappingLabelWidths` (CoreMacOS).
- **theme-responsive**: The component MUST re-derive all colors and fonts from the active theme palette whenever it changes, without being re-created.
- **accessibility-identifier**: The Undo button MUST carry the accessibility identifier `chat-activity.undo`.
## Appearance
- **Card**: `surface` fill, 1pt `border` stroke, 8pt radius, 8pt vertical and 10pt horizontal padding, no shadow, 85% of the offered width.
- **Glyph**: `⚙` in the accent color, or `◌` rotating at one revolution per second while running.
- **Title**: tool name bold, summary regular; primary text color.
- **Reason**: secondary text color, in curly double quotes, under the title in the text column.
- **Undo**: the platform's small push button, labelled `Undo`.
- **Undone**: `Undone` in 11pt terminal font, tertiary color; the title struck through in tertiary color.
- **Failed**: failure text in the danger color in the action column.
## States
| State | Appearance change |
|-------|------------------|
| Running | `◌` rotating; title and summary; no Undo; no action text |
| Done | `⚙`; title, summary, optional reason; no Undo |
| Undoable | As done, with an enabled Undo button |
| Undoable, clicked | Undo disabled until the host replaces the row |
| Undone | Struck-through tertiary title, `Undone` in the action column, reduced emphasis |
| Failed | `⚙`; title and summary; failure text in danger color where Undo would be |
| Undoable with no entry id | Shown as Done |
| Focused | The Undo button is a standard focusable control; the row itself is not |
## Accessibility
- **Role**: The row is a group; the Undo button is a button.
- **Label**: The group's label is the spoken form of the title line (`<tool> <summary>`), followed by the reason when present and by the state word (`running`, `undone`, `failed: <text>`) when not done. The Undo button's label is `Undo <tool> <summary>`.
- **State announcement**: The component posts no announcement of its own when a row changes state; the changed group label is read on the next visit.
- **Keyboard path**: Undo takes focus in the key-view loop and activates on Space. Row-level selection, if the host provides it, is the host's.
- **Color dependence**: Undone is conveyed by the word `Undone` and the strike-through, and failed by the failure text, not by color alone. Running is conveyed by the `◌` glyph's different shape and rotation.
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-activity-001 | glyph-running, running-no-action | State running | `◌` rotating; no Undo; no action text |
| chat-activity-002 | glyph-gear, done-no-action | State done | `⚙` in accent color; action column empty |
| chat-activity-003 | undo-shown-when-undoable | State undoable with an entry id | Enabled Undo button shown |
| chat-activity-004 | undo-invokes-host | Click Undo | The callback receives the row's message once; the row's state is unchanged |
| chat-activity-005 | undo-single-shot | Click Undo twice | The callback is invoked once; the button is disabled after the first click |
| chat-activity-006 | undo-needs-callback | Undoable row, no callback | Undo shown disabled |
| chat-activity-007 | undoable-needs-entry | State undoable, no entry id | Shown as done; no Undo |
| chat-activity-008 | title-line | Tool `set_urgency`, summary `6 notices → fyi` | First line is bold `set_urgency` then ` 6 notices → fyi` in regular weight |
| chat-activity-009 | reason-line | Reason `dependabot bumps are routine; you asked to quiet them` | Beneath the title: `“dependabot bumps are routine; you asked to quiet them”` in secondary color |
| chat-activity-010 | reason-line | Reason nil, then reason empty string | No reason line in either case |
| chat-activity-011 | undone-presentation | State undone | Title struck through in tertiary color; `Undone` at 11pt in the action column; no Undo |
| chat-activity-012 | failed-presentation | State failed with `refused: tool is set to never` | That text in danger color in the action column; no Undo |
| chat-activity-013 | card-chrome | Any row | 1pt border, surface fill, 8pt radius, 8/10pt padding |
| chat-activity-014 | width-cap | Offered 600pt | Width 510pt; leading aligned |
| chat-activity-015 | state-from-message-only | Two equal messages | Identical rendering |
| chat-activity-016 | theme-responsive | Theme changes | Colors and fonts update without re-creation |
| chat-activity-017 | accessibility-identifier | Undoable row | The button carries `chat-activity.undo` |
## Edge Cases
- **Empty summary**: The title line shows only the bold tool name.
- **Empty tool name**: The title line shows only the summary; no stray space.
- **Very long summary or reason**: Both wrap inside the text column; the card grows in height.
- **Very long failure text**: Wraps inside the action column, which shares the row's width with the text column; the text column keeps at least 50% of the row.
- **Reason containing quotes**: Shown as given inside the added quotes.
- **State change while Undo is mid-click**: The host's replacement row wins; the view holds no state of its own beyond the disabled flag, which is reset by a new row.
- **Running row that never finishes**: The spinner runs until the host replaces the row; the component has no timeout.
- **Concurrent access**: Not applicable; main-thread only.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `message` | chat message | required | A message with role activity; its activity detail carries call id, tool, summary, reason, entry id and state |
| `maxWidth` | Number | required | The width offered; the row takes 85% of it |
| `onUndo` | callback (optional) | not set | Receives the row's message when Undo is clicked |
## Deep Linking
Not applicable: the row handles no URL scheme, route or deep link.
## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `chat.activity.undo` | `Undo` | The action button's title |
| `chat.activity.undone` | `Undone` | The label shown in place of Undo once undone |
| `chat.activity.undo.accessibility` | `Undo %@` | Accessibility label of the button; the argument is the title line |

The tool name, summary, reason and failure text are caller data and are not translated by the row. The curly quotes around the reason follow the locale's quotation marks where the platform provides them.
## Accessibility Options
| Option | Behavior |
|--------|----------|
| Reduce Motion | Supported: with Reduce Motion on, the running glyph is a static `◌` and does not rotate. |
| Increase Contrast | Delegated to the palette. |
| Differentiate Without Color | Supported: state is carried by glyph, strike-through and words as well as color. |
## Feature Flags
Not applicable: the row has no feature-flag checks.
## Analytics
Not applicable: the row records no events.
## Privacy
Not applicable: the row displays caller-supplied tool names, summaries and reasons, which may describe the user's data; it stores, collects and transmits none of it.
## Logging
Not applicable: the row performs no logging.
## Platform Notes
- **Source (Apple/Swift)**: `SDK/macOS/Features/AIChatWindow/ChatActivityRowView.swift` (`packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/`), an `NSView` subclass, macOS only. It reads `ChatMessage.detail` as `ChatRowDetail.activity(ChatActivityRow)` (`SDK/Core/Chat/ChatRowDetail.swift`), whose `state` is one of running, done, undoable, undone, failed(String). Fonts and colors come from the same palette and `TerminalAppearance` path as `AIChatBubbleView`. The spinner is a Core Animation rotation on the glyph's layer, removed when Reduce Motion is on. Undo is an `NSButton` with `.rounded` bezel and `.small` control size. The code is written after this recipe.
- **SwiftUI**: A `Grid` with three columns and a rotating `Text("◌")` driven by `rotationEffect` and `TimelineView`; the Undo `Button` takes a closure.
- **Compose**: A `Row` inside a bordered `Surface`; rotate the glyph with `rememberInfiniteTransition`, skipped when the system animation scale is 0.
- **WinUI 3**: A `Grid` with `ColumnDefinitions` of 18, `*` and `Auto`; rotate with a `RotateTransform` storyboard.
- **Host contract**: the host maps the row's undo to the agent's undo-by-entry operation and replaces the row with the undone state when the activity feed reports the undo.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/ChatActivityRowView.swift` | planned |

## Design Decisions
**Decision**: The view never changes its own state on an Undo click; it disables the button and waits for the host.
**Rationale**: The undo can be refused (a conflict, a changed notice). Showing `Undone` before the daemon agrees would be a false claim, so the source of truth stays the activity feed.
**Approved**: pending

**Decision**: A read-only tool call produces the same row with no Undo, ending in the done state.
**Rationale**: Read-only calls leave no activity entry to undo, and the mockup shows only changes. The row stays as one quiet line so the transcript still shows what the agent looked at.
**Approved**: pending

**Decision**: The failed state puts the failure text where Undo would be.
**Rationale**: A refused call changed nothing, so there is nothing to undo, and the reason it was refused is the thing the reader needs next. The card keeps its normal border so a refusal does not read as an app error.
**Approved**: pending
## Compliance
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | failed | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |

The code does not exist yet, so these statuses record what the design commits to. `must-unit-test-business-logic` is failed until the conformance tests are written. `must-tolerate-text-expansion` is partial because a very long failure text shares the row with the summary and the design only guarantees the text column's 50% floor. `should-use-dynamic-type-throughout` fails by design: the text follows the terminal font setting.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.2 | 2026-12-09 | Mike Fullerton | Reduce Motion: the activity animation holds still while the system asks for reduced motion (Phase 10). |
| 1.0.1 | 2026-12-06 | Claude Opus 5.5 | wrapping widths go through WrappingLabelWidths (CoreMacOS), applied after the layout pass; setting them inside layout() looped until AppKit raised (seen live in Rooster's chat window) |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (section 4.1); code planned, not yet written |
