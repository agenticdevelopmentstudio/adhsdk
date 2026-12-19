---
title: "Suite Settings"
type: ingredient
language: en
license: MIT
summary: "Settings declared shared or per-app for a suite: shared ones in the group's defaults suite, per-app ones in the app's folder, secure shared ones in the shared Keychain group, and another process's change seen through key-value observing."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - settings
  - app-group
  - keychain
  - logic
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
  - 473ccfe8-a6f1-4139-b669-6f55eb66c535
  - 6363b5ff-f511-4e21-9ba7-6850787dba62
related: []
references: []
approved-by: ""
approved-date: ""
id: 5f805ebc-14f2-4123-b78c-e74cca6b1445
version: 1.2.0
status: review
created: 2026-12-14
modified: 2026-12-19
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Settings

## Overview

Every setting of a suite's app is either shared (one value for the whole suite) or per-app (each app its own value). The declaration is a shared-settings key set: a key whose name is in it, or starts with one of its prefixes, is shared; every other key is per-app. The suite's set is the toolkit's shared set (the theme, the custom themes, the terminal's look, the AI provider registry and its `aiplugin.config.` values) plus every setting a Shared card shows (Suite Settings Layout): the appearance mode, text size, rounded corners, the ten spacing values, the selected AI provider configuration, the three secrets lock settings, the shared key command bindings and the hub account's session.

The suite settings are a settings storage provider pair a host installs into its settings store:

- **Shared** non-secure settings go to the suite's shared preferences: the group's defaults suite (`UserDefaults(suiteName: <group id>)`), or under a scratch home a preferences file in the scratch data area (`<H>/Library/Group Containers/<group id>/Library/Preferences/ApplicationSuiteSharedPreferences.plist`, never `<group id>.plist`: cfprefsd takes a path-named suite whose file is `<group id>.plist` for the group's own suite and, in a process entitled to the group, uses the real container's file).
- **Per-app** non-secure settings go to a preferences file inside the app's own folder of the data area (`<data area>/<App>/Preferences.plist`).
- **Secure shared** settings go to the Keychain, in the shared access group `com.agenticdevelopmentstudio.shared` (team-prefixed), filed under the suite's id; **secure per-app** settings go to the app's own secure provider.

Another process's change to a shared setting reaches a running app with no relaunch. Key-value observing of a defaults suite reports changes made by other processes, but not for a key whose name holds a dot (`theme.active_theme_id`), which KVO reads as a key path. So every shared write also writes a change stamp, a dot-free key, and each app observes the stamp: when it changes, the app re-reads its shared keys, and publishes the name of each whose value differs from what it last saw.
## Behavioral Requirements

**Declaring**

- **scope-by-key-set**: A key MUST be shared when the suite's shared key set contains it (by name or prefix) and per-app otherwise.
- **suite-key-set**: The suite's shared key set MUST be the toolkit's shared set plus every setting a Shared card shows: the appearance mode (`appearance_mode`), the text size (`text_size`), rounded corners (`prefer_rounded_corners`), the ten spacing values (`pane_spacing_*`, `pane_content_spacing_*`), the selected AI provider configuration (`aiplugin.selectedConfigurationId`), the three secrets lock settings (`secrets.lock.*`), the bindings of shared key commands (`shared_key_command_bindings`) and the hub account's session (`adh.api.token`, `adh.api.token.kind`, `adh.api.refresh`, secure).

**Storing**

- **shared-store**: A shared non-secure setting MUST be stored in the suite's shared preferences, so a value written by one app of the suite is read with the same value by another; a shared setting nobody wrote reads its default; overwriting and removing are seen the same way.
- **per-app-store**: A per-app non-secure setting MUST be stored in a preferences file inside the app's own folder of the data area, so another app of the suite does not see it, and the same key keeps each app's own value.
- **secure-shared-keychain**: A secure shared setting MUST be stored in the Keychain with the shared access group `com.agenticdevelopmentstudio.shared` (team-prefixed as the binary is entitled), under the suite's id as service, so another app of the suite reads it.
- **secure-never-plain**: A secure setting's value MUST NOT be written to the shared preferences or to any app's folder.
- **secure-per-app**: A secure per-app setting MUST go to the app's own secure provider.

**Seeing another process's change**

- **change-stamp**: Every shared write or removal MUST also write a new value to the change stamp, a dot-free key in the shared preferences.
- **observe-stamp**: Each app MUST observe the change stamp by key-value observing of the shared preferences, and on a change re-read the shared keys and publish each key whose value differs from its last snapshot; an unchanged key MUST NOT be published.
- **cross-process-latency**: A shared setting changed in one running process MUST be readable with its new value in another running process of the suite within 2 seconds, with no relaunch.

**Scratch homes**

