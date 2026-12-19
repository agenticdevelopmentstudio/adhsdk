---
title: "Suite App Types"
type: ingredient
language: en
license: MIT
summary: "The two starting types a suite's apps are built from: a helper type and a host type, each giving the app the suite definition, its data stores, the shared preferences, a settings window and a standard main menu."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - app-delegate
  - composition
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
  - 473ccfe8-a6f1-4139-b669-6f55eb66c535
  - 5f805ebc-14f2-4123-b78c-e74cca6b1445
  - a1209a26-1502-41da-b5ef-0f5e30681b05
  - 0b8ea850-a3e2-460d-a607-ea8e83138cf9
  - 1f11706a-08ae-4e99-8b7f-477655a687f1
related: []
references: []
approved-by: ""
approved-date: ""
id: 71e615fe-5ca0-4e30-acae-e574366acb83
version: 1.5.0
status: review
created: 2026-12-14
modified: 2026-12-19
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite App Types

## Overview

A suite's app is built from one starting type, given the suite definition and the app's name: a helper from the helper type, the host from the host type. The type opens the app's suite settings and installs them, opens its database in the data area, installs a standard main menu and a settings window, and sets the activation policy. An app adds its own windows and panels through the type's hooks.
## Behavioral Requirements

**Both types**

- **opens-suite-settings**: At launch the type MUST open the app's suite settings from the definition and the app's name and install them into the settings store, so a shared setting written by another app of the suite reaches it.
- **unknown-name-fails**: A name the definition does not hold MUST fail at launch with the definition's error, before anything is shown.
- **own-database**: The type MUST open the app's own database in the data area (`<area>/<App>/<App>.db`), distinct from every other app's.
- **definition-available**: The type MUST hand the app the definition and its own member (name and bundle id).
- **standard-main-menu**: The type MUST install the toolkit's standard main menu with the app's name, About, `Settings…` (⌘,) and Quit.
- **settings-window**: The type MUST give the app a settings window, opened by Settings…, built from the suite settings layout (`system/application-suite/suite-settings-layout`): System and Appearance with the listed panels, General first, then the app's own panels; Settings… is the suite's shared key command in every app.

**The helper type**

- **helper-regular**: A helper MUST run with the regular activation policy (a Dock app).
- **helper-no-status-item**: A helper MUST create no status item, and its General panel MUST hold no Dock switch, menu bar switch or icon chooser.

**The host type**

- **host-applications-menu**: The host MUST add the Applications menu (suite-applications-menu) to its main menu.
- **host-global-menu**: The host MUST take an optional global menu declaration and, declared, add the status item and the General group (suite-global-menu).
- **host-launcher**: The host MUST hand the app its helper launcher.
- **host-scripting-updates**: The host MUST answer the update scripting terms (`installs updates automatically`, `can check for updates`, `check for updates`) from the `AppUpdatesFeature` the app gives it; with none, the two properties MUST read false and the command MUST return a script error at once.
- **host-quits-helpers-before-update**: A host wired to an updater MUST quit every helper running from its bundle (by pid, through the launcher's quit of all helpers) before the updater installs an update, and a relaunching install MUST wait for that quit; a helper that is not running MUST NOT be asked, and a helper still running when the wait ends MUST be reported, the install then going on.
- **listed-panels-recipe**: The app types MUST build their listed panels other than General through the suite's one listed-panel recipe (`ApplicationSuiteListedPanels`), the same one an app joining through a membership uses.
## Appearance

Not applicable: no visual surface.
## States

Not applicable: no visual surface.
## Accessibility

The main menu's items carry the standard main menu's identifiers (`menu.app.settings`, `menu.app.quit`).
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| at-001 | unknown-name-fails | helper type, name `Nope` | launch fails with the definition's error |
| at-002 | own-database | helper `SampleHelper` under scratch home H | `H/Library/Group Containers/<group>/SampleHelper/SampleHelper.db` |
| at-003 | helper-no-status-item | helper launched | no status item |
| at-004 | standard-main-menu | helper launched | `menu.app.settings`, `menu.app.quit` present |
| at-005 | host-quits-helpers-before-update | host with helpers A (running) and B (not running); the updater announces an install | A asked to terminate by pid, B not asked, the relaunch waits for A to end |
| at-006 | host-quits-helpers-before-update | A ignores terminate | A reported still running after the wait; the install goes on |
## Edge Cases

- A helper launched with the host not running opens everything above from its own bundle; it never starts the host.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | required | The suite. |
| `name` | string | required | The app's name in the definition. |
| `settingsPanels` | hook | none | The app's own settings panels, filed under the heading each names (the app's name when none), after the listed ones. |
| `didLaunch` | hook | none | Called once the suite's parts are in place. |
| `daemonRegistration`, `daemonConnector`, `daemonAlertPresenter` | injected | the system's | How the daemon is registered, reached and prompted for (`system/application-suite/suite-daemon`); a test injects its own. |
| `registersDaemonUnderTestHome` | bool | false | Lets a test register the daemon under a scratch home. |
## Deep Linking

Not applicable.
## Localization

Titles are English literals in this phase; menu and settings titles are the strings named in Behavioral Requirements.
## Accessibility Options

Not applicable.
## Feature Flags

Not applicable.
## Analytics

Not applicable: nothing is collected.
## Privacy

- **Data collected**: None.
## Logging

Subsystem: the app's bundle id | Category: `ApplicationSuiteAppDelegate`

| Event | Level | Message |
|-------|-------|---------|
| Suite opened | info | `<name> opened its suite settings in <area>` |
| Open failed | error | `<name> could not open its suite settings: <error>` |
## Platform Notes

- **AppKit / UIKit**: `ApplicationSuiteAppDelegate`, `ApplicationSuiteHelperAppDelegate`, `ApplicationSuiteHostAppDelegate` in `macOS/Features/ApplicationSuite/`. The sample suite (`packages/apple/SampleSuite`) builds its host and helper from them.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteAppDelegate.swift` | confirmed (1.5.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHelperAppDelegate.swift` | confirmed (1.5.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHostAppDelegate.swift` | confirmed (1.5.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHostScripting.swift` | confirmed (1.5.0) |

## Design Decisions

**Decision**: The starting types are app delegates (`ApplicationSuiteHelperAppDelegate`, `ApplicationSuiteHostAppDelegate`, over `ApplicationSuiteAppDelegate`) that the app's `main.swift` builds and runs.
**Rationale**: An AppKit app starts from its delegate; one type per kind of member gives each app its parts with one line of composition.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.5.0 | 2026-12-19 | Mike Fullerton | The host answers the update scripting terms (application-suite 13.10) |
| 1.4.0 | 2026-12-16 | Mike Fullerton | The host quits its running helpers before an update installs (host-quits-helpers-before-update). |
| 1.3.0 | 2026-12-14 | Mike Fullerton | Application-suite phase 5: the Kitchen apps join the suite |
| 1.2.0 | 2026-12-14 | Mike Fullerton | Application suite phase 4: the daemon's injected registration, connector and prompt |
| 1.1.0 | 2026-12-14 | Mike Fullerton | Application suite phase 3: the settings window follows the suite settings layout |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
