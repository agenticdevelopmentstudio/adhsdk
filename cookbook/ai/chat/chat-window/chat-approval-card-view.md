---
id: a69ff03b-1786-427a-9572-ef4c2f6a7af4
title: "Chat Approval Card View"
type: ingredient
version: 1.0.2
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A chat transcript card for an agent approval request, with Deny and Approve buttons and a resolved line for approved, denied and expired."
platforms:
  - swift
  - macos
tags:
  - chat
  - messaging
  - ui-component
  - agent
  - approval
depends-on:
  - 24199c9b-53ce-41a7-9cce-3b914f0a424a
  - f305da79-fa03-493e-9c08-7186530943c6
related:
  - 4d0c6859-ed34-46ca-bfe4-ca87234ad684
references: []
approved-by: ""
approved-date: ""
---
# Chat Approval Card View
## Overview
The component renders one approval request the agent has raised, as a highlighted card in the chat transcript: a header "⚠ Approval needed · <tool>", a summary of the change the agent wants to make, the agent's reason in quotes, and two buttons, Deny and Approve, with Approve drawn as the prominent button. Once the request is resolved the buttons are replaced by a single line saying how: "Approved by you", "Denied by you", "Approved by <caller>", "Denied by <caller>" or "Expired". A pending card also expires itself when its deadline passes. It is built from a message whose role is approval and whose detail is the approval detail, reports button clicks to its host, and changes state only when the host replaces the card (apart from the local expiry).
## Behavioral Requirements
- **header-line**: The card MUST show a header line reading `⚠ Approval needed · ` followed by the tool name, in the palette's warning color, semibold.
- **summary-line**: The card MUST show the summary beneath the header in the primary text color.
- **reason-line**: When the card has a non-empty reason, it MUST show it beneath the summary in the secondary text color wrapped in typographic double quotes (`“…”`); with no reason, or an empty one, it MUST show no reason line.
- **pending-buttons**: In the pending state, the card MUST show two buttons, `Deny` then `Approve`, right-aligned in a row 8pt below the last text line, 8pt apart.
- **approve-prominent**: The `Approve` button MUST be drawn as the prominent button (accent fill, contrasting text); `Deny` MUST be drawn as the ordinary button.
- **approve-no-key-equivalent**: The card MUST NOT bind the Return key to `Approve`; Return stays with the composer.
- **buttons-invoke-host**: A click on `Approve` or `Deny` MUST invoke the host's matching callback with the card's message, and MUST NOT change the card's state itself.
- **buttons-single-shot**: After either click, both buttons MUST be disabled until the host replaces the card.
- **buttons-need-callbacks**: A button without its callback MUST be shown disabled.
- **resolved-line-approved**: In the approved state, the buttons MUST be replaced by the text `Approved by you` when the approver is the local user, and `Approved by <caller>` for any other approver, where the approver is the caller's name as given.
- **resolved-line-denied**: In the denied state, the buttons MUST be replaced by `Denied by you` or `Denied by <caller>` by the same rule.
- **resolved-line-expired**: In the expired state, the buttons MUST be replaced by `Expired`.
- **local-user-name**: An approver value of `user` MUST be shown as `you`; every other value MUST be shown as given.
- **resolved-line-style**: The resolved line MUST be drawn in the secondary text color, in the terminal font at 11pt, right-aligned where the buttons were.
- **self-expiry**: A card that is pending when its deadline passes MUST show itself as expired at that moment, without a host update, and MUST disable its buttons; a pending card whose deadline is already past when it is created MUST show as expired at once.
- **host-state-authoritative**: When the host later replaces the card with any state, the component MUST show that state, even over a local expiry.
- **resolved-header-stays**: Resolving MUST NOT change the header, summary or reason.
- **card-chrome**: The card MUST be drawn with a 1pt border in the warning color at 45% alpha, a fill of the warning color at 6% alpha, an 8pt corner radius and padding of 10pt vertical and 12pt horizontal.
- **terminal-font**: All text MUST use the terminal font at 12pt (line height 1.5), except the resolved line.
- **width-cap**: The card MUST be 85% of the width it is offered and sit at the leading edge.
- **no-timestamp**: The card MUST draw no timestamp.
- **text-selectable**: The summary and reason text MUST be selectable and copyable.
- **wrap-width-after-layout**: The component MUST set its wrapping labels' maximum layout width to their laid-out width only after a layout pass, never inside one, so layout converges at any width with no recursive pass and no AppKit exception. On AppKit it does this through `WrappingLabelWidths` (CoreMacOS).
- **theme-responsive**: The component MUST re-derive all colors and fonts from the active theme palette whenever it changes, without being re-created.
- **accessibility-identifiers**: The buttons MUST carry the identifiers `chat-approval.approve` and `chat-approval.deny`.
## Appearance
- **Card**: warning color at 6% alpha fill, 1pt warning color at 45% alpha border, 8pt radius, 10pt vertical and 12pt horizontal padding, no shadow, 85% of the offered width.
- **Header**: `⚠ Approval needed · <tool>`, semibold, warning color.
- **Body**: summary in primary text; reason in secondary text in curly quotes; 12pt terminal font, 1.5 line height.
- **Buttons**: right-aligned, 8pt gap, 8pt above; `Deny` ordinary, `Approve` prominent (accent fill).
- **Resolved line**: 11pt terminal font, secondary text color, right-aligned.
## States
| State | Appearance change |
|-------|------------------|
| Pending | Header, summary, reason, `Deny` and `Approve` enabled |
| Pending, clicked | Both buttons disabled until the host replaces the card |
| Pending, deadline passed | Shown as Expired without a host update |
| Approved(by) | Buttons replaced by `Approved by you` or `Approved by <caller>` |
| Denied(by) | Buttons replaced by `Denied by you` or `Denied by <caller>` |
| Expired | Buttons replaced by `Expired` |
| Missing callback | The matching button shown disabled |
| Focused | Each button is a standard focusable control; the card itself is not |
## Accessibility
- **Role**: The card is a group; each button is a button.
- **Label**: The group's label is `Approval needed, <tool>. <summary>. <reason>.` with the resolved line appended when resolved. The buttons' labels are `Approve <tool>` and `Deny <tool>`.
- **State announcement**: When a card resolves, the component posts a polite accessibility announcement of the resolved line, because the buttons the reader was on disappear.
- **Keyboard path**: Both buttons are in the key-view loop and activate on Space. Return is deliberately not bound (see **approve-no-key-equivalent**).
- **Color dependence**: The card is marked by the `⚠` glyph and the header words as well as the warning tint, and the outcome is stated in words.
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-approval-001 | header-line | Tool `update_overrides` | Header reads `⚠ Approval needed · update_overrides` in warning color |
| chat-approval-002 | summary-line | Summary `Add override: source = ci, level = error → Full Screen` | Shown beneath the header |
| chat-approval-003 | reason-line | Reason `you asked for CI failures to be full screen from now on` | `“you asked for CI failures to be full screen from now on”` in secondary color |
| chat-approval-004 | reason-line | Reason nil, then empty | No reason line |
| chat-approval-005 | pending-buttons, approve-prominent | Pending state | `Deny` then `Approve`, right-aligned; `Approve` prominent |
| chat-approval-006 | approve-no-key-equivalent | Pending card in a window with a composer | Return does not activate `Approve` |
| chat-approval-007 | buttons-invoke-host | Click `Approve` | `onApprove` receives the card's message once; state unchanged |
| chat-approval-008 | buttons-invoke-host | Click `Deny` | `onDeny` receives the card's message once |
| chat-approval-009 | buttons-single-shot | Click `Approve`, then try `Deny` | Second click does nothing; both disabled |
| chat-approval-010 | buttons-need-callbacks | No `onDeny` | `Deny` shown disabled |
| chat-approval-011 | resolved-line-approved, local-user-name | State approved by `user` | `Approved by you` in place of the buttons |
| chat-approval-012 | resolved-line-approved | State approved by `rooster-cli` | `Approved by rooster-cli` |
| chat-approval-013 | resolved-line-denied | State denied by `user` | `Denied by you` |
| chat-approval-014 | resolved-line-denied | State denied by `rooster-cli` | `Denied by rooster-cli` |
| chat-approval-015 | resolved-line-expired | State expired | `Expired` |
| chat-approval-016 | self-expiry | Pending card with deadline 2 s ahead; wait 3 s | Shows `Expired`; buttons disabled or gone |
| chat-approval-017 | self-expiry | Pending card whose deadline is in the past | Shows `Expired` at once |
| chat-approval-018 | host-state-authoritative | Locally expired card; host sends approved by `user` | Shows `Approved by you` |
| chat-approval-019 | resolved-header-stays | Pending then approved | Header, summary and reason unchanged |
| chat-approval-020 | card-chrome, width-cap | Offered 600pt | 1pt warning border at 45%, 6% fill, 8pt radius; width 510pt |
| chat-approval-021 | accessibility-identifiers | Pending card | Buttons carry `chat-approval.approve` and `chat-approval.deny` |
| chat-approval-022 | theme-responsive | Theme changes | Colors and fonts update without re-creation |
## Edge Cases
- **Deadline exactly now**: A deadline equal to the current time counts as past.
- **Clock changes**: The self-expiry compares the wall clock when it fires; a clock set back while a card is pending can leave it pending until the host replaces it.
- **Host resolves while the reader hovers a button**: The buttons are replaced by the resolved line; the click that was about to land is dropped.
- **Very long summary or reason**: Both wrap; the buttons stay below the last line.
- **Empty tool name**: The header reads `⚠ Approval needed`, with no separator.
- **Approver value empty**: Shown as `Approved by ` followed by nothing; the host should not send it, and the component does not guard it.
- **Resolved before first display** (a reloaded transcript): Shows the resolved line directly; no buttons are ever created.
- **Concurrent access**: Not applicable; main-thread only, and the expiry fires on the main thread.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `message` | chat message | required | A message with role approval; its approval detail carries request id, tool, summary, reason, expiry and state |
| `maxWidth` | Number | required | The width offered; the card takes 85% of it |
| `onApprove` | callback (optional) | not set | Receives the card's message when `Approve` is clicked |
| `onDeny` | callback (optional) | not set | Receives the card's message when `Deny` is clicked |
## Deep Linking
Not applicable: the card handles no URL scheme, route or deep link.
## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `chat.approval.header` | `⚠ Approval needed · %@` | Header; the argument is the tool name |
| `chat.approval.approve` | `Approve` | Prominent button |
| `chat.approval.deny` | `Deny` | Ordinary button |
| `chat.approval.approved.you` | `Approved by you` | Resolved line |
| `chat.approval.approved.by` | `Approved by %@` | Resolved line; the argument is the caller |
| `chat.approval.denied.you` | `Denied by you` | Resolved line |
| `chat.approval.denied.by` | `Denied by %@` | Resolved line; the argument is the caller |
| `chat.approval.expired` | `Expired` | Resolved line |

