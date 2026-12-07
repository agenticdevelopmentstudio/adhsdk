---
id: 9370e517-b633-4c33-bee2-56dd9690869d
title: "Notice Routing Rules"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-06
modified: 2026-12-06
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Which style set presents a notice: per-urgency sets, ordered rule overrides, and the per-notice display override that wins over both."
platforms:
  - swift
  - macos
tags:
  - notifications
  - routing
  - styles
  - logic
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Notice Routing Rules
## Overview

`NoticeRoutingRules` (adhsdk `Notifications`) maps a notice to the `NoticeStyleSet` that presents it: one set per urgency (fyi, eventually, soon, now, emergency), an ordered list of `Override`s tried first (match on source, category, urgency; target another urgency's set or `hide`), and globals (screens, crawl settings). This ingredient adds the per-notice display override: `Notice.displayOverride`, a `NoticeDisplayOverride` that wins over every rule.
## Behavioral Requirements

### NoticeDisplayOverride

- **override-cases**: `NoticeDisplayOverride` MUST have exactly three cases: `style(Notice.Urgency)`, `items(NoticeStyleSet)` and `hide`; it is `Codable`, `Sendable` and `Equatable`.
- **override-encoding**: `style(u)` MUST encode as the bare urgency string, `hide` as the string `"hide"`, and `items(set)` as `{"items": <set>}`.
- **override-decoding**: Decoding MUST also accept `{"style": "<urgency>"}` as `style`.
- **override-lenient**: On `Notice`, a `displayOverride` of an unknown shape MUST decode as nil without failing the notice.
- **notice-field**: `Notice` MUST carry `displayOverride: NoticeDisplayOverride?` under the coding key `displayOverride`, omitted when nil.

### Resolution

- **override-wins**: `style(for:effectiveUrgency:)` MUST consult `notice.displayOverride` before the rule overrides: `style(u)` answers the set for `u`, `items(set)` answers `set`, `hide` answers the effective urgency's set with no items (`hidden`).
- **override-absent**: With no display override, resolution MUST be unchanged: the first matching rule override, then the urgency's set.
- **defaults-unchanged**: The built-in sets MUST stay: fyi a toast with auto-dismiss 8, eventually and soon a toast, now a floating centre alert, emergency full screen.
## Appearance

Not applicable: this is a data contract, not a visual component.
## States

Not applicable: this is a data contract, not a visual component.
## Accessibility

Not applicable: this is a data contract, not a visual component.
## Conformance Test Vectors

The tests live in `NoticeDisplayOverrideTests` under the Notifications tests. The recipe is written before the code.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| rules-override-001 | override-encoding | Encode `.style(.now)`, `.hide`, `.items(set)` | `"now"`, `"hide"`, `{"items":{…}}`. |
| rules-override-002 | override-decoding | Decode `{"style":"soon"}` | `.style(.soon)`. |
| rules-override-003 | override-lenient | A notice JSON with `"displayOverride": 42` | Decodes; `displayOverride` is nil. |
| rules-override-004 | override-wins | A rule override sends source `ci` to `hide`; the notice from `ci` has `displayOverride` `.style(.emergency)` | The emergency set. |
| rules-override-005 | override-wins | `.items(set)` | Exactly `set`. |
| rules-override-006 | override-wins | `.hide` on a `now` notice | The `now` set with no items. |
| rules-override-007 | override-absent | No override, no rules | The urgency's set. |
## Edge Cases

- **Override urgency with no stored set**: answers that urgency's built-in default.
- **`items` with an empty list**: presents nothing, like `hide`, but keeps the given snooze and dismiss options.
- **Escalation**: `hide` uses the effective (escalated) urgency's options; `style` and `items` ignore escalation, because the override is explicit.
- **Error states of a dependency**: none.
- **Offline or disconnected state**: not applicable.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `Notice.displayOverride` | `NoticeDisplayOverride?` | nil | How this one notice is drawn, whatever the rules say. |
## Deep Linking

Not applicable.
## Localization

Not applicable.
## Accessibility Options

Not applicable: this is a data contract, not a visual component.
## Feature Flags

Not applicable.
## Analytics

Not applicable.
## Privacy

Not applicable: a display preference stored with the notice.
## Logging

Not applicable.
## Platform Notes

- **Swift**: custom `init(from:)`/`encode(to:)` with a single-value container for the string forms and a keyed container for `items`/`style`.
- **Kotlin / TypeScript**: a sealed class or tagged union with a custom serializer for the bare-string forms.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Notifications/NoticeRoutingRules.swift` | confirmed (1.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Notifications/NoticeDisplayOverride.swift` | confirmed (1.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Notifications/Notice.swift` | confirmed (1.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Notifications/Notice+Coding.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The per-notice override wins over the rule overrides.
**Rationale**: It is a decision about one notice, made after the rules, by the user or an agent; a rule written earlier should not undo it.
**Approved**: 2026-12-06

**Decision**: `style` and `hide` encode as bare strings, like the rule `Target`.
**Rationale**: One spelling for the same idea in the rules and on a notice; `{"style":…}` is still read.
**Approved**: 2026-12-06
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | best-practices |

Resolution is pure data, so separation of concerns passes. Tests are named above and written with the code. An unknown shape decodes as nil explicitly.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation (model-support Phase 3). |
