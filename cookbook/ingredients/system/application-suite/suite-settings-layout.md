---
title: "Suite Settings Layout"
type: ingredient
language: en
license: MIT
summary: "The settings window every app of a suite shows: System and Appearance lists in a fixed order, the app's own panels after them, and each panel's settings under a Shared card or a card titled with the app's name."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - settings
  - ui
depends-on:
  - 5f805ebc-14f2-4123-b78c-e74cca6b1445
related: []
references: []
approved-by: ""
approved-date: ""
id: d6e64a69-a937-4442-9c07-727bfdc083ca
version: 2.0.0
status: review
created: 2026-12-14
modified: 2026-12-19
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Settings Layout

## Overview

Every app of a suite shows one settings window laid out the same way: a **System** heading, then an **Appearance** heading, then the headings an app adds of its own. The listed panels are the suite's, in a fixed order, in every app built from the suite's starting type; an app's own panels follow them.

| Heading | Panels, in order |
|---|---|
| System | General, Accounts, AI Providers, Daemon (only when the suite has a daemon), Keyboard Shortcuts, Permissions, Secrets |
| Appearance | General, Spacing, Themes |

Inside a panel, settings are grouped by **scope** under card headings: a card titled `Shared` holds the settings that are one value across the suite (Suite Settings), and a card titled with the running app's name holds that app's own. A panel shows only the cards it has rows for.