- **test-home-preferences**: Under `APP_TEST_HOME` the shared preferences MUST be the scratch data area's preferences file, never the real group suite: a value written under a scratch home is absent from the real suite, and a value in the real suite is not read.
- **test-home-secure**: Under `APP_TEST_HOME` secure shared settings MUST NOT reach the real Keychain group; they are kept in memory for the process.
- **test-home-side-stores**: Under `APP_TEST_HOME`, installing the suite's settings MUST also move the flags kept outside them (the permission records, among them the keychain grants and the walkthrough flag, and the custom file-type list) to memory, so a scratch home's run writes nothing to the user's `UserDefaults.standard`.
## Appearance

Not applicable: this is a model and storage layer with no visual surface.
## States

Not applicable: no visual states. The runtime states are described under Behavioral Requirements.
## Accessibility

Not applicable: this is a model and storage layer with no visual surface.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| set-001 | scope-by-key-set | `theme.active_theme_id` | shared |
| set-002 | suite-key-set | `appearance_mode` | shared |
| set-003 | scope-by-key-set | `aiplugin.config.X.model` | shared |
| set-004 | scope-by-key-set | `editor.font_size` | per-app |
| set-005 | shared-store | A writes theme `dark`; B reads | `dark` |
| set-006 | per-app-store | A writes `editor.font_size` 14; B reads | default |
| set-007 | secure-shared-keychain | A writes secure shared key | Keychain item in group `<team>.com.agenticdevelopmentstudio.shared` |
| set-008 | cross-process-latency | host sets theme id; helper observes | new value within 2 s |
| set-009 | test-home-preferences | write under scratch home | real suite unchanged |
## Edge Cases

- A shared key whose name holds a dot is never observed directly; the change stamp carries every change.
- An app's own write comes back through the stamp; the snapshot diff makes it silent when the value is the one already seen.
- A removal is a change: the key is published and reads its default.
- A binary without the `keychain-access-groups` entitlement cannot write the shared group; the write fails and is logged rather than falling back to a per-app item.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | none (required) | The suite. |
| `appName` | string | none (required) | The app whose per-app folder holds its own settings. |
| `environment` | [string: string] | the process environment | Read for `APP_TEST_HOME`. |
| `sharedKeys` | shared-settings key set | the suite's set | Which keys are shared. |
| `realSharedDefaults` | defaults suite | `UserDefaults(suiteName: <group id>)` | The real group suite; never read under a scratch home. |
## Deep Linking

Not applicable: nothing here registers a URL scheme, route or link handler.
## Localization

Not applicable: no user-facing strings beyond error descriptions, which are developer-facing and English only.
## Accessibility Options

Not applicable: this is a model and storage layer with no visual surface.
## Feature Flags

Not applicable: nothing here reads a flag.
## Analytics

Not applicable: nothing here emits analytics events.
## Privacy

- **Storage**: Shared values in the group's defaults suite; per-app values in the app's folder; secrets only in the Keychain shared group or the app's own Keychain service.
- **Transmission**: None.
## Logging

Subsystem: the app's bundle id | Category: `ApplicationSuiteSettings`

| Event | Level | Message |
|-------|-------|---------|
| Secure write refused | error | `ApplicationSuiteSecureSettingsProvider: write of <key> failed` |
## Platform Notes

- **AppKit / UIKit**: `macOS/Features/ApplicationSuite/` in AgenticDeveloperHubSDKMacOS: `ApplicationSuiteSettingScope`, `ApplicationSuiteSharedPreferences` (the stamp and the KVO), `ApplicationSuiteSettingsProvider`, `ApplicationSuiteSecureSettingsProvider`, `InMemorySuiteSecretKeychain` and `ApplicationSuiteSettings` (the assembly an app installs into `UserSettings.shared`). The shared key set is `SharedSettingKeys.applicationSuite` in AgenticDeveloperHubSDKCore. The shared Keychain group is reached through `SharedGroupAIProviderKeychain` (AgenticDeveloperHubSDKAgents).
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteSettingScope.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteSharedPreferences.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteSettingsProvider.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteSecureSettingsProvider.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/InMemorySuiteSecretKeychain.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteSettings.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHubSession.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/HubAuth/Session/KeyValueSessionStore.swift` | confirmed (1.2.0) |

## Design Decisions

**Decision**: Cross-process changes are seen by key-value observing a dot-free change stamp key, then diffing the shared keys.
**Rationale**: Observing a key whose name holds a dot never fires (KVO reads it as a key path), and the shared keys' names already hold dots; the stamp keeps the observation on the defaults suite, as the contract's decision 15 says, without renaming any key.
**Approved**: pending

**Decision**: Under a scratch home the shared preferences are a defaults suite named by the absolute path of a file in the scratch data area.
**Rationale**: cfprefsd serves such a suite to every process and reports its changes to observers as it does for a group suite, so two processes under one scratch home see each other's changes, and nothing reaches the real group suite.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.0 | 2026-12-19 | Mike Fullerton | A scratch home keeps the permission records and file-type list in memory, off the standard domain (application-suite 13.5) |
| 1.1.0 | 2026-12-14 | Mike Fullerton | The suite's key set covers every setting a Shared card shows |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
