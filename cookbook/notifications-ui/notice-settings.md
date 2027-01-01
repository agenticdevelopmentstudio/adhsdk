---
id: 5fca8279-8029-45ed-99ea-a62885fdd574
title: "Notice Settings"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Where the notification styles live, and the pluggable backing store a host installs to keep them elsewhere (NoticeSettings.keys, install(backing:))."
platforms:
  - swift
  - macos
tags:
  - notifications
  - settings
  - storage
  - logic
depends-on: []
related:
  - 6363b5ff-f511-4e21-9ba7-6850787dba62
references: []
approved-by: ""
approved-date: ""
---

# Notice Settings
## Overview

`NoticeSettings` (adhsdk `NotificationsUI`) names where the notification styles live: `routingRules` (`notice_routing_rules`, a `NoticeRoutingRules`, default `.defaults`) and `toastStackOffsets` (`notice_toast_stack_offsets`, a `[String: NoticeStackOffset]` keyed by `NoticeProfile.Position.rawValue`, default empty). Every reader (`NoticeRulesControls`, `ToastStackWindow`, the style-set panels and a host's presentation center) reads them as ordinary `UserSetting`s.

This ingredient adds a pluggable backing store for those two keys. A host that owns the rules elsewhere (Rooster keeps them in its daemon) calls `NoticeSettings.install(backing:)` with a `SharedSettingsBackend`; the two keys are then served from a cache over that backend by a `RoutedSettingsStorageProvider` (described in `foundation/settings-storage`), and every other key stays where it was. A host that never calls it keeps reading and writing its own defaults, unchanged.

`NoticeStackOffset` moves to the headless `Notifications` package, so a daemon that stores the offsets can decode and validate them without linking AppKit; `NotificationsUI` imports it from there and declares no second copy of the name.
## Behavioral Requirements

### Keys

- **notice-settings-keys**: `NoticeSettings.keys` MUST be a `SharedSettingKeys` holding exactly the names `notice_routing_rules` and `notice_toast_stack_offsets`, taken from `routingRules.key` and `toastStackOffsets.key`.
- **notice-settings-keys-unchanged**: The two setting names and defaults MUST NOT change, so stored values keep loading.

### Installing a backing store

- **install-routes-keys**: `NoticeSettings.install(backing:)` MUST build a `RoutedSettingsStorageProvider` routing `NoticeSettings.keys` to the given backend, with the shared settings store's current provider as its fallback, and install it with `UserSettings.install(routedProvider:)`.
- **install-returns-provider**: `install(backing:)` MUST return the provider it installed and MUST NOT start it; the host calls `start()` and `stop()`.
- **install-keeps-readers**: After `install(backing:)`, `UserSetting`s constructed earlier (`routingRules`, `toastStackOffsets`) MUST read through the routed provider and MUST hear its changes, so a host's observer of `routingRules` fires when the backend changes (`routed-install-keeps-instance`).
- **install-other-keys-untouched**: A key outside `NoticeSettings.keys` MUST keep going to the fallback provider (`routed-unrouted-to-fallback`).
- **install-before-load**: Until the routed provider has loaded, the two keys MUST read the fallback's value, so a host whose backend is unreachable still shows its last rules (`routed-reads-before-load`).
- **install-seeds-backend**: The first load that succeeds MUST write to the backend each of the two keys it lacks but the fallback held when `install(backing:)` ran, and read it as loaded, so installing a backend never replaces the user's settings with the defaults. A key the backend holds MUST win, a seed that fails to write MUST be tried again at the next load, and once seeded a key MUST NOT be seeded again.

### Hosts that do not install

- **no-install-unchanged**: A host that never calls `install(backing:)` MUST read and write both keys through its existing provider exactly as before this ingredient.

### NoticeStackOffset

- **stack-offset-headless**: `NoticeStackOffset` (`dx`, `dy`, `zero`, `isZero`; `Codable`, `Equatable`, `Sendable`) MUST be declared in `Notifications` and nowhere else; `NotificationsUI` uses it by importing `Notifications` and MUST NOT redeclare the name, not even as a `typealias`. Its coding MUST NOT change.
## Appearance

Not applicable: this is a data contract, not a visual component.
## States

Not applicable: this is a data contract, not a visual component. The provider's loaded and not-loaded states are those of `RoutedSettingsStorageProvider` (`foundation/settings-storage`).
## Accessibility

Not applicable: this is a data contract, not a visual component.
## Conformance Test Vectors

The tests live in `NoticeSettingsBackingTests` under the NotificationsUI tests. The recipe is written before the code; each vector names the case it covers.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| notice-settings-001 | notice-settings-keys | Read `NoticeSettings.keys` | It holds `notice_routing_rules` and `notice_toast_stack_offsets` and nothing else. |
| notice-settings-002 | install-routes-keys, install-other-keys-untouched | Install over an in-memory backend; set `routingRules` and an unrelated key | The rules reach the backend, not the fallback; the unrelated key reaches the fallback only. |
| notice-settings-003 | install-keeps-readers | Install over a backend holding rules; start; change the rules in the backend | `NoticeSettings.routingRules` reads the backend's rules and an observer of it fires. |
| notice-settings-004 | install-before-load | Install over a backend whose load fails | `routingRules` reads the fallback's stored value. |
| notice-settings-005 | no-install-unchanged | No install; set `routingRules` | The value is in the plain provider under `notice_routing_rules`, as before. |
| notice-settings-006 | stack-offset-headless | Encode `NoticeStackOffset(dx: 3, dy: -4)` | `{"dx":3,"dy":-4}`, decoded back equal. |
| notice-settings-007 | install-seeds-backend | Local custom rules and offsets; install over an empty backend and start | Both read the local values and both are stored in the backend. |
| notice-settings-008 | install-seeds-backend | Local rules, backend rules; start, remove the rules, start again | The backend's rules are read; after the remove nothing is reseeded and the defaults are read. |
## Edge Cases

- **Installed twice**: a second `install(backing:)` wraps the first routed provider; the newest backend answers the two keys. A host installs once.
- **Backend unreachable**: reads fall back to the fallback provider's value until a load succeeds; a write updates the cache and is logged when the backend refuses it (`foundation/settings-storage`).
- **Backend holds an undecodable value**: the setting reads its default, as any `UserSetting` with an undecodable stored value does.
- **Error states of a dependency**: a backend error is the backend's; this ingredient adds no retry.
- **Offline or disconnected state**: same as backend unreachable.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `backend` | `any SharedSettingsBackend` | none | Where the two keys are kept once installed. |
| `NoticeSettings.routingRules` | `UserSetting<NoticeRoutingRules>` | `.defaults` | Every style set, override and global. |
| `NoticeSettings.toastStackOffsets` | `UserSetting<[String: NoticeStackOffset]>` | `[:]` | Drag offsets per toast-stack position. |
## Deep Linking

Not applicable: no URL or route.
## Localization

Not applicable: no user-facing string.
## Accessibility Options

Not applicable: this is a data contract, not a visual component.
## Feature Flags

Not applicable: installing a backing store is the host's choice, made in code.
## Analytics

Not applicable: no analytics event.
## Privacy

- **Data collected**: display preferences only (style sets, overrides, toast offsets).
- **Storage**: wherever the host's backend keeps them; without a backend, the host's defaults.
- **Transmission**: to the host's backend only.
- **Retention**: until changed.
## Logging

Not applicable beyond the routed provider's own log of a failed write (`foundation/settings-storage`).
## Platform Notes

- **SwiftUI / AppKit**: `NoticeSettings` is `@MainActor`, like `UserSettings`. The backend is any `SharedSettingsBackend`; Rooster's talks XPC to its daemon.
- **Compose**: a settings repository with a pluggable `DataStore`-like source for the two keys.
- **React/Web**: a settings store whose two keys are fetched from and saved to a server, cached locally.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/NotificationsUI/NoticeSettings.swift` | confirmed (1.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Notifications/NoticeStackOffset.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: Reuse `RoutedSettingsStorageProvider` and `SharedSettingsBackend` rather than add a notice-specific store protocol.
**Rationale**: The SDK already routes a key set to a backend with a cache, ordered writes, change echo suppression and a fallback; a second mechanism would duplicate it.
**Approved**: 2026-12-06

**Decision**: `NoticeStackOffset` moves to `Notifications`, with no `typealias` left behind.
**Rationale**: A daemon storing the offsets must validate them and links only the headless package. A `typealias` in `NotificationsUI` would declare the name a second time in a higher tier, which the repo's tier check refuses; no caller outside the SDK names the type, and `NotificationsUI` already imports `Notifications`.
**Approved**: 2026-12-06
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

Storage is a separate concern from presentation, so separation of concerns passes. The tests are named above and written with the code, so coverage is partial until they run. Every failure is the routed provider's logged or thrown error.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation (model-support Phase 3). |
