---
id: 59e0c0ad-239b-4c55-a0ef-5b97eb8b7f2c
title: "Chat Thinking Row View"
type: ingredient
version: 1.0.2
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A collapsible chat transcript row showing the model's reasoning: Thinking… while it streams, Thought for N s when done."
platforms:
  - swift
  - macos
tags:
  - chat
  - messaging
  - ui-component
  - thinking
depends-on:
  - 24199c9b-53ce-41a7-9cce-3b914f0a424a
  - f305da79-fa03-493e-9c08-7186530943c6
related:
  - 4d0c6859-ed34-46ca-bfe4-ca87234ad684
references: []
approved-by: ""
approved-date: ""
---
# Chat Thinking Row View
## Overview
The component renders one model-reasoning row in a chat transcript: a disclosure line that reads "Thinking…" while the reasoning is still streaming and "Thought for N s" once it is done, above a body that holds the reasoning text. The body is open while the reasoning streams and folds away when it finishes, unless the reader opened or closed it themselves, in which case the reader's choice stands. It is a transcript row of its own, not a bubble: it has no fill, no border and no timestamp, sits at the transcript's leading edge, and shows its text in the secondary color, so it reads as the assistant's working rather than as something the assistant said. It is built from a message whose role is thinking and whose detail is the thinking detail; it does no I/O and owns no conversation state.
## Behavioral Requirements
- **label-streaming**: While the row's duration is absent (the reasoning is still arriving), the disclosure line MUST read exactly `Thinking…` (a single ellipsis character).
- **label-finished**: Once the duration is present, the disclosure line MUST read `Thought for N s`, where N is the duration in seconds rounded to the nearest whole second, never below 1 (a duration of 0.2 reads `Thought for 1 s`).
- **disclosure-chevron**: The disclosure line MUST be preceded by a chevron glyph: `▸` while the body is collapsed and `▾` while it is expanded.
- **disclosure-toggles**: A click on the disclosure line (chevron or label) MUST toggle the body between expanded and collapsed.
- **expanded-while-streaming**: A row whose duration is absent MUST start with its body expanded.
- **collapses-when-finished**: When the duration changes from absent to present, the body MUST collapse, unless the reader has toggled this row since it was created.
- **reader-choice-sticks**: Once the reader has toggled the row, the component MUST keep the reader's expanded or collapsed choice across every later update to the row, including the transition from streaming to finished.
- **toggle-reported-to-host**: The component MUST report each reader toggle (the row's id and the new expanded state) through an optional callback, so the host can restore the state when it rebuilds the row.
- **initial-state-from-host**: The component MUST accept an initial expanded state from the host; a host-supplied state counts as a reader choice for **reader-choice-sticks**.
- **body-secondary-text**: The body MUST show the reasoning text in the palette's secondary text color, in the terminal font at 12pt, italic.
- **body-leading-rule**: The body MUST be set off by a 2pt vertical rule on its leading edge in the palette's border color, with 10pt of padding between the rule and the text, 4pt above and below the text, and a 4pt leading margin.
- **body-hidden-when-collapsed**: While collapsed, the component MUST show only the disclosure line and no part of the body.
- **empty-body-no-expansion**: A row whose text is empty MUST still show its disclosure line, and MUST show no body (no rule, no padding) even while expanded.
- **text-updates-in-place**: When the row's text grows, the component MUST show the new text without altering the expanded state.
- **no-bubble-chrome**: The component MUST draw no fill, no border, no corner radius and no timestamp.
- **width-cap**: The component MUST cap its width at 85% of the width it is offered, and MUST sit at the leading edge, with no leading spacer.
- **text-selectable**: The body text MUST be selectable and copyable while expanded.
- **wrap-width-after-layout**: The component MUST set its wrapping labels' maximum layout width to their laid-out width only after a layout pass, never inside one, so layout converges at any width with no recursive pass and no AppKit exception. On AppKit it does this through `WrappingLabelWidths` (CoreMacOS).
- **disclosure-colors**: The disclosure line MUST use the palette's tertiary text color, with no accent color.
- **theme-responsive**: The component MUST re-derive every color and the font from the active theme palette whenever it changes, without being re-created.
- **accessibility-identifier**: The disclosure control MUST carry the accessibility identifier `chat-thinking.toggle`.
## Appearance
- **Disclosure line**: terminal font 12pt, tertiary text color, `▸ ` or `▾ ` before the label.
- **Body**: terminal font 12pt italic, secondary text color, 1.5 line height; 2pt leading rule in the `border` role; 10pt text indent; 4pt top and bottom padding; 4pt leading margin; 4pt gap below the disclosure line.
- **Row**: no fill, no border, no shadow, no timestamp. Width at most 85% of the offered width, leading aligned.
- **Motion**: the body appears and disappears with no animation.
## States
| State | Appearance change |
|-------|------------------|
| Streaming, expanded (default while streaming) | Label `Thinking…`, `▾`, body shows the text so far |
| Streaming, reader collapsed | Label `Thinking…`, `▸`, body hidden; text still accumulates |
| Finished, collapsed (default once finished) | Label `Thought for N s`, `▸`, body hidden |
| Finished, reader opened | Label `Thought for N s`, `▾`, body shows the full text |
| Finished, reader closed while streaming | Stays collapsed |
| Empty text | Disclosure line only; no body in any state |
| Hover / pressed | The platform's own pointer feedback; the component adds none |
| Focused | Not applicable to the row itself; the disclosure control is a standard focusable control |
## Accessibility
- **Role**: The disclosure control is exposed as a disclosure button.
- **Label**: The control's accessibility label is its visible label (`Thinking…` or `Thought for N s`); its value is `expanded` or `collapsed`.
- **State announcement**: A toggle changes the control's value, which assistive technology reads on its next visit; the component posts no explicit announcement. Arrival of new streamed text is not announced.
- **Keyboard path**: The disclosure control takes keyboard focus in the window's key-view loop and toggles on Space or Return.
- **Color dependence**: The row is distinguished from assistant text by position in the transcript, italic style and the leading rule as well as by its color, so it does not depend on color alone.
- **Minimum tap target**: Pointer-driven control on a platform with no minimum; the click target is the whole disclosure line.
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-thinking-001 | label-streaming | Row with duration absent | Disclosure reads `Thinking…` |
| chat-thinking-002 | label-finished | Duration 3.0 | Disclosure reads `Thought for 3 s` |
| chat-thinking-003 | label-finished | Duration 2.4 | Reads `Thought for 2 s` |
| chat-thinking-004 | label-finished | Duration 2.6 | Reads `Thought for 3 s` |
| chat-thinking-005 | label-finished | Duration 0.2 | Reads `Thought for 1 s` |
| chat-thinking-006 | expanded-while-streaming, disclosure-chevron | Row with duration absent, no host state | Body shown, chevron `▾` |
| chat-thinking-007 | collapses-when-finished | Streaming row, never toggled, duration then set | Body hidden, chevron `▸` |
| chat-thinking-008 | disclosure-toggles | Finished collapsed row; click the disclosure line | Body shown, chevron `▾` |
| chat-thinking-009 | reader-choice-sticks | Streaming row; reader collapses it; duration then set | Stays collapsed |
| chat-thinking-010 | reader-choice-sticks | Finished collapsed row; reader opens it; text then grows | Stays expanded |
| chat-thinking-011 | toggle-reported-to-host | Reader toggles a row | The callback receives the row id and the new state once |
| chat-thinking-012 | initial-state-from-host | Host supplies expanded for a finished row | Body shown; a later duration change does not collapse it |
| chat-thinking-013 | empty-body-no-expansion | Empty text, expanded | Disclosure line only; no rule |
| chat-thinking-014 | text-updates-in-place | Expanded row; text grows by a chunk | New text shown; still expanded |
| chat-thinking-015 | no-bubble-chrome, width-cap | Row offered 600pt | No fill/border/timestamp; width at most 510pt; leading aligned |
| chat-thinking-016 | body-secondary-text, theme-responsive | Theme changes | Body and disclosure colors update without re-creation |
| chat-thinking-017 | accessibility-identifier | Any row | The disclosure control carries `chat-thinking.toggle` |
## Edge Cases
- **Negative or non-finite duration**: A negative, NaN or infinite duration MUST be treated as 0, which reads `Thought for 1 s`.
- **Very long reasoning text**: The body wraps within the width cap and is not line-limited; the transcript scrolls.
- **Duration arrives with no text ever received**: The row shows `Thought for N s` with no body; the toggle still toggles but reveals nothing.
- **Row replaced while the reader has it open**: The host restores the reader's state through the initial-state input, so a rebuild does not collapse it.
- **Row created already finished** (a reloaded transcript): The body starts collapsed; there is no streaming phase.
- **Concurrent access**: Not applicable; the view is touched only from the main thread.
- **Error and offline states**: Not applicable; the view does no I/O.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `message` | chat message | required | A message with role thinking; its `text` is the body and its thinking detail's duration is the label's source |
| `maxWidth` | Number | required | The width offered; the row takes 85% of it |
| `isExpanded` | Boolean (optional) | not set | Host-supplied expanded state; when set it counts as a reader choice |
| `onToggle` | callback (optional) | not set | Receives the row id and the new expanded state on each reader toggle |
## Deep Linking
Not applicable: the row is a subview of a chat transcript and handles no URL scheme, route or deep link.
## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `chat.thinking.streaming` | `Thinking…` | Disclosure label while the reasoning streams |
| `chat.thinking.finished` | `Thought for %d s` | Disclosure label once finished; the unit `s` is part of the string |

The seconds count is formatted with the current locale's integer formatting; the surrounding words are not pluralized because the unit is an abbreviation.
## Accessibility Options
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the row has no animation. |
| Increase Contrast | Delegated to the palette: the row uses only palette roles. |
| Differentiate Without Color | Supported: the italic style, the leading rule and the chevron mark the row without color. |
## Feature Flags
Not applicable: the row has no feature-flag checks; the host decides whether to create thinking rows.
## Analytics
Not applicable: the row records no events.
## Privacy
Not applicable: the row renders a caller-supplied message and stores, collects and transmits nothing itself. The reasoning text it shows is model output the host already holds.
## Logging
Not applicable: the row performs no logging.
## Platform Notes
- **Source (Apple/Swift)**: `SDK/macOS/Features/AIChatWindow/ChatThinkingRowView.swift` (`packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/`), an `NSView` subclass, macOS only. The row reads the thinking detail's duration from `ChatMessage.detail` (`ChatRowDetail.thinking(durationSeconds:)`, `SDK/Core/Chat/ChatRowDetail.swift`). It resolves colors and the terminal font through the same palette and `TerminalAppearance` path as `AIChatBubbleView`, and observes theme changes with `observeTheme`. The code is written after this recipe; until then the recipe is the contract.
- **SwiftUI**: A `DisclosureGroup`-like `VStack` with a `Button` label and, when expanded, a `Text` with a leading `Rectangle` overlay of 2pt; keep the expanded state in a binding the host owns.
- **Compose**: A `Column` with a clickable `Row` for the label and a plain `if (expanded)` body, so no animation is added.
- **WinUI 3**: An `Expander` with `HeaderTemplate` for the label and a left `BorderThickness` of 2 on the body.
- **Host contract**: `ChatView` and `ChatTranscriptRowView` own the per-row expanded state across rebuilds, keyed by message id, in the same way they carry bubble expansion; this recipe's `onToggle` and `isExpanded` are the two ends of that contract.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/ChatThinkingRowView.swift` | planned |

## Design Decisions
**Decision**: The row collapses itself when the reasoning finishes unless the reader has toggled it.
**Rationale**: While the model thinks, the text is the only sign of progress, so it is open. Once the answer starts, the reasoning is background and should give the answer the space. Respecting an explicit reader toggle keeps a row they chose to read from closing under them.
**Approved**: pending

**Decision**: The label counts whole seconds, rounded, with a floor of 1.
**Rationale**: The mockup reads `Thought for 3 s`. A label of `0 s` would read as no thinking at all, which is misleading for a row that exists.
**Approved**: pending

**Decision**: The row has no timestamp and no bubble.
**Rationale**: It is not a message the assistant sent; the answer bubble below it carries the time. Drawing it as a bubble would make the working look like speech.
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
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

The code does not exist yet, so these statuses record what the design commits to. `must-unit-test-business-logic` is failed until the conformance tests are written. Accessibility and should-store-in-platform-resource-files rows are partial because the design names the labels and keys but the code has not wired them. `should-use-dynamic-type-throughout` fails by design for the same reason as the sibling bubble: the text follows the terminal font setting, not the general text-size control.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.1 | 2026-12-06 | Claude Opus 5.5 | wrapping width goes through WrappingLabelWidths (CoreMacOS), applied after the layout pass, never inside it |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (section 4.1); code planned, not yet written |
