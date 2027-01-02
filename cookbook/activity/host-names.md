---
title: "Host Names"
type: recipe
language: en
license: MIT
summary: "The names the host app gives the shared activity code: the app's, its daemon's and the daemon's log subsystem."
platforms:
  - swift
  - macos
  - ios
tags:
  - activity
  - host
  - daemon
  - logging
ingredients: []
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
id: ed89c48a-3a59-42e1-9594-8e6106dc9261
version: 1.0.0
status: draft
created: 2027-01-02
modified: 2027-01-02
author: Mike Fullerton
copyright: 2027 Mike Fullerton
---

# Host Names

## Overview

The activity code is shared: any app can embed it, and it runs in two of that app's processes, the app itself and its background daemon. Some of what it writes names those two programs: the notes under the tracking settings' rows, the advice after a permission request, and the daemon's log lines. Host Names is the one value that carries those names from the host into the activity code, so the shared code names no app of its own.

Use it wherever activity code writes a name that a person or a log filter reads. The host builds one value and passes the same one to every part listed below.

## Ingredients

This recipe composes three parts of the activity module. None of them has an ingredient of its own yet, so they are listed by type name.

| Name | rdid | Role | Required | Configuration |
|------|------|------|----------|---------------|
| `ActivityHostNames` | none yet | The value: the host's names | yes | `appName`, `daemonName`, `logSubsystem`, all three required |
| `TriggerRowPresenter` | none yet | Writes the settings notes and the permission advice | when the host shows the tracking settings | takes the value with each call that writes a name |
| `UsageCollector` | none yet | Logs a failed store operation | when the host captures usage | takes the value when it is built |

## Integration Requirements

- **one-host-value**: The activity module MUST offer one public value that carries the host app's name, its daemon's name and the daemon's log subsystem, and that a host can build from outside the module.
- **no-default-names**: The value MUST NOT have a default for any of its names: no default argument, no shared instance and no fallback. A part that takes the value MUST NOT default it either, so a host that leaves it out does not compile.
- **explanation-names-daemon**: The note under a row whose state is unknown, and the note under a row that is off but still running, MUST call the daemon by the given daemon name. The other rows' notes name no program.
- **granted-and-unavailable-name-daemon**: The advice after a granted request, and the advice when the daemon did not answer, MUST call the daemon by the given daemon name.
- **refused-names-app-entry**: The advice after a denied or undetermined request MUST tell the person to switch on the entry with the given app name, and MUST say that this entry covers the daemon.
- **never-send-to-daemon-entry**: No advice may tell the person to find or switch on the daemon's name in System Settings, because a daemon that ships inside the app bundle has no row there.
- **not-needed-names-nobody**: The advice for a permission nothing needs yet MUST name neither program.
- **log-under-host-subsystem**: The usage collector MUST log under the given log subsystem.
- **stderr-line-starts-with-daemon**: The line the usage collector writes to standard error for a failed store operation MUST start with the given daemon name and a colon, a failed migration at start included.
- **internal-labels-name-no-app**: A label that only the module sees, such as a dispatch queue's, MUST NOT hold an app's name. It is a constant of the module and is not taken from the host.

## Layout

```
host app process                       host daemon process
  ActivityHostNames                      ActivityHostNames
        |                                      |
        v                                      v
  TriggerRowPresenter                    UsageCollector
    explanation(for:names:)                init(names:...)
    advice(for:permission:names:)              |
        |                                      +--> os log, under logSubsystem
        v                                      +--> stderr, "<daemonName>: ..."
  text in the tracking settings
```

The host defines the value once, in code both of its processes compile, so the two cannot disagree.

## Shared State

| State | Source | Consumer | Direction | Mechanism |
|-------|--------|----------|-----------|-----------|
| app name | Host | `TriggerRowPresenter` | one-way | `ActivityHostNames.appName`, passed with the call |
| daemon name | Host | `TriggerRowPresenter`, `UsageCollector` | one-way | `ActivityHostNames.daemonName` |
| log subsystem | Host | `UsageCollector` | one-way | `ActivityHostNames.logSubsystem`, read once when the collector is built |

## Integration Test Vectors

Every vector uses the names `Acme`, `acmed` and `com.example.acmed` unless it says otherwise.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| host-names-001 | one-host-value | build the value from outside the module | the three names read back as given |
| host-names-002 | explanation-names-daemon | the note for an unknown row | contains `acmed` |
| host-names-003 | explanation-names-daemon | the note for an off-but-running row | contains `acmed` |
| host-names-004 | explanation-names-daemon | the notes for off, on, and on-but-blocked rows | no note, or a note with neither name |
| host-names-005 | granted-and-unavailable-name-daemon | advice for granted and for unavailable | contains `acmed` |
| host-names-006 | refused-names-app-entry | advice for denied and for undetermined | contains `switch on Acme` and `covers acmed` |
| host-names-007 | never-send-to-daemon-entry | advice for every result and permission | never `switch on acmed` or `find acmed` |
| host-names-008 | not-needed-names-nobody | advice for a permission not needed | contains neither name |
| host-names-009 | explanation-names-daemon, refused-names-app-entry | a second pair, `Globex` and `globexd` | the texts hold the second pair and not the first |
| host-names-010 | stderr-line-starts-with-daemon | a store operation fails while the collector runs | standard error gets a line starting `acmed: ` that names the operation |
| host-names-011 | stderr-line-starts-with-daemon | the migration at start fails | standard error gets `acmed: runMigrations failed: ...`, and start answers false |
| host-names-012 | log-under-host-subsystem | a store operation fails while the collector runs | the system log holds the entry under the given subsystem |

## Edge Cases

- **A name that is empty**: the value takes it as given and the texts read wrongly. The names are constants of the host, so a wrong one is a mistake in the host's code, and the value does not check for it.
- **The app and its daemon pass different values**: each process shows the names it was given. The module cannot see the other process, so the host keeps the value in code both compile.
- **The daemon is not inside the app bundle**: the advice after a refusal says the app's entry covers the daemon, which holds only for a daemon shipped inside the app. A host built another way needs different advice.

## Platform Notes

- **AppKit / UIKit**: `ActivityHostNames` is a `Sendable` struct that compiles for macOS and iOS. `UsageCollector` compiles for macOS only.
- **SwiftUI, Compose, React/Web, WinUI 3**: not applicable; the activity module is Swift code for Apple platforms.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Activity/Support/ActivityHostNames.swift` | confirmed (1.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/Activity/Context/Trigger/TriggerRowPresenter.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/Activity/Capture/UsageCollector.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/Activity/Context/Trigger/macOS/NetworkTrigger.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The value carries the daemon's log subsystem as a third name, next to the two names people read.
**Rationale**: A subsystem is a reverse-DNS identifier that the host's own daemon code already logs under. Building one from the daemon's name would put the collector's entries under a different subsystem from the rest of the daemon, and a filter on the daemon's subsystem would miss them.
**Approved**: pending

**Decision**: The presenter takes the value with each call instead of holding it.
**Rationale**: `TriggerRowPresenter` is a set of pure functions with no state. A parameter keeps them pure and shows at each call which functions write a name.
**Approved**: pending

**Decision**: The network trigger's queue label is a constant of the module.
**Rationale**: Only a debugger or a crash report shows it, where the module's name says more than the app's, and the trigger needs nothing else from the host.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-make-dependencies-visible ([adc.principle.explicit-over-implicit](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e114c41c-d203-454c-bc7c-cc128f6ebadd)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2027-01-02 | Mike Fullerton | Initial creation |
