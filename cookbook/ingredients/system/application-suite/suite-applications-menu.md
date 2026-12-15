---
title: "Suite Applications Menu"
type: ingredient
language: en
license: MIT
summary: "The host's Applications menu: one item per helper installed in its bundle, with the helper's display name and icon, each launching it, then Quit All Applications."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - menu
  - ui
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
  - a1209a26-1502-41da-b5ef-0f5e30681b05
related: []
references: []
approved-by: ""
approved-date: ""
id: 0b8ea850-a3e2-460d-a607-ea8e83138cf9
version: 1.0.0
status: review
created: 2026-12-14
modified: 2026-12-14
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Applications Menu

## Overview

The host's main menu has an Applications menu, between its app menu and Window (with the standard File, Edit and View before it). It lists the helpers installed in the host's bundle and a Quit All Applications item. The same items open the global menu bar menu (suite-global-menu).
## Behavioral Requirements

- **one-item-per-installed-helper**: The menu MUST hold one item per installed helper (suite-helper-launching's installed-helpers), in the definition's order; a helper the bundle lacks MUST have no item.
- **item-title-and-icon**: Each item's title MUST be the helper's display name (`CFBundleDisplayName`, else `CFBundleName`, else its name) and its image the helper's icon (the workspace icon of its URL) at 16 by 16 points.
- **item-launches**: Choosing an item MUST launch that helper by suite-helper-launching's launch, so an item for a running helper starts no second copy.
- **item-identifier**: Each item's accessibility identifier MUST be `menu.applications.<slug>`, the slug the helper's name lower-cased with each run of other characters than letters and digits a hyphen (`SampleHelper` is `samplehelper`, `ADCode` is `adcode`).
- **quit-all-item**: After the helper items and a separator the menu MUST hold `Quit All Applications`, identifier `menu.applications.quit-all-applications`, which quits the running helpers and not the host.
- **quit-all-enabled**: Quit All Applications MUST be enabled only while at least one helper runs; choosing it with none running does nothing.
- **no-helpers**: A host with no installed helper MUST still show the menu with only Quit All Applications (disabled).
## Appearance

A standard `NSMenu`: each helper item is its 16-point icon and name; a separator; Quit All Applications.
## States

| State | Quit All Applications |
|-------|------|
| a helper runs | enabled |
| none runs | disabled |
## Accessibility

Every item has the identifier named above; titles are the helpers' names, read by VoiceOver.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| am-001 | one-item-per-installed-helper | bundle holds SampleHelper | items [SampleHelper, —, Quit All Applications] |
| am-002 | item-identifier | `SampleHelper` | `menu.applications.samplehelper` |
| am-003 | item-identifier | `ADCode` | `menu.applications.adcode` |
| am-004 | quit-all-item | — | `menu.applications.quit-all-applications` |
| am-005 | no-helpers | empty `Contents/Helpers/` | [Quit All Applications], disabled |
## Edge Cases

- The menu is built at launch from the bundle; a helper added to the bundle while the host runs appears at its next launch.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `helpers` | installed helpers | the catalog's | The items. |
| `launcher` | helper launcher | required | What the items call. |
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

Not applicable: launching and quitting log in suite-helper-launching.
## Platform Notes

- **AppKit / UIKit**: `ApplicationSuiteApplicationsMenu` builds a `StandardMainMenu.Section` (titled Applications, identifier `applications`) from `MainMenuCommand`s, which now carry an optional image.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteApplicationsMenu.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The slug is the name lower-cased with runs of non-alphanumerics as hyphens, with no split at a case change.
**Rationale**: The contract's examples (`menu.applications.adcode`) and the bundle id scheme (the name lower-cased) agree; the toolkit's `AccessibilityID.slug` would split `SampleHelper` into `sample-helper`.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