The tool name, summary, reason and caller name are caller data and are not translated by the card.
## Accessibility Options
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the card has no animation. |
| Increase Contrast | Delegated to the palette; the warning tint is a palette role. |
| Differentiate Without Color | Supported: the glyph, the header words and the resolved wording carry the meaning. |
## Feature Flags
Not applicable: the card has no feature-flag checks.
## Analytics
Not applicable: the card records no events.
## Privacy
Not applicable: the card displays caller-supplied summaries and reasons, which may describe the user's data; it stores, collects and transmits none of it. The approver name it shows is supplied by the host.
## Logging
Not applicable: the card performs no logging.
## Platform Notes
- **Source (Apple/Swift)**: `SDK/macOS/Features/AIChatWindow/ChatApprovalCardView.swift` (`packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/`), an `NSView` subclass, macOS only. It reads `ChatMessage.detail` as `ChatRowDetail.approval(ChatApprovalRow)` (`SDK/Core/Chat/ChatRowDetail.swift`), whose `state` is pending, approved(by:), denied(by:) or expired. The self-expiry is a single `Timer` scheduled on the main run loop for `expiresAt`, invalidated when the view is removed or its message is replaced. `Approve` is an `NSButton` with the accent bezel color and no `keyEquivalent`. The code is written after this recipe.
- **SwiftUI**: A `VStack` in a `RoundedRectangle` overlay; `Button(...).buttonStyle(.borderedProminent)` for Approve without `.keyboardShortcut(.defaultAction)`; a `Task.sleep(until:)` for the expiry.
- **Compose**: A `Column` in a bordered `Surface`; `Button` and `OutlinedButton`; a `LaunchedEffect(expiresAt)` delay for the expiry.
- **WinUI 3**: A `Border` with a `StackPanel`; `AccentButtonStyle` for Approve and `IsDefault` left false; a `DispatcherTimer` for the expiry.
- **Host contract**: the host maps `Approve` and `Deny` to the agent's approval-resolve operation with its own caller name, maps the local caller to the approver value `user`, and replaces the card with the resolved state when the daemon confirms.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/ChatApprovalCardView.swift` | planned |

