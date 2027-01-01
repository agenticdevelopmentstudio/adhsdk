---
id: 456bc5f5-b955-4844-906d-007506405d3d
title: "Automation Server Status"
type: ingredient
version: 1.1.1
status: review
language: en
created: 2026-11-14
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Observable main-actor model of the MCP automation endpoint: port, bearer token, registration flag, failure reason, endpoint URL and a one-sentence status line."
platforms:
  - swift
  - macos
tags:
  - mcp
  - automation
  - status-model
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Automation Server Status

## Overview

`AutomationServerStatus` is an `ObservableObject` that holds what the CLI settings panel shows about the host's MCP endpoint. Its doc comment gives the division of labor: it is "filled by the host's automation feature when it starts, read by the panel." The host writes five published values (`port`, `token`, `command`, `isRegistered`, `failureReason`); the model derives the endpoint `url` and a one-sentence status `line` from them. It starts and stops nothing, performs no registration, and owns no I/O.

## Behavioral Requirements

- **main-actor-isolation**: The type MUST be `@MainActor`, so every property read and write, and the `url` and `line` accessors, run on the main actor. The static `line(port:isRegistered:failureReason:)` is a pure function of its arguments and is not tied to an instance.
- **observable-object**: The type MUST be an `ObservableObject` whose five stored values are `@Published`, so a view can observe changes.
- **initial-values**: A new instance MUST have `port` nil, `token` nil, `command` nil, `isRegistered` false and `failureReason` nil. `init()` takes no arguments.
- **port-meaning**: `port` MUST hold adhd's port (the channel's fixed port) as a `UInt16` once the host's adhd connection answers, nil until then or when it failed. The model does not set or clear it; the host does.
- **token-meaning**: `token` MUST hold the bearer token the Coding Partner's MCP config carries (adhd's client token), or nil. The model does not generate, store or redact it.
- **command-meaning**: `command` MUST hold the line that registers the endpoint with Claude Code (`MCPRegistration.claudeCommand(channel:adhdPath:)`, or what `adhd mcp command` prints), or nil until it is known; it carries no token. The model does not build it; the host sets it, and the panel's Copy button copies it.
- **registered-meaning**: `isRegistered` MUST mean whether `~/.claude.json` lists adhd's entry for the host's channel at its address (`MCPRegistration.isRegistered(claudeConfig:channel:)`). The model does not read that file; the host sets the flag.
- **failure-reason-meaning**: `failureReason` MUST hold why adhd cannot be reached, when it cannot, or nil. The model does not clear it when `port` changes.
- **url-nil-without-port**: `url` MUST be nil when `port` is nil.
- **url-format**: When `port` is set, `url` MUST be `MCPRegistration.url(port:)`, `http://127.0.0.1:<port>/mcp`, so a port of 51477 gives `http://127.0.0.1:51477/mcp`.
- **url-ignores-failure**: `url` MUST depend on `port` alone; a set `failureReason` MUST NOT hide it.
- **line-failure-first**: The status sentence MUST be `Not reachable: <failureReason>` whenever `failureReason` is non-nil, regardless of `port` and `isRegistered`.
- **line-starting**: With `failureReason` nil and `port` nil, the sentence MUST be `Connecting to adhd.`
- **line-listening-registered**: With `failureReason` nil and `port` set, the sentence MUST be `adhd serves MCP at 127.0.0.1:<port>/mcp. Registered with Claude Code.` when `isRegistered` is true.
- **line-listening-unregistered**: With `failureReason` nil and `port` set, the sentence MUST be `adhd serves MCP at 127.0.0.1:<port>/mcp. Not registered with Claude Code.` when `isRegistered` is false.
- **line-port-unformatted**: The port in the sentence MUST be printed as a plain integer with no grouping separator.
- **line-instance-delegates-to-static**: The instance `line` MUST return `AutomationServerStatus.line(port:isRegistered:failureReason:)` for its current values.
- **line-static-for-publisher-values**: The static `line(port:isRegistered:failureReason:)` MUST be callable with explicit values. The reason is the source's comment: the panel renders from the value a `@Published` property publishes, which "arrive before the property itself changes", so the sentence cannot be read back off `self` there.
- **no-io**: The component MUST NOT read or write files, open a network connection, spawn a process or post a notification.
- **no-validation**: The component MUST NOT validate its values: it accepts any `UInt16` port including 0, any string token or reason, and any combination of the four values.

## Appearance

Not applicable — this is an observable status model for a settings panel, not a visual component. The panel that renders `line` is `CLISettingsPanelViewController`, a separate type.

## States

Not applicable — this is an observable status model, not a visual component. Its runtime states (starting, listening, failed) are derived from the values and appear in the status sentence, specified under Behavioral Requirements. The model has no state machine of its own and enforces no transitions.

## Accessibility

