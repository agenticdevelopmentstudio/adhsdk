---
title: "Suite Global Menu"
type: ingredient
language: en
license: MIT
summary: "A host's optional global menu bar menu: a status item with the Applications items, Settings and Quit, with Dock and menu bar switches (at least one stays on) and a menu bar icon chooser in General."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - menu-bar
  - status-item
  - settings
  - ui
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
  - 5f805ebc-14f2-4123-b78c-e74cca6b1445
  - 0b8ea850-a3e2-460d-a607-ea8e83138cf9
related: []
references: []
approved-by: ""
approved-date: ""
id: 1f11706a-08ae-4e99-8b7f-477655a687f1
version: 1.0.0
status: review
created: 2026-12-14
modified: 2026-12-14
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Global Menu

## Overview

A host declares the global menu, with the menu bar icons it offers, or does not. Declared, the host shows a status item and its General settings gain a `Dock and Menu Bar` group: `Show in Dock`, `Show in menu bar` and `Menu bar icon`, a row of buttons, one per declared icon, the chosen one bordered. Not declared, the host has no status item and none of that group.
## Behavioral Requirements

**The status item**

- **declared-shows-status-item**: A host that declares the global menu MUST create exactly one status item at launch while its menu bar switch is on.
- **undeclared-no-status-item**: A host that does not declare it MUST create no status item, at launch or later.
- **status-menu-order**: The status item's menu MUST hold, in order: an `Applications` section header; one item per installed helper with its icon; a separator; `Quit All Applications`; the host's own items, when it has any, between separators; a separator; `Settings…` (⌘,); a separator; `Quit <host name>` (⌘Q).
- **status-menu-actions**: The status menu's helper items and Quit All Applications MUST do what the Applications menu's do; Settings… MUST open the host's settings window and Quit MUST quit the host.
- **status-menu-identifiers**: The items' identifiers MUST be `status-item.applications.<slug>`, `status-item.quit-all-applications`, `status-item.settings` and `status-item.quit`.

**The switches**

- **switch-defaults**: With nothing stored, both switches MUST be on.
- **dock-switch**: The Dock switch on MUST make the host a regular app (Dock icon, Cmd-Tab entry); off MUST make it an accessory app (neither).
- **menu-bar-switch**: The menu bar switch on MUST show the status item; off MUST remove it.
- **at-least-one**: Turning one switch off while the other is off MUST turn the other on, silently (no alert), so no state has both off; turning one off while the other is on, or turning one on, MUST leave the other as it is.
- **apply-live**: Each change MUST apply at once in the running host, with no relaunch.
- **switches-kept**: Both values MUST be stored in the host's own (per-app) settings and applied at the next launch; a stored state with both off MUST be read as menu bar on.

**The icon chooser**

- **icon-row**: The chooser MUST show one button per declared icon, in declared order, each showing its icon's image.
- **icon-choose-live**: Clicking a button MUST choose its icon and the status item MUST show it at once.
- **icon-border**: The chosen icon's button MUST have a border and no other button one.
- **icon-default**: With no stored choice, or a stored choice no longer declared, the first declared icon MUST be chosen.
- **icon-kept**: The choice MUST be stored in the host's settings and restored at the next launch.
- **icon-dims**: With the menu bar switch off the chooser MUST be disabled and keep its choice.
- **icon-identifiers**: Each button's accessibility identifier MUST be `settings.general.menu-bar-icon.<icon id>` and its label the icon's name.

**Helpers**

- **helpers-none**: A helper MUST have no status item and its General none of these controls.
## Appearance

A `Dock and Menu Bar` settings group: two switch rows (`Show in Dock`, `Show in menu bar`), then a `Menu bar icon` row of buttons, each the icon over its name; the chosen button has a rounded accent-coloured border.
## States

| State | Dock icon | Status item | Chooser |
|-------|------|------|------|
| both on | shown | shown | enabled |
| Dock off | none | shown | enabled |
| menu bar off | shown | none | disabled, keeps its choice |
## Accessibility

Switches: identifiers `settings.general.show-in-dock` and `settings.general.show-in-menu-bar`, labelled by their row titles. Icon buttons: `settings.general.menu-bar-icon.<id>`, labelled with the icon's name. Status menu items as listed above.
## Conformance Test Vectors

| ID | Requirements | Input (dock, menu bar), action | Expected |
|----|-------------|-------|----------|
| gm-001 | switch-defaults | nothing stored | (on, on) |
| gm-002 | at-least-one | (on, on), Dock off | (off, on) |
| gm-003 | at-least-one | (on, on), menu bar off | (on, off) |
| gm-004 | at-least-one | (on, off), Dock off | (off, on) |
| gm-005 | at-least-one | (off, on), menu bar off | (on, off) |
| gm-006 | at-least-one | (off, on), Dock on | (on, on) |
| gm-007 | switches-kept | stored (off, off) | (off, on) |
| gm-008 | icon-default | stored `gone` | first icon |
## Edge Cases

- The rule is applied to the stored state at launch as well as to each click, so a hand-edited file can never leave the host unreachable.
- Turning the menu bar back on shows the icon still chosen.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `globalMenu` | global menu declaration or nil | nil | Declares the status item and its icons. |
| `icons` | [menu bar icon] | required, at least one | Each an id, a name, an image and whether it is a template. |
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

Subsystem: the app's bundle id | Category: `ApplicationSuiteHostPresentation`

| Event | Level | Message |
|-------|-------|---------|
| Applied | info | `dock <on/off> menu bar <on/off> icon <id>` |
## Platform Notes

- **AppKit / UIKit**: `ApplicationSuiteGlobalMenu`, `ApplicationSuiteMenuBarIcon`, `ApplicationSuiteDockAndMenuBarState` (the rule), `ApplicationSuiteHostPresentation` (applies it: activation policy, status item, image), `ApplicationSuiteStatusMenu`, `ApplicationSuiteDockAndMenuBarGroup` and `ApplicationSuiteMenuBarIconChooser` (the settings rows, in `GeneralSettingsPanelViewController`'s extra groups).
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteGlobalMenu.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteMenuBarIcon.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDockAndMenuBarState.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHostPresentation.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHostPresentationStore.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/UserSettingsHostPresentationStore.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteStatusItemHost.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/SystemApplicationSuiteStatusItemHost.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteStatusMenu.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteMenuBarIconChooser.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDockAndMenuBarGroup.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The switches and the icon are per-app settings of the host (`application_suite.shows_in_dock`, `application_suite.shows_in_menu_bar`, `application_suite.menu_bar_icon`).
**Rationale**: Only the host has a status item; the keys are outside the suite's shared key set, so they stay in the host's own folder.
**Approved**: pending

**Decision**: The Dock switch is applied with `NSApplication.setActivationPolicy` (`.regular` / `.accessory`).
**Rationale**: It is the platform's way to show or hide an app's Dock icon at run time with no relaunch.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