## Design Decisions
**Decision**: Approve is the prominent button but is not bound to Return.
**Rationale**: The chat window's composer owns Return, and a reader typing a message must never approve a change by accident. The prominent drawing still tells the reader which button is the expected answer.
**Approved**: pending

**Decision**: A pending card expires itself at its deadline, and the host's state overrides it afterwards.
**Rationale**: The daemon times an approval out on its own clock, but the window may not hear of it at once. Showing live buttons for a request that can no longer be answered would invite a click that is certain to fail; the host's later state is still the truth.
**Approved**: pending

**Decision**: The approver value `user` is the one reserved name, shown as `you`.
**Rationale**: The card must say whether the reader or something else answered, and `Approved by you` reads better than a raw identifier. Every other caller is shown as given so a CLI or another app stays recognisable.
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

The code does not exist yet, so these statuses record what the design commits to. `must-unit-test-business-logic` is failed until the conformance tests are written. `should-use-dynamic-type-throughout` fails by design: the text follows the terminal font setting. Keyboard navigation is partial because the card's buttons are focusable but the card is not a row-selection target.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.1 | 2026-12-06 | Claude Opus 5.5 | wrapping widths go through WrappingLabelWidths (CoreMacOS), applied after the layout pass, never inside it |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (section 4.1); code planned, not yet written |