Not applicable — this is an observable status model, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| automation-status-001 | initial-values, line-starting | `AutomationServerStatus()` | `port` nil, `token` nil, `command` nil, `isRegistered` false, `failureReason` nil, `line` is `Connecting to adhd.`, `url` nil |
| automation-status-002 | line-listening-unregistered, line-port-unformatted | `port = 51477`, `isRegistered = false` | `line` is `adhd serves MCP at 127.0.0.1:51477/mcp. Not registered with Claude Code.` (`CLISettingsPanelTests.testStatusLineNamesThePortAndRegistration`) |
| automation-status-003 | line-listening-registered | Same instance, then `isRegistered = true` | `line` is `adhd serves MCP at 127.0.0.1:51477/mcp. Registered with Claude Code.` (same test) |
| automation-status-004 | line-failure-first | `failureReason = "adhd did not answer"` with `port` nil | `line` is `Not reachable: adhd did not answer` (`CLISettingsPanelTests.testFailureReasonIsTheStatusLine`) |
| automation-status-005 | line-failure-first | `port = 51477`, `isRegistered = true`, `failureReason = "x"` | `line` is `Not reachable: x` |
| automation-status-006 | url-format | `port = 51477` | `url` is `http://127.0.0.1:51477/mcp` |
| automation-status-007 | url-nil-without-port | `port = nil` | `url` is nil |
| automation-status-008 | line-static-for-publisher-values | `AutomationServerStatus.line(port: 8080, isRegistered: true, failureReason: nil)` | `adhd serves MCP at 127.0.0.1:8080/mcp. Registered with Claude Code.` |
| automation-status-009 | url-ignores-failure | `port = 51477`, `failureReason = "x"` | `url` is `http://127.0.0.1:51477/mcp` while `line` is `Not reachable: x` |
| automation-status-010 | no-validation, line-port-unformatted | `AutomationServerStatus.line(port: 0, isRegistered: false, failureReason: nil)` | `adhd serves MCP at 127.0.0.1:0/mcp. Not registered with Claude Code.` |
| automation-status-011 | observable-object | Subscribe to `objectWillChange`, then set `port = 1` | One change notification is received before the property reads back as 1 |

## Edge Cases

- **Nil values**: With every value nil or false the model reports `Starting.` and a nil `url`. MUST.
- **Boundary ports**: `UInt16` bounds the port to 0 through 65535. Port 0 is accepted and reported as listening on port 0, and 65535 formats as `65535`. MUST.
- **Failure with a port set**: A non-nil `failureReason` wins over a set `port` in `line` but not in `url`, so a stale port can leave `line` reporting failure while `url` still returns a URL. The host is responsible for clearing the port on failure. MUST.
- **Empty failure reason**: An empty string is still non-nil, so `line` is `Not running: ` with nothing after the colon-space. MUST.
- **Token handling**: A nil token is valid, and a token is never included in `line` or `url`. MUST.
- **Concurrent access**: The type is `@MainActor`, so the compiler keeps all access on the main actor; callers off the main actor must hop to it, and the static `line` function needs no isolation. MUST.
- **Value ordering**: `@Published` publishes the new value before the property changes, so an observer reading `self.line` inside the sink sees the old values; it must call the static `line` with the published value. MUST.
- **Error states, offline state and timeouts**: Not applicable — the component performs no I/O; failures are recorded by the host in `failureReason`.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `port` | `UInt16?` | `nil` | Port the endpoint is listening on. |
| `token` | `String?` | `nil` | Bearer token the Coding Partner's MCP config carries. |
| `command` | `String?` | `nil` | The line that registers the endpoint with Claude Code; the panel copies it. |
| `isRegistered` | `Bool` | `false` | Whether `~/.claude.json` lists this server at this address. |
| `failureReason` | `String?` | `nil` | Why the endpoint is not running. |

The component defines no environment variable and no settings key. It reads `MCPHTTPEndpoint.path` (`/mcp`) to build `url`, and is injected into the CLI settings panel and `PartnerCoordinator`.

## Deep Linking

Not applicable: the component defines no URL scheme or navigation route. The `url` it exposes is the loopback address of the MCP endpoint, not an app deep link.

## Localization

- **hardcoded-status-sentences**: The strings `Not running: `, `Starting.`, `Listening on port `, `Registered`, `Not registered` and ` with Claude Code.` are hardcoded English literals with no localization mechanism, and they are shown to the user in the settings panel. MUST (stated as an observed fact). The `failureReason` text is supplied by the host and embedded as given.

## Accessibility Options

Not applicable: the component presents no UI, so it responds to no Reduce Motion, Increase Contrast or Differentiate Without Color setting.

## Feature Flags

Not applicable: the component contains no feature-flag or settings-key reference.

## Analytics

Not applicable: the component contains no analytics or event-tracking call.

## Privacy

- **Data collected**: The model holds a bearer token for the MCP endpoint, a credential that lets a caller use the host's automation tools, plus a port and a free-text failure reason that may include a file path.
- **Storage**: In memory only, as a `@Published` `String?`. The model does not write the token to disk, Keychain or logs; where the token is persisted is up to the host feature that fills it.
- **Transmission**: None by the component. The token is made available to the Coding Partner's MCP config; the registration command the panel copies to the pasteboard is `command`, which carries no token (its `headersHelper` runs `adhd mcp headers`), and `url` is a `127.0.0.1` loopback URL.
- **Retention**: The token lives as long as the instance and is not cleared by the model. `line` and `url` never include the token, but the token property is readable by anything holding the instance.