| Panel | Shared card | App card |
|---|---|---|
| General | none | Launch at Login, Window Behavior (and the host's Dock and Menu Bar group) |
| Accounts | the hub account | none |
| AI Providers | the connections and the selected one's editor | none |
| Daemon | the daemon | none |
| Keyboard Shortcuts | commands the toolkit registers in every app (a shared section) | commands only this app registers |
| Permissions | permissions the permission-sharing record marks shared | the rest |
| Secrets | Private Words (count, Show Secrets Window…) and Locking | Testing Words (Debug builds) |
| Appearance › General | appearance mode, rounded corners, text size | none |
| Spacing | the ten spacing values | none |
| Themes | the theme list and editor | none |

The Daemon panel's contents (status, Runs, Restart or Start, Open Login Items Settings…) are `system/application-suite/suite-daemon`'s.
## Behavioral Requirements

**Sidebar**

- **system-list**: The System heading MUST come first and hold, in order, General, Accounts, AI Providers, Daemon, Keyboard Shortcuts, Permissions, Secrets.
- **daemon-conditional**: Daemon MUST be listed only when the suite's definition declares a daemon, and its absence MUST leave no row or gap.
- **appearance-list**: The Appearance heading MUST follow System and hold, in order, General, Spacing, Themes.
- **own-panels-after**: A panel an app adds under System or Appearance MUST come after that heading's listed panels; a panel the app files under a heading of its own MUST come after System and Appearance, under that heading as the app spells it, headings in the order the app gives.
- **same-title-kept**: An app panel titled like a listed panel MUST NOT replace or reorder the listed one.
- **one-layout**: The host and every helper MUST build their lists from the same layout, so their System and Appearance lists are identical.

**Cards**

- **shared-card-title**: A card of shared settings MUST be titled exactly `Shared`.
- **app-card-title**: A card of per-app settings MUST be titled with the running app's name from the suite definition.
- **no-empty-card**: A panel MUST NOT show a card it has no rows for.
- **shared-commands**: A key command section the toolkit registers in every app of the suite MUST be listed in the Shared card, its bindings kept in the shared preferences; every other section in the app card, its bindings in the app's own; no command in both.
- **permissions-follow-record**: The Permissions panel MUST put in the Shared card exactly the permissions the permission-sharing record marks shared, and every other permission it shows in the app card; a permission the record does not list is per-app. A record entry names a kind of permission, so Automation is shared whatever app it targets (Automation of iTerm, of Terminal, of any other).
- **menu-bar-group-gone**: Appearance › General in a suite app MUST NOT show the Menu Bar group; the host's icon chooser in General replaces it.
- **one-listed-recipe**: The listed panels MUST be built by one recipe, whether the app starts from the suite's app type or keeps a delegate of its own: General as the app's card (Startup and Window Behavior; a host adds its Dock and Menu Bar group, an app may add its own groups such as Tab Behavior), and every other listed panel split into the Shared card and the app's card.
- **membership**: An app that keeps a delegate of its own MUST be able to join its suite: open its suite settings before any setting is read, install the shared key commands, build its settings window in this layout, and bind its Settings… menu item to the shared command; a panel it adds after launch MUST be filed by the same layout.
## Appearance

- **Card heading**: a panel heading (`PanelView.addHeading`, the heading text role, primary text colour) over the group cards it heads; the scope is a heading, never a card nested in a card (one ground and cards, `docs/designs/settings-window.md`).
- **Order**: Shared card first, the app card after it.
- **Split panels** (Accounts, AI Providers, Themes): the heading sits above the panel's own list and detail, inset as a panel's content is.
## States

| State | Appearance change |
|-------|------------------|
| Suite with a daemon | Daemon row under System |
| Suite without a daemon | no Daemon row |
| Panel with only shared rows | Shared card alone |
| Panel with only per-app rows | app card alone |
| Debug build | Secrets shows the app card (Testing Words) |
| Release build | Secrets shows the Shared card alone |
## Accessibility

- A card heading carries the accessibility identifier `settings.card.shared` or `settings.card.app`, and its title as its label.
- Rows keep their own identifiers (`settings.secrets.lock.*`, `settings.general.*`).
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| lay-001 | system-list, daemon-conditional | suite with daemon | General, Accounts, AI Providers, Daemon, Keyboard Shortcuts, Permissions, Secrets |
| lay-002 | daemon-conditional | suite without daemon | General, Accounts, AI Providers, Keyboard Shortcuts, Permissions, Secrets |
| lay-003 | appearance-list | any | General, Spacing, Themes |
| lay-004 | own-panels-after | own panel Git under System | after Secrets |
| lay-005 | same-title-kept | own panel General under System | listed General first, own General after Secrets |
| lay-006 | app-card-title | helper ADNotes, General | one card titled ADNotes |
| lay-007 | shared-commands | toolkit section Settings, app section Window | Settings in Shared, Window in app card |
| lay-008 | permissions-follow-record | record marks none shared | no Shared card |
## Edge Cases

- An own panel with no heading is filed under a heading titled with the app's name, after every other heading.
- An own panel that names a section is a row of that section's topic under its heading, as in the toolkit's settings coordinator.
- A key command section installed after the panel was built is placed in its card when the registry announces it.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | none | Supplies the daemon and the app names. |
| `appName` | string | none | The app card's title. |
| `ownPanels` | panels | none | The app's own panels, each with its heading (and section). |
| `ownHeadingOrder` | [string] | [] | The order of the app's own headings. |
## Deep Linking

Not applicable: the layout registers no URL.
## Localization

The headings `System`, `Appearance` and the card title `Shared` are English only, as every settings title in the toolkit is.
## Accessibility Options

Not applicable: the card heading is a label and follows the theme's text roles.
## Feature Flags

Not applicable: nothing here reads a flag.
## Analytics

Not applicable: nothing here emits analytics events.
## Privacy

- **Data collected**: None.
- **Storage**: The settings themselves are Suite Settings'.
- **Transmission**: None.
## Logging

Not applicable: the layout logs nothing.
## Platform Notes

- **AppKit**: `macOS/Features/ApplicationSuite/ApplicationSuiteSettingsLayout.swift` (the order and the panels), `ApplicationSuiteCardPanel.swift` (a split panel under a card heading), `ApplicationSuitePermissionRecord.swift` (the permission-sharing record), `ApplicationSuitePermissionMeasurement.swift` (the non-prompting readings), `ApplicationSuiteKeyCommands.swift` (the shared Settings… command) and `ApplicationSuiteDaemonSettingsPanel.swift`; card headings, and reading the cards back off a panel's view, through `ComposableSettings.ScopeCard` (`SystemIntegration/ComposableSettingsWindow/Views/ScopeCard.swift`) and `PanelView.addCardHeading`; the panels that split by scope take the app's name (`GeneralSettingsPanelViewController`, `KeyCommandsSettingsPanelViewController`, `PermissionsSettingsPanelViewController`, `SecretsSettingsPanel`).
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteSettingsLayout.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteCardPanel.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonSettingsPanel.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuitePermissionRecord.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuitePermissionMeasurement.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteKeyCommands.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ComposableSettingsWindow/Views/ScopeCard.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteListedPanels.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteMembership.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/HubUI/macOS/ApplicationSuiteHubAccount.swift` | confirmed (2.0.0) |

## Design Decisions

**Decision**: A scope is a heading over the group cards, not a card holding cards.
**Rationale**: The settings window's one-ground-and-cards rule; the mockups (`shared-cards.html`, choice 1).
**Approved**: pending

**Decision**: Shared key commands are whole sections the toolkit marks shared (`KeyCommandSection.isShared`), their bindings in their own shared key.
**Rationale**: The per-app `keyCommandBindings` dictionary stays each app's, so an app's own command with the same id as another app's keeps its own binding.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-19 | Mike Fullerton | Automation of any target follows the record's Automation entry (application-suite 13.2) |
| 1.1.0 | 2026-12-14 | Mike Fullerton | One listed-panel recipe; apps with their own delegate join through a membership (one-listed-recipe, membership) |
| 1.0.2 | 2026-12-14 | Mike Fullerton | The Daemon panel's contents are suite-daemon's |
| 1.0.1 | 2026-12-14 | Mike Fullerton | Platform notes name the files as built |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
