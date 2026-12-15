---
title: "Suite Definition"
type: ingredient
language: en
license: MIT
summary: "One value describing an application suite: its host, helpers, optional daemon, App Group id and sandboxing, with the bundle id scheme and its validator."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - bundle-id
  - logic
depends-on: []
related:
  - 473ccfe8-a6f1-4139-b669-6f55eb66c535
  - 5f805ebc-14f2-4123-b78c-e74cca6b1445
references: []
approved-by: ""
approved-date: ""
id: 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
version: 1.3.0
status: review
created: 2026-12-14
modified: 2026-12-15
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Definition

## Overview

An application suite is a hosting app that embeds helper apps (`<Host>.app/Contents/Helpers/<Helper>.app`) and optionally a daemon. The suite definition is the one place a suite is described: the suite's id (which is the host's bundle id), the host, the helpers, the optional daemon, the App Group id the suite's apps share, and whether the suite is sandboxed. Every other part of the Application Suite feature (the data area, the settings, later the host and helper abstractions and the daemon) is built from a definition, never from names spelled again.

A member (the host, a helper or the daemon) is a name and the bundle id it is built with. Bundle ids follow one scheme: the host's id is the suite's id, and every helper's and the daemon's id is the host's id, a dot, and the member's name in lower case (ADEmail under `com.agenticdevelopmentstudio.adkitchen` is `com.agenticdevelopmentstudio.adkitchen.ademail`). A definition can be built from names alone, which applies the scheme, or from explicit members, which a validator checks against it.
## Behavioral Requirements

**Describing a suite**

- **names-every-part**: A definition MUST hold the suite's id, the host member, the helper members in order, an optional daemon member, the App Group id and a sandboxed flag, each readable back unchanged.
- **daemon-optional**: A definition MUST accept no daemon; the daemon is optional, never required and never forbidden.
- **helpers-may-be-empty**: A definition MUST accept zero helpers (a host-only suite).
- **build-from-names**: Building a definition from the host's name, the helper names and an optional daemon name MUST give each member the bundle id the scheme computes.

**The bundle id scheme**

- **host-id-is-suite-id**: The host's expected bundle id MUST be the suite's id.
- **member-id-scheme**: A helper's or the daemon's expected bundle id MUST be the host's id, a dot, and the member's name lower-cased in full (every letter, not only the first); a sandboxed suite's daemon's MUST instead be the App Group id, a dot and its name lower-cased, so its Mach service starts with the group.
- **daemon-mach-service**: The daemon's Mach service name MUST be its bundle id, and the suite's team MUST be read from the App Group id's prefix when that is a ten-character team id.

**Validation**

- **validate-host**: Validation MUST fail when the host's bundle id is not the suite's id, naming the host.
- **validate-helpers**: Validation MUST fail when a helper's bundle id is not its expected id, and the failure MUST name every such helper and no helper whose id is correct.
- **validate-daemon**: Validation MUST fail when the daemon's bundle id is not its expected id, naming the daemon.
- **validate-exact-match**: The comparison MUST be exact: an id that differs from the expected one only by letter case, or sits under another prefix, fails.
- **validate-passes**: A definition whose members all follow the scheme MUST validate without error, with or without a daemon, sandboxed or not.
- **from-info-plist**: A definition MUST be readable from an app's Info.plist (`ApplicationSuiteIdentifier`, `ApplicationSuiteHostName`, `ApplicationSuiteHelperNames` comma-separated in the suite's order, `ApplicationSuiteAppGroupIdentifier`), every member's bundle id given by the scheme; an Info.plist missing the id, the host name or the App Group MUST read as no suite.
- **daemon-from-info-plist**: In the same Info.plist, `ApplicationSuiteDaemonName` MUST name the daemon (absent or empty: no daemon, its bundle id given by the scheme) and `ApplicationSuiteDaemonRunMode` its default run mode (`at-login` or `while-apps-run`; absent or unknown: `while-apps-run`).
- **daemon-default-run-mode**: A definition MUST carry the daemon's default run mode, `while-apps-run` unless given.
- **enclosing-app**: Given an executable inside an app bundle, the definition MUST be readable from the nearest enclosing `.app`'s Info.plist; none, or one that names no suite, reads as no suite.
## Appearance

