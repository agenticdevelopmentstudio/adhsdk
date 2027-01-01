---
id: 60c78e98-6078-4935-860b-c9fe9527b291
title: "Notice Presentation Center"
type: ingredient
version: 1.0.2
status: review
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Host commands to the presentation center: reshow, hide and restyle a notice, and the in-memory hidden-id set."
platforms:
  - swift
  - macos
tags:
  - notifications
  - presentation
  - logic
depends-on: []
related:
  - 9370e517-b633-4c33-bee2-56dd9690869d
references: []
approved-by: ""
approved-date: ""
---

# Notice Presentation Center
## Overview

`NoticePresentationCenter` (adhsdk `NotificationsUI`) decides which notices are on screen and how: it routes each notice through the `NoticeRoutingRules` to a style set and hands the set's items to the presenters (toast, alert, crawl, full screen, Notification Center). This ingredient covers the three commands a host can give it from outside the arrival flow: `reshow`, `hide` and `restyle`, and the `hiddenIDs` set that keeps a hidden notice off screen. The rest of the center (arrival, folding, the focus hold, escalation, snooze, reconcile) is described by its source and is unchanged here except where a requirement below says so.
## Behavioral Requirements

### reshow

- **reshow-presents**: `reshow(_ notice: Notice)` MUST present the notice now with `rules.style(for:)` (its display override included), whatever its state or expiry, bypassing the evaluated-id check, flood folding and the focus hold.
- **reshow-replaces**: A notice already on screen MUST be replaced, not duplicated.
- **reshow-clears-hidden**: `reshow` MUST remove the id from `hiddenIDs`.
- **reshow-honours-hidden-style**: When the notice's style set has no items, `reshow` MUST present nothing.

### hide

- **hide-removes**: `hide(id:)` MUST take every card of the notice off screen and MUST NOT change any stored state or report a user dismissal.
- **hide-remembers**: `hide(id:)` MUST add the id to `hiddenIDs`, even when the notice was not on screen.
- **hidden-skipped**: While an id is in `hiddenIDs`, `receive`, `restyle` and `reconcile(active:covering:)` MUST NOT present it.
- **hidden-cleared**: An id MUST leave `hiddenIDs` on `reshow`, on `apply` of a state change to any state other than `unread`, and when a `reconcile` no longer lists it among the active notices and its `covering` takes in the last copy of the notice the center saw (an id never seen as a notice has no copy, so any such reconcile clears it). A partial reconcile that does not cover the notice MUST leave it hidden.
- **hidden-in-memory**: `hiddenIDs` MUST live in memory only.

### restyle

- **restyle-on-screen**: `restyle(_ notice: Notice)` MUST route the notice again and replace its cards when it is on screen.
- **restyle-off-screen**: When the notice is not on screen (or is hidden), `restyle` MUST do nothing.

### Unknown ids

- **unknown-id-ignored**: `hide(id:)` for an id the center has never seen MUST only record it in `hiddenIDs`; `restyle` of an unknown notice MUST do nothing; neither may fail.
## Appearance

Unchanged: the commands reuse the presenters' existing cards and windows.
## States

Per notice id, as seen by the center: **not shown**, **on screen**, **hidden**. `reshow` moves any of them to on screen (or not shown, when the style has no items); `hide` moves any to hidden; `restyle` keeps on screen and leaves the others. A state change other than `unread` and a reconcile that covers the notice and drops it move hidden back to not shown.
## Accessibility

Unchanged: the cards a command shows are the presenters' ordinary cards, with their existing accessibility.
## Conformance Test Vectors

The tests live in `NoticePresentationCenterCommandTests` under the NotificationsUI tests. The recipe is written before the code.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| center-cmd-001 | reshow-presents | A read notice the center already evaluated; `reshow` | The toast presenter shows it. |
| center-cmd-002 | reshow-replaces | A notice on screen; `reshow` | One card, not two. |
| center-cmd-003 | hide-removes, hide-remembers | A notice on screen; `hide(id:)` | The presenter dismisses it; no state change is reported. |
| center-cmd-004 | hidden-skipped | Hide, then `receive` and `reconcile` with the notice active | Nothing is shown. |
| center-cmd-005 | reshow-clears-hidden | Hide, then `reshow` | Shown again. |
| center-cmd-006 | restyle-on-screen | A toast on screen; `restyle` with a display override `.style(.now)` | The alert presenter shows it and the toast is gone. |
| center-cmd-007 | restyle-off-screen | `restyle` of a notice not on screen | Nothing is shown. |
| center-cmd-008 | hidden-cleared | Hide, then `apply` a change to `archived`, then `receive` the notice unread | Shown. |
| center-cmd-009 | unknown-id-ignored | `hide(id: "nope")`, `restyle` of an unseen notice | No crash, nothing shown. |
| center-cmd-010 | reshow-honours-hidden-style | `reshow` of a notice whose override is `.hide` | Nothing is shown. |
## Edge Cases

- **Restyle of a hidden notice**: does nothing (`hidden-skipped`); only `reshow` brings it back.
- **Rebroadcast of a hidden notice** (an urgency change): skipped while hidden.
- **Reshow of an expired or finished notice**: shown, because reshow bypasses lifecycle checks; the host decides whether to send it.
- **App restart**: `hiddenIDs` is forgotten; a reconcile may show a previously hidden active notice again.
- **Error states of a dependency**: none; the commands call presenters only.
- **Offline or disconnected state**: not applicable; the commands are in-process.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `notice` | `Notice` | none | The notice to reshow or restyle, as the host last stored it. |
| `id` | `String` | none | The notice id to hide. |
## Deep Linking

Not applicable: the commands are in-process calls; a host maps its own wire commands onto them.
## Localization

Not applicable: no new string.
## Accessibility Options

Unchanged: the presenters honour the existing display options.
## Feature Flags

Not applicable.
## Analytics

Not applicable.
## Privacy

Not applicable: the center holds notices in memory only and adds no storage.
## Logging

Not applicable: the commands make no log call.
## Platform Notes

- **AppKit**: the center is `@MainActor`; presenters are AppKit windows.
- **Compose / React**: a presenter controller with `show`, `hide` and `restyle` over a notification queue; keep a hidden-id set beside the queue.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/NotificationsUI/NoticePresentationCenter.swift` | confirmed (1.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/NotificationsUI/CrawlPresenter.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/NotificationsUI/FullScreenPresenter.swift` | unverified |

## Design Decisions

**Decision**: A hide is remembered in memory and survives receive, restyle and reconcile until the notice leaves or is reshown.
**Rationale**: Otherwise the restyle a display override sends, or the next reconcile, would bring a hidden notice straight back; persisting it would outlive the notices it names.
**Approved**: 2026-12-06

**Decision**: `reshow` honours the notice's current style, including a `.hide` override.
**Rationale**: The parent design says reshow presents "with its current style"; to force a style, set an override first.
**Approved**: 2026-12-06
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

The commands only drive presenters, so separation of concerns passes. Tests are named above and written with the code. No command can fail; unknown ids are ignored explicitly.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.1 | 2026-12-09 | Mike Fullerton | Reduce Transparency: the crawl and full-screen notices stand on an opaque backdrop while the system asks (Phase 10). |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation (model-support Phase 3). |
