---
title: "Suite Data Area"
type: ingredient
language: en
license: MIT
summary: "The suite's shared data area: the App Group container, holding one folder and one SQLite file per app, following APP_TEST_HOME."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - storage
  - app-group
  - logic
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
related:
  - 5f805ebc-14f2-4123-b78c-e74cca6b1445
references: []
approved-by: ""
approved-date: ""
id: 473ccfe8-a6f1-4139-b669-6f55eb66c535
version: 1.1.0
status: review
created: 2026-12-14
modified: 2026-12-14
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Data Area

## Overview

The data area is where every app of a suite keeps its own data: the App Group container of the suite's group id, `<home>/Library/Group Containers/<group id>/`. Each app has its own folder in it named after the app, holding its one SQLite file named after the app (`<data area>/X/X.db`), and its own per-app settings. The shared preferences live in the same container, so a sandboxed suite and an unsandboxed one keep their data in the same place.

Under a scratch home (`APP_TEST_HOME=H`) the data area is `H/Library/Group Containers/<group id>/`, and nothing under the real home is touched.
## Behavioral Requirements

- **area-is-group-container**: The data area MUST be `<home>/Library/Group Containers/<group id>/` for the definition's App Group id.
- **area-real-home**: With `APP_TEST_HOME` unset or empty, `<home>` MUST be the signed-in user's real home directory (not a sandbox container's home).
- **area-test-home**: With `APP_TEST_HOME=H` (non-empty), `<home>` MUST be `H`.
- **area-sandbox-independent**: The resolved data area MUST be the same for a definition marked sandboxed and one marked unsandboxed with the same group id.
- **app-folder**: An app named `X` MUST have the folder `<data area>/X/`, its name made path-safe the way the app support folder's is.
- **app-database**: An app named `X` MUST open `<data area>/X/X.db`, creating the folder when absent and opening the existing file when present.
- **apps-share-area**: Two apps of one suite MUST resolve the identical data area and different folders and database files.
- **bundle-names-group**: A bundle whose Info.plist names the suite's App Group (`ApplicationSuiteAppGroupIdentifier`) MUST keep every folder of its own, its stores, caches and installed content among them, in `<data area>/<its name>/`, and MUST NOT create a folder in `Application Support`; a bundle that names no group keeps `Application Support/<its name>/`. One rule answers both the stores' location and the installed-content location.
## Appearance

Not applicable: this is a model and storage layer with no visual surface.
## States

Not applicable: no visual states. The runtime states are described under Behavioral Requirements.
## Accessibility

Not applicable: this is a model and storage layer with no visual surface.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| area-001 | area-test-home | `APP_TEST_HOME=/s`, group `G` | `/s/Library/Group Containers/G/` |
| area-002 | area-real-home | `APP_TEST_HOME` unset, real home `/Users/u` | `/Users/u/Library/Group Containers/G/` |
| area-003 | area-real-home | `APP_TEST_HOME=""` | the real home's path |
| area-004 | app-database | app `ADEmail` | `<area>/ADEmail/ADEmail.db` |
| area-005 | apps-share-area | apps `Host`, `Helper` | same area; `<area>/Host/`, `<area>/Helper/` |
| area-006 | area-sandbox-independent | sandboxed and unsandboxed definitions, group `G` | identical paths |
## Edge Cases

- A sandboxed process's `NSHomeDirectory()` is its container; the real home is read from the user database so the path does not change with sandboxing.
- Two processes opening one app's database at once: the file is created atomically (see the app database ingredient), so neither truncates the other's.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | none (required) | Supplies the App Group id. |
| `environment` | [string: string] | the process environment | Read for `APP_TEST_HOME`. |
| `realHome` | URL | the signed-in user's home | The home used when no scratch home is set; tests inject a scratch root. |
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

- **Storage**: Each app's database and per-app settings live in its own folder in the group container; the files are owner-only (the app database sets 0600).
## Logging

Not applicable: resolving paths logs nothing; opening a database reports through its error.
## Platform Notes

- **AppKit / UIKit**: `macOS/Features/ApplicationSuite/ApplicationSuiteDataArea.swift` in AgenticDeveloperHubSDKMacOS, over `AppStorageLocation` (folder names, `APP_TEST_HOME`) and `AppDatabase` (AgenticDeveloperHubSDKDatabase).
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDataArea.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The path is computed from the home and the group id rather than asked of `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`.
**Rationale**: The computed path is the same in a sandboxed and an unsandboxed process, follows a scratch home, and can be tested without the entitlement; it is the path the system uses for the group container.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.0 | 2026-12-14 | Mike Fullerton | A bundle naming the suite's App Group keeps every folder of its own in the data area (bundle-names-group) |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