Not applicable: this is a model and storage layer with no visual surface.
## States

Not applicable: no visual states. The runtime states are described under Behavioral Requirements.
## Accessibility

Not applicable: this is a model and storage layer with no visual surface.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| def-001 | host-id-is-suite-id | suite `com.agenticdevelopmentstudio.adkitchen` | host id `com.agenticdevelopmentstudio.adkitchen` |
| def-002 | member-id-scheme | helper `ADEmail` | `com.agenticdevelopmentstudio.adkitchen.ademail` |
| def-003 | member-id-scheme | helper `ADWeb` | `com.agenticdevelopmentstudio.adkitchen.adweb` |
| def-004 | member-id-scheme | daemon `adhd` | `com.agenticdevelopmentstudio.adkitchen.adhd` |
| def-005 | validate-helpers | helper ADEmail with id `com.agenticdevelopmentstudio.ademail` | fails naming ADEmail |
| def-006 | validate-exact-match | helper ADEmail with id `com.agenticdevelopmentstudio.adkitchen.ADEmail` | fails naming ADEmail |
| def-007 | validate-helpers | helpers ADWeb (right), ADEmail (wrong) | fails naming ADEmail, not ADWeb |
| def-008 | validate-passes, daemon-optional | no daemon, every id by the scheme | valid |
| def-009 | validate-daemon | daemon `adhd` with id `com.example.adhd` | fails naming adhd |
## Edge Cases

- A helper name with mixed case (`ADEmail`) is lower-cased in full; the scheme never keeps a capital.
- An id that is right but for its case is wrong: bundle ids are compared exactly, as the system compares them.
- Today's sibling ids (`com.agenticdevelopmentstudio.ademail`) are under another prefix and fail validation.
- A host-only suite (no helpers, no daemon) is valid.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `id` | string | none (required) | The suite's id, which is the host's bundle id. |
| `host` | member | none (required) | The hosting app. |
| `helpers` | [member] | `[]` | The helper apps, in the order they are listed. |
| `daemon` | member? | `nil` | The optional daemon. |
| `appGroupID` | string | none (required) | The App Group id the suite's apps share (team-prefixed on macOS). |
| `isSandboxed` | bool | `false` | Whether the suite's apps are sandboxed. |
| `sharedKeychainGroup` | string | `com.agenticdevelopmentstudio.shared` | The Keychain access group (without team prefix) the suite's secure shared settings are kept in. |
| `daemonDefaultRunMode` | run mode | `while-apps-run` | The run mode used while none is stored (Info.plist `ApplicationSuiteDaemonRunMode`). |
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

- **Data collected**: None. A definition is static description.
## Logging

Not applicable: a definition logs nothing; validation reports through the error it throws.
## Platform Notes

- **AppKit / UIKit**: `macOS/Features/ApplicationSuite/ApplicationSuiteDefinition.swift` (`ApplicationSuiteDefinition`, `ApplicationSuiteDefinition.scheme(...)`, `validate()`), `ApplicationSuiteMember.swift` and `ApplicationSuiteDefinitionError.swift` in AgenticDeveloperHubSDKMacOS. Foundation only; it lives in the feature's folder because the contract fixes the feature there.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDefinition.swift` | confirmed (1.1.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteMember.swift` | confirmed (1.1.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDefinitionError.swift` | confirmed (1.1.0) |

## Design Decisions

**Decision**: A member carries an explicit bundle id, and validation checks it against the scheme, rather than computing the id and having nothing to check.
**Rationale**: The ids are spelled in each target's project settings; the definition is what the code reads, so the validator is how a mismatch between the two is caught.
**Approved**: pending

**Decision**: A validation failure lists every member that is wrong, not only the first.
**Rationale**: One build should show every mismatch.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.0 | 2026-12-15 | Mike Fullerton | Application suite phase 6: the daemon and its default run mode from Info.plist; the enclosing app's definition |
| 1.2.0 | 2026-12-14 | Mike Fullerton | A definition read from an app's Info.plist (from-info-plist) |
| 1.1.0 | 2026-12-14 | Mike Fullerton | Application suite phase 4: a sandboxed daemon's id from the App Group; the Mach service name and team |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
