---
title: "Suite Helper Launching"
type: ingredient
language: en
license: MIT
summary: "The host launches a helper from its own bundle by URL, never by name or bundle id, starts no second copy of a running helper, and quits one helper or all of them without quitting itself."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - launch
  - process
  - logic
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
related: []
references: []
approved-by: ""
approved-date: ""
id: a1209a26-1502-41da-b5ef-0f5e30681b05
version: 2.0.0
status: review
created: 2026-12-14
modified: 2026-12-19
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Suite Helper Launching

## Overview

A suite's helpers are `.app` bundles inside the host: `<Host>.app/Contents/Helpers/<Name>.app`. The host finds them from the suite definition's helper names and launches each one by the URL of that embedded copy, so another copy with the same bundle id elsewhere on disk (a build folder, `/Applications`) is never the one started. A helper is its own app: its own process, a regular activation policy, its own Dock icon and Cmd-Tab entry. It also runs when launched directly with the host not running.

Running instances are matched by bundle URL (the process's `bundleURL` equal to the embedded copy's), never by name, so an unrelated process with the same name is never touched.
## Behavioral Requirements

**Finding**

- **helper-url**: A helper's URL MUST be `<host bundle>/Contents/Helpers/<Name>.app`, `<Name>` its name in the suite definition.
- **installed-helpers**: The installed helpers MUST be the definition's helpers whose bundle exists at their URL, in the definition's order; a named helper the bundle lacks MUST be left out, and an `.app` the definition does not name MUST be ignored.

**Launching**

- **launch-by-url**: Launching MUST open the helper's URL (`/usr/bin/open -g -n <URL>`, through Launch Services), never look an app up by bundle id or name.
- **launch-missing-fails**: Launching a helper whose bundle is absent MUST fail with an error naming the missing path and start nothing.
- **launch-no-second-copy**: Launching a helper that already runs from its URL (started by the host or directly) MUST start no second process and MUST answer the running pid.
- **launch-coalesce**: Two launch requests for the same helper made before the first finishes MUST start one process.
- **launch-quiet**: Launching MUST NOT activate the helper (`activates = false`); the helper comes forward only when the user brings it.
- **launch-environment**: Launching MUST give the helper the user session's standard environment plus the host's `APP_TEST_HOME` (when set) and nothing else of the host's environment (`open` run with an empty environment, `--env APP_TEST_HOME=<home>`).

**Quitting**

- **quit-one**: Quitting a helper MUST ask each process running from its URL to terminate and wait a bounded time for it to end; other helpers and the host MUST keep running.
- **quit-not-running**: Quitting a helper that is not running MUST end no process and MUST NOT fail.
- **quit-all**: Quitting the helpers together MUST quit every running helper and MUST NOT quit the host.
- **quit-all-asks-first**: Quitting the helpers together MUST ask every running helper to terminate, by pid, before waiting for any, then wait for all of them within one bounded time.
- **quit-refused-reported**: A helper still running when the wait ends MUST be reported as not quit, never assumed quit.
- **host-quit-leaves-helpers**: Quitting the host MUST NOT quit its helpers.
## Appearance

Not applicable: no visual surface.
## States

Not applicable: no visual surface.
## Accessibility

Not applicable: no visual surface.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| hl-001 | helper-url | host `/A/Host.app`, helper `Tool` | `/A/Host.app/Contents/Helpers/Tool.app` |
| hl-002 | installed-helpers | definition [A, B], bundle holds B only | [B] |
| hl-003 | launch-by-url | launch A | `/usr/bin/open -g -n <host>/Contents/Helpers/A.app` |
| hl-004 | launch-missing-fails | launch B, bundle lacks it | error naming `<host>/Contents/Helpers/B.app`, nothing opened |
| hl-005 | launch-no-second-copy | A already runs from its URL | no open; the running pid |
| hl-006 | launch-coalesce | two launches of A before the first finishes | one open |
| hl-007 | quit-one | A and B running; quit A | A ends, B and host run |
| hl-008 | quit-not-running | quit A, not running | nothing ended, no error |
| hl-009 | quit-all | A and B running | both end, host runs |
| hl-010 | quit-refused-reported | A ignores terminate | reported still running |
| hl-011 | quit-all-asks-first | A and B running; quit all | both asked to terminate before the wait; both end |
## Edge Cases

- Another copy of a helper with the same bundle id running from another path is not the suite's helper: it is neither reused nor quit.
- A helper that exits while a launch is in flight is launched again by the next request.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | required | Names the helpers. |
| `hostBundleURL` | URL | `Bundle.main.bundleURL` | The host whose `Contents/Helpers/` is searched. |
| `quitTimeout` | seconds | 5 | How long a quit waits for a helper to end. |
| `processes` | process control | NSWorkspace | Opens, lists and terminates; tests pass a fake. |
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

Subsystem: the app's bundle id | Category: `ApplicationSuiteHelperLauncher`

| Event | Level | Message |
|-------|-------|---------|
| Launched | info | `launched <name> pid <pid>` |
| Launch failed | error | `could not launch <name>: <error>` |
| Quit timed out | error | `<name> pid <pid> did not quit` |
## Platform Notes

- **AppKit / UIKit**: `macOS/Features/ApplicationSuite/` in AgenticDeveloperHubSDKMacOS: `ApplicationSuiteInstalledHelper`, `ApplicationSuiteHelperCatalog`, `ApplicationSuiteProcessControl` with `WorkspaceApplicationSuiteProcessControl`, `ApplicationSuiteHelperLauncher` and `ApplicationSuiteLaunchError`.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHelperLauncher.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHelperCatalog.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteInstalledHelper.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteProcessControl.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/WorkspaceApplicationSuiteProcessControl.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteLaunchError.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteQuitResult.swift` | confirmed (2.0.0) |

## Design Decisions

**Decision**: A launch opens a new instance from the helper's URL only after finding none running from that URL.
**Rationale**: Launch Services matches a running app by bundle id, so with another copy of the same id running elsewhere it would hand back that copy; checking by URL first and then asking for a new instance always starts the embedded copy and never a second one of it.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-19 | Mike Fullerton | Helpers open through /usr/bin/open with an empty environment: the session's environment plus APP_TEST_HOME only (application-suite 13.4) |
| 1.1.0 | 2026-12-16 | Mike Fullerton | Quitting all helpers asks every one first, then waits for all together (quit-all-asks-first). |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