## Logging

Not applicable: the component contains no logging call.

## Platform Notes

- **SwiftUI**: The source is `packages/apple/AgenticDeveloperHubSDK/macOS/Features/MCP/AutomationServerStatus.swift`. It is already an `ObservableObject`, so a SwiftUI view holds it as `@ObservedObject` or `@StateObject` and reads `line` and `url` directly; the static `line` is needed only for Combine sinks, which receive values before the property changes.
- **Compose**: Model it as a `ViewModel` exposing a `StateFlow<AutomationStatus>` data class of `port: Int?`, `token: String?`, `command: String?`, `isRegistered: Boolean`, `failureReason: String?`. Compute `line` and `url` as pure functions of the data class, so the Swift pre-change publication problem does not arise (a collected value is always the new one). Update the flow from the main dispatcher. Validate port range 0 to 65535 yourself, as Swift gets it from `UInt16`.
- **React/Web**: Hold the four values in a store (a React context, Zustand or `useReducer` state) and derive `line` and `url` with pure selector functions of the state. Rendering from the new state removes the need for a separate static helper. A web port has no `~/.claude.json`; `isRegistered` would come from a service call.
- **AppKit / UIKit**: The reference is `macOS/Features/MCP/AutomationServerStatus.swift`, `@MainActor public final class` conforming to `ObservableObject` with `Foundation` and `Combine`. `CLISettingsPanelViewController` (the CLI settings panel) subscribes to the published values with `Publishers.CombineLatest4` and calls `AutomationServerStatus.line(port:isRegistered:failureReason:)` with the received values because of the willSet-time publication noted in the source. The tests are in `Tests/AgenticDeveloperHubSDKMacOSTests/MCP/CLISettingsPanelTests.swift`.
- **WinUI 3**: Implement a class that implements `INotifyPropertyChanged` with `Port` (`ushort?`), `Token`, `IsRegistered`, `FailureReason`, and computed `Url` and `Line` properties. Raise `PropertyChanged` for `Url` and `Line` whenever one of the four inputs changes. Unlike Swift's `@Published`, `PropertyChanged` fires after the field is set, so `Line` can be read off the instance and the static helper is not needed (keep it for parity if tests call it). Update from the UI thread via `DispatcherQueue.TryEnqueue` to mirror `@MainActor`, and bind in XAML with `{x:Bind ViewModel.Line, Mode=OneWay}` to a `TextBlock`. Build the URL with `$"http://127.0.0.1:{Port}{McpHttpEndpoint.Path}"`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/MCP/AutomationServerStatus.swift` | confirmed (1.0.0) |
| apple | (planned) | planned |
| web | (planned) | planned |
| android | (planned) | planned |
| windows | (planned) | planned |

## Design Decisions

**Decision**: The status sentence is available as a static function of explicit values as well as an instance property.
**Rationale**: The source comment explains that the panel renders from the value a `@Published` property publishes, and that value arrives before the property itself changes, so an observer reading `self` would see stale values. The static function lets the observer compute the sentence from the published value. A port whose change event fires after the set does not need the split.
**Approved**: pending

**Decision**: `failureReason` takes precedence over every other value in the status sentence, but `url` ignores it.
**Rationale**: The sentence has to say the endpoint is not running when it failed, whatever a stale port says. `url` is defined only by `port`; the host is expected to leave `port` nil on failure, per the `port` comment "nil until started, or when it failed".
**Approved**: pending

**Decision**: The model holds values and derives text; it does not start the endpoint, read the Claude Code config or validate anything.
**Rationale**: Per the doc comment the host's automation feature fills it and the panel reads it. Keeping it passive lets the panel be tested with any combination of values, as `CLISettingsPanelTests` does.
**Approved**: pending

**Decision**: The model is `@MainActor` and publishes the bearer token as a plain `String?`.
**Rationale**: The panel is main-thread UI, so isolating the model there avoids locking. The token is published only for the Coding Partner's MCP config, and the registration command is published ready-made as `command`, so the panel copies text that holds no token; the model adds no protection for it, so where it is persisted and who can read it is decided by the host feature and the instance's holders.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | security |

The model keeps state apart from the host feature that fills it and the panel that renders it, which satisfies separation of concerns. Two panel tests cover the `line` sentence for the listening, registered and failure cases; no test asserts `url`, the starting sentence or the failure-over-port precedence, so coverage is partial. The user-visible sentences are hardcoded English, so the string check fails. The bearer token is held in memory as a plain `String?` and the model does not decide its persistence, so secure storage is partial.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-11-23 | Mike Fullerton | Apps suite Phase 4: a published command, the registration line the panel copies, which carries no token. |
| 1.0.1 | 2026-11-18 | Mike Fullerton | The panel that reads it is now the CLI settings panel (`CLISettingsPanelViewController`); the Automation panel is gone, its browser switches moved to the browser's Agent Privacy group. |
| 1.0.0 | 2026-11-14 | Mike Fullerton | Initial creation |
