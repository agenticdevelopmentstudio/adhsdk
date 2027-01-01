---
id: 86788f50-7b85-4659-b7df-8c560e082f76
title: "Agent Tool"
type: ingredient
version: 1.2.1
status: review
language: en
created: 2026-11-25
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The JSON-in, JSON-out tool contract a host offers its agents, its call and result types, and a client that loads a remote host's tools and runs each one over a handler transport."
platforms:
  - swift
  - macos
tags:
  - agents
  - tools
  - json-schema
  - mcp
depends-on: []
related:
  - dac3e46e-2eeb-4ebd-b88d-4e4999870db7
references: []
approved-by: ""
approved-date: ""
---

# Agent Tool

## Overview

An agent tool is one capability a host offers its agents and, through the MCP bridge, other clients: a function that takes a JSON object of arguments and returns a JSON result, described by a name, a description and a JSON Schema. This ingredient covers the contract in `AgentTool.swift` (the `AgentTool` protocol, `ToolPermission`, `ToolCallContext`, `ToolInvocation`, `ToolOutcome`, `AgentToolError`) and `RemoteAgentTools.swift`, a client that loads the tools of a host in another process over the host's handlers (`GET tools`, `POST tools/<name>`) and wraps each one as a local `AgentTool` whose `run` executes remotely. The transport (HTTP to a daemon, XPC, or an in-process handler set for tests) is supplied by the caller. The host side (`AgentHandlers`, `AgentHost`, `AgentToolSource`, and the MCP bridge, described in [Host MCP Server](cookbook:dac3e46e-2eeb-4ebd-b88d-4e4999870db7)) is outside this ingredient; this ingredient states what the client sends and expects from it.

## Behavioral Requirements

### The tool contract

- **tool-identity**: An `AgentTool` MUST expose `name` and `description` as strings.
- **tool-schema**: An `AgentTool` MUST expose `inputSchemaJSON`, the JSON Schema of its arguments, as a JSON string.
- **tool-reason-convention**: An `AgentTool` that is mutating SHOULD require a `reason` string in its schema; the host records it in its activity entry. This is a documented convention on implementers: neither the protocol nor `RemoteAgentTool` validates it.
- **tool-permission-default**: An `AgentTool` MUST expose `permissionDefault` as a `ToolPermission`, the documented default permission of the tool. The effective permission of a tool is the permission set's override for it, else this default (the resolution is specified in `ai/agents/agent-host`).
- **tool-permission-values**: `ToolPermission` MUST have exactly three cases with the raw string values `auto`, `ask` and `never`, and MUST be `Codable` and `Sendable`.
- **tool-permission-decode-strict**: Decoding a `ToolPermission` from a string outside `auto`, `ask` and `never` MUST fail with a decoding error; a value is never coerced to another case on decode.
- **tool-permission-enforcement**: Neither `AgentTool` nor `RemoteAgentTools` blocks a run on the basis of `ToolPermission`: `run` MUST execute regardless of `permissionDefault`, and a conforming tool MUST NOT assume the type stops a call. Enforcement belongs to the host's gate (`ai/agents/agent-host`), which refuses, asks or runs a call before it reaches `run`.
- **tool-mutating-flag**: An `AgentTool` MUST expose `isMutating`, which states whether running it changes state.
- **tool-mutating-report**: A mutating tool's run is reported by the host as an `ActivityEntry` and returns its undo as `ToolOutcome.inverse`; an implementation of a mutating tool SHOULD return an `inverse` that restores what the run changed.
- **tool-no-change-report**: A mutating tool whose run changed nothing MUST return `ToolOutcome.changed == false`; the host does not log such a run, so it leaves no activity entry and no undo.
- **tool-inverse-hidden-tool**: The `inverse` of a mutating tool MAY name a hidden undo tool, one the host holds in its `undoTools` and never offers to a model, over MCP or in the tool list; this ingredient defines no such tool and treats the inverse as an ordinary `ToolInvocation`.
- **tool-inverse-errors-classified**: A tool, including a hidden undo tool, whose failure is that its target is gone or has moved on SHOULD throw an error that conforms to `ClassifiedToolError`, so the host's undo can tell the two apart.
- **tool-run**: An `AgentTool` MUST implement `run(argumentsJSON:context:)` as `async throws`, taking the arguments as a JSON string and a `ToolCallContext`, and returning a `ToolOutcome`.
- **tool-sendable**: `AgentTool` MUST refine `Sendable` so a tool can be shared across concurrent turns.

### Data shapes

- **context-shape**: `ToolCallContext` MUST carry `caller` (a string such as `agent`, `external` or a CLI name), an optional `agentId` and an optional `sessionId` (a `UUID`), and MUST be `Sendable` and `Equatable`.
- **context-defaults**: `ToolCallContext.init(caller:agentId:sessionId:)` MUST default `agentId` and `sessionId` to nil.
- **invocation-shape**: `ToolInvocation` MUST carry `tool` (the tool name) and `argumentsJSON` (a JSON string), and MUST be `Codable`, `Sendable` and `Equatable`.
- **outcome-shape**: `ToolOutcome` MUST carry `resultJSON` (what the model sees), `summary` (one human line, for narration), an optional `inverse` (a `ToolInvocation`) and `changed` (a `Bool`), and MUST be `Codable`, `Sendable` and `Equatable`.
- **outcome-inverse-default**: `ToolOutcome.init(resultJSON:summary:inverse:changed:)` MUST default `inverse` to nil.
- **outcome-changed-default**: `ToolOutcome.init(resultJSON:summary:inverse:changed:)` MUST default `changed` to true.
- **outcome-changed-decode**: Decoding a `ToolOutcome` whose JSON has no `changed` key MUST yield `changed == true`; every other key keeps its existing decoding.
- **outcome-changed-encode**: Encoding a `ToolOutcome` MUST round-trip `changed`, so `changed: false` decodes as false.
- **inverse-persistence**: `ToolOutcome.inverse` MUST be a `Codable` value, and the code in this ingredient MUST NOT store or replay it; the host that wants undo MUST persist it (in its activity log) and run it later through its own tools, as `ai/agents/agent-host` specifies.

### Errors

- **tool-error-cases**: `AgentToolError` MUST have five cases, `unknownTool(String)`, `invalidArguments(tool:)`, `refused(tool:)`, `denied(tool:)` and `approvalTimedOut(tool:)`, each meaning a call could not be run at all, as distinct from a tool that ran and threw. `invalidArguments(tool:)` MUST describe itself as `The arguments for '<tool>' are not a JSON object`.
- **tool-error-gate-cases**: `refused(tool:)`, `denied(tool:)` and `approvalTimedOut(tool:)` are raised by the host's gate, never by a tool or by `RemoteAgentTools`: `refused` when the effective permission is `never`, `denied` when the approver declined, and `approvalTimedOut` when no answer came in time. Each MUST carry the tool name.
- **tool-error-gate-messages**: `refused(tool:)` MUST describe itself as `refused: <tool> is set to never`, `denied(tool:)` as `denied: the request to run <tool> was denied`, and `approvalTimedOut(tool:)` as `approval timed out: no answer to the request to run <tool>`.
- **tool-failure-kind**: There MUST be a `public enum ToolFailureKind` with exactly the cases `notFound` and `conflict`.
- **tool-classified-error**: There MUST be a `public protocol ClassifiedToolError: Error` with `var toolFailureKind: ToolFailureKind { get }`. A tool error that conforms tells the host's undo whether the target was gone (`notFound`) or had moved on (`conflict`); the host maps them to `ActivityError.targetNotFound` and `ActivityError.conflict`. An error that does not conform is unclassified, and this ingredient attaches no meaning to it.
- **tool-error-unknown-message**: `AgentToolError.unknownTool(name)` MUST describe itself as `Unknown tool '<name>'`.
- **tool-throw-passthrough**: A tool that runs and fails MUST signal it by throwing from `run`; the contract defines no result-level error field on `ToolOutcome`.

### Remote client: RemoteAgentTools

- **remote-init**: `RemoteAgentTools` MUST be created with a `caller` string, defaulting to `AgentHandlers.defaultToolCaller` (the string `external`), and a `Transport`, an `@Sendable` async throwing closure from `HandlerRequest` to `HandlerResponse`.
- **remote-transport-paths**: The transport MUST receive paths relative to the host's agent mount, for example the single segment `tools`.
- **remote-load-request**: `load()` MUST send one `GET` with path `["tools"]`.
- **remote-load-order**: `load()` MUST return the tools in the order the host listed them.
- **remote-load-fields**: For each element of the reply array, `load()` MUST read `name`, `description`, `input_schema`, `permission` and `mutating`.
- **remote-name-required**: `load()` MUST throw `RemoteAgentToolError.malformedReply("A tool has no name")` when an element's `name` is missing, not a string, or empty.
- **remote-description-default**: `load()` MUST use an empty string when `description` is missing or not a string.
- **remote-schema-encoding**: `load()` MUST re-encode `input_schema` as JSON with sorted keys into `inputSchemaJSON`, and MUST use an empty object when `input_schema` is missing.
- **remote-schema-fallback**: `load()` MUST use `{}` for `inputSchemaJSON` if the re-encoded bytes are not valid UTF-8.
- **remote-permission-default**: `load()` MUST map `permission` through `ToolPermission(rawValue:)` and MUST fall back to `auto` when it is missing or not one of `auto`, `ask`, `never`.
- **remote-mutating-default**: `load()` MUST use `false` for `isMutating` when `mutating` is missing or not a boolean.
- **remote-array-required**: `load()` MUST throw `RemoteAgentToolError.malformedReply("Expected a JSON array of tools")` when the 2xx reply body is JSON but not an array of objects, and MUST throw the same error, rather than skip the element, when the array mixes objects with other values.
- **remote-run-request**: A loaded tool's `run` MUST send one `POST` with path `["tools", <name>]` and a JSON body of `{"arguments": <object>, "caller": <caller>}`.
- **remote-caller-replaced**: A loaded tool's `run` MUST send the `RemoteAgentTools` caller and MUST ignore `context.caller`, `context.agentId` and `context.sessionId`, "since the host sees this process as one caller".
- **remote-cancellation**: `run` MUST NOT check for task cancellation itself, before or after it sends the request; cancellation is honoured only if the transport throws, and that error MUST propagate unchanged (`remote-transport-errors`).
- **remote-arguments-parse**: A loaded tool's `run` MUST parse `argumentsJSON` into a JSON object and send it as `arguments`.
- **remote-arguments-fallback**: A loaded tool's `run` MUST send `{}` as `arguments` when `argumentsJSON` is empty or only whitespace, and MUST throw `AgentToolError.invalidArguments(tool:)` without sending anything when it is anything else that is not a JSON object (invalid JSON, an array, a string or a number).
- **remote-run-result**: A loaded tool's `run` MUST decode a 2xx reply body as a `ToolOutcome` and return it, including `inverse` when present.
- **remote-reply-must-be-json**: Both `load()` and `run` MUST throw `RemoteAgentToolError.malformedReply("Expected JSON, got an event stream")` when the transport answers with an event stream rather than a JSON reply.
- **remote-status-failure**: Both `load()` and `run` MUST throw `RemoteAgentToolError.failed(status:message:)` for a JSON reply whose status is outside 200 to 299, with `message` taken from the decoded `HandlerError` body's `message`, else the body as UTF-8 text, else an empty string.
- **tool-describe**: `AgentTool` MUST offer `describe(arguments:) -> String`, a one-line label for a call shown in an activity row. Its default MUST be `AgentTool.defaultDescription(tool:argumentsJSON:)`: the tool's name followed by the arguments in parentheses as `key: value`, keys sorted, each value as compact JSON with sorted keys and unescaped slashes, a value longer than `describedValueLimit` (40) characters cut to that many and followed by `…`; arguments that are not a JSON object yield the bare name. A tool MAY override it.
- **remote-status-meaning**: A `failed` status of 404 means the host does not know the tool and 422 means the tool ran and threw (as the host's handler defines them); this code passes both through unchanged, with no retry.
- **remote-error-description**: `RemoteAgentToolError.failed` and `.malformedReply` MUST both use their message string as `errorDescription`.
- **remote-transport-errors**: An error thrown by the transport MUST propagate out of `load()` and `run` unchanged.
- **remote-concurrency**: `RemoteAgentTools` and `RemoteAgentTool` MUST be `Sendable` structs holding no mutable state, and MUST NOT take a lock or serialise calls, so concurrent `load()` or `run` calls are independent transport calls.

## Appearance

Not applicable — this is a tool contract and a transport client, not a visual component.

## States

Not applicable — this is a tool contract and a transport client, not a visual component. `RemoteAgentTools` and the loaded tools hold only immutable configuration (the caller and the transport) and have no runtime state machine.

## Accessibility

Not applicable — this is a tool contract and a transport client, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-tool-001 | remote-load-request, remote-load-order, remote-load-fields, remote-permission-default, remote-mutating-default, remote-schema-encoding | `RemoteAgentTools(caller: "mcp")` over the in-process handlers of a host holding `echo`, `bump`, `broken`; `load()` (test `loads`), capturing the requests | The one request is `GET` with path `["tools"]`; names are `["echo", "bump", "broken"]`; `bump.isMutating` is true, `bump.permissionDefault` is `ask`, and its `inputSchemaJSON` parses to an object whose `required` is `["reason"]` |
| agent-tool-002 | remote-run-request, remote-caller-replaced, remote-arguments-parse, remote-run-result | Loaded with caller `bridge`; `echo.run(argumentsJSON: {"text":"x"}, context: ToolCallContext(caller: "ignored"))` (test `runs`) | `resultJSON` contains `"caller":"bridge"` and `"text":"x"`; `summary` is `Echoed`; the one request is `POST` with path `["tools", "echo"]` and a body that decodes to `{"arguments": {"text": "x"}, "caller": "bridge"}` |
| agent-tool-003 | remote-status-failure, remote-status-meaning, remote-error-description | `broken.run(argumentsJSON: "{}", ...)` against a host whose tool throws "The tool broke" (test `failure`) | Throws `RemoteAgentToolError.failed(status: 422, message: "The tool broke")` |
| agent-tool-004 | remote-status-failure, remote-transport-paths | Transport answers every request with an error reply of status 500, message `Down`; `load()` (test `listFails`), capturing the request | The request is `GET` with path `["tools"]`; throws `RemoteAgentToolError.failed(status: 500, message: "Down")` |
| agent-tool-005 | remote-array-required | Transport answers 200 with body `{}`; `load()` (test `malformed`) | Throws `RemoteAgentToolError.malformedReply("Expected a JSON array of tools")` |
| agent-tool-006 | remote-name-required | Transport answers 200 with `[{"description":"x"}]`; `load()` | Throws `malformedReply("A tool has no name")` |
| agent-tool-007 | remote-name-required | Transport answers 200 with `[{"name":""}]`; `load()` | Throws `malformedReply("A tool has no name")` |
| agent-tool-008 | remote-permission-default, remote-mutating-default, remote-description-default, remote-schema-encoding | Transport answers 200 with `[{"name":"t","permission":"bogus"}]`; `load()` | One tool: `permissionDefault` is `auto`, `isMutating` is false, `description` is empty, `inputSchemaJSON` is `{}` |
| agent-tool-009 | remote-reply-must-be-json | Transport answers with an event-stream reply; `load()` | Throws `malformedReply("Expected JSON, got an event stream")` |
| agent-tool-010 | remote-status-failure | Transport answers status 500 with a body that is not a `HandlerError`, the text `boom`; `echo.run(argumentsJSON: "{}", ...)` | Throws `failed(status: 500, message: "boom")` |
| agent-tool-011 | tool-error-unknown-message, tool-error-cases | `AgentToolError.unknownTool("nope").errorDescription` | `Unknown tool 'nope'` |
| agent-tool-012 | tool-permission-values | `ToolPermission(rawValue:)` for `auto`, `ask`, `never`, and `maybe` | `.auto`, `.ask`, `.never`, nil |
| agent-tool-013 | context-defaults, outcome-inverse-default, outcome-changed-default | `ToolCallContext(caller: "cli")` and `ToolOutcome(resultJSON: "{}", summary: "s")` | `agentId` and `sessionId` are nil; `inverse` is nil; `changed` is true |
| agent-tool-014 | remote-error-description | `RemoteAgentToolError.malformedReply("m").errorDescription` and `.failed(status: 404, message: "n").errorDescription` | `m` and `n` |
| agent-tool-015 | remote-run-result, outcome-shape | Host reply to a mutating tool is `{"resultJSON":"{\"count\":1}","summary":"Bumped the counter","inverse":{"tool":"unbump","argumentsJSON":"{}"}}`; `bump.run` | Returned `ToolOutcome.inverse` equals `ToolInvocation(tool: "unbump", argumentsJSON: "{}")` |
| agent-tool-016 | remote-arguments-fallback | `echo.run(argumentsJSON:)` with `not json`, `[1, 2]` and `"text"`, then with `  ` (test `malformedArguments`) | The first three throw `AgentToolError.invalidArguments(tool: "echo")` and post nothing; the last posts `{}` and returns the tool's outcome |
| agent-tool-017 | remote-array-required | Transport answers 200 with `[{"name":"a"}, 5]`; `load()` | Throws `malformedReply("Expected a JSON array of tools")` |
| agent-tool-018 | tool-error-cases | `AgentToolError.invalidArguments(tool: "echo").errorDescription` | `The arguments for 'echo' are not a JSON object` |
| agent-tool-019 | outcome-changed-decode | Decode `{"resultJSON":"{}","summary":"s"}` as a `ToolOutcome` | `changed` is true and `inverse` is nil |
| agent-tool-020 | outcome-changed-encode, outcome-changed-decode | Encode `ToolOutcome(resultJSON: "{}", summary: "s", changed: false)` and decode the result | The decoded outcome equals the original and `changed` is false |
| agent-tool-021 | tool-error-gate-messages, tool-error-cases | `AgentToolError.refused(tool: "set_state").errorDescription` | `refused: set_state is set to never` |
| agent-tool-022 | tool-error-gate-messages, tool-error-cases | `AgentToolError.denied(tool: "set_state").errorDescription` | `denied: the request to run set_state was denied` |
| agent-tool-023 | tool-error-gate-messages, tool-error-cases | `AgentToolError.approvalTimedOut(tool: "set_state").errorDescription` | `approval timed out: no answer to the request to run set_state` |
| agent-tool-024 | tool-classified-error, tool-failure-kind | A test error type conforming to `ClassifiedToolError` with `toolFailureKind` returning `.conflict`, and another returning `.notFound`; read `toolFailureKind` through the protocol | `.conflict` and `.notFound` |
| agent-tool-025 | tool-permission-decode-strict, tool-permission-values | Decode the JSON string `"sometimes"` as a `ToolPermission`, then `"ask"` | The first throws a `DecodingError`; the second yields `.ask` |
| agent-tool-026 | remote-run-result, outcome-changed-decode | Host reply to a mutating tool is `{"resultJSON":"{}","summary":"Nothing to do","changed":false}`; `bump.run` | Returned `ToolOutcome.changed` is false and `inverse` is nil |
| agent-tool-027 | tool-describe | `AgentTool.defaultDescription(tool: "bump", argumentsJSON: "{\"reason\":\"tidy\",\"id\":3}")` | `bump(id: 3, reason: "tidy")` |
| agent-tool-028 | tool-describe | `defaultDescription(tool: "bump", argumentsJSON: "[1]")`, then a `reason` of 50 `x` characters | `bump`; then `bump(reason: "` + 39 `x` + `…)` |

Vectors agent-tool-001 to agent-tool-005 and agent-tool-016 cite existing tests; agent-tool-006 to agent-tool-015, agent-tool-017 and agent-tool-018 to agent-tool-026 derive from the source rather than from an existing test; the SHOULD requirements `tool-reason-convention`, `tool-mutating-report` and `tool-inverse-errors-classified`, the MAY requirement `tool-inverse-hidden-tool` and the host-checked `tool-no-change-report` and `tool-error-gate-cases` have no vector because the convention is placed on host implementers and is not checked by this code (the fixture `CounterTool` in the test support file follows it).
## Edge Cases

- **Empty tool list**: A reply of `[]` yields an empty array from `load()` (MUST); no error is thrown.
- **Missing schema**: A tool with no `input_schema` yields `{}` (MUST).
- **Unknown permission string**: Yields `auto`, the most permissive value, with no error (MUST, as written in `remote-permission-default`; a known hazard, see Design Decisions).
- **Invalid argument JSON**: `run` throws `invalidArguments` and posts nothing; empty arguments are posted as `{}` (`remote-arguments-fallback`).
- **Arguments that are valid JSON but not an object** (an array, string or number): `run` throws `invalidArguments(tool:)` and posts nothing (`remote-arguments-fallback`).
- **List reply array mixing objects and other values**: `load()` throws `malformedReply("Expected a JSON array of tools")`; it does not skip the other elements (MUST, `remote-array-required`).
- **Non-JSON 200 body from the list**: `JSONSerialization` throws its own error, not a `RemoteAgentToolError`; that error propagates (MUST).
- **Non-2xx with an undecodable body**: The message falls back to the body's UTF-8 text, then to an empty string (MUST).
- **Unknown tool name at call time**: The host answers 404 and the client throws `failed(status: 404, ...)`; the client does not refresh its tool list (MUST).
- **Transport unreachable or cancelled**: The transport's error propagates out, and `run` makes no cancellation check of its own (`remote-cancellation`); there is no timeout, retry, backoff or reconnection in this code, and the owner of those is the transport the caller supplies (MUST propagate, SHOULD be handled by the caller).
- **Tool list changes after load**: A loaded tool is a snapshot; changes on the host are seen only by calling `load()` again (MUST NOT be assumed live).
- **Duplicate tool names in a reply**: Both entries are returned in order; this code does not deduplicate.
- **Concurrent calls**: Not serialised; the code is stateless, and any ordering rule belongs to the host.
- **Offline**: Not applicable beyond the transport error above; the client keeps no cache and has no offline mode.
- **Outcome with no `changed` key**: Decodes as `changed == true`, so a tool or host written before the field existed is treated as having changed state (MUST, `outcome-changed-decode`).
- **Permission string outside the three on decode**: `ToolPermission` decoding fails; only `RemoteAgentTools.load()` coerces an unknown `permission` to `auto` (`remote-permission-default`), and it does so through `ToolPermission(rawValue:)`, not through decode (MUST, `tool-permission-decode-strict`).
- **Mutating tool that changed nothing**: Returns `changed: false`, with no `inverse` needed; the host writes no activity entry for it (MUST, `tool-no-change-report`).
- **Inverse names a tool the caller cannot see**: An inverse MAY name a hidden undo tool absent from `load()`; the remote client never runs an inverse, so it neither resolves nor validates the name (`inverse-persistence`). As an illustration only, a host might use one undo tool that takes guards on the state the forward change left (for example expected state and expected urgency) and throws a `ClassifiedToolError` of kind `conflict` when the target moved on or `notFound` when it is gone; none of that is required of this SDK.
- **Tool error that does not conform to `ClassifiedToolError`**: It is unclassified; this ingredient says nothing about how a host reports it (a target-gone or moved-on failure SHOULD conform, `tool-inverse-errors-classified`).
- **Gate errors reaching a remote caller**: `refused`, `denied` and `approvalTimedOut` come from the host's gate; `RemoteAgentTools` has no case for them and sees only the host's non-2xx reply as `failed(status:message:)` (`remote-status-failure`).
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `caller` | `String` | `AgentHandlers.defaultToolCaller` (`external`) | The caller name every remote run reports to the host |
| `transport` | `@Sendable (HandlerRequest) async throws -> HandlerResponse` | none (required) | Delivers requests to the host's agent mount: HTTP, XPC, or an in-process `AgentHandlers` |
| `ToolCallContext.caller` | `String` | none (required) | The caller of a local run; ignored by remote tools |
| `ToolCallContext.agentId` | `String?` | nil | The agent running the tool, from an agent's turn |
| `ToolCallContext.sessionId` | `UUID?` | nil | The session of the turn |

## Deep Linking

Not applicable: neither file registers or handles a URL; the `tools` paths are handler-mount paths, not links.

## Localization

`AgentToolError.unknownTool`, `AgentToolError.invalidArguments` and the `malformedReply` messages ("Expected a JSON array of tools", "A tool has no name", "Expected JSON, got an event stream") are hardcoded English strings with no localization lookup; a `failed` message is whatever the host sent.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (hardcoded) | `Unknown tool '<name>'` | `AgentToolError.unknownTool` description |
| none (hardcoded) | `The arguments for '<tool>' are not a JSON object` | `AgentToolError.invalidArguments` description |
| none (hardcoded) | `Expected a JSON array of tools` | `load()` reply not an array |
| none (hardcoded) | `A tool has no name` | `load()` element without a name |
| none (hardcoded) | `Expected JSON, got an event stream` | Reply was an event stream |

## Accessibility Options

Not applicable: this is a non-visual contract and client with no motion, contrast or color behavior.

## Feature Flags

Not applicable: neither file reads a feature flag or setting.

## Analytics

Not applicable: neither file emits an analytics event.

## Privacy

Tool arguments and results are sent by this code, with no encryption of its own, to whatever transport the caller supplies; the files add no credential, token or persistent storage. The doc comments state that a mutating tool's `reason` is recorded by the host in its activity entry, which is host behavior outside these files.

- **Data collected**: None by this code; the arguments and results it relays may contain user data.
- **Storage**: None; `ToolOutcome.inverse` is data only and these files do not persist it.
- **Transmission**: To the host over the caller's transport; the host's transport owns confidentiality and authentication.
- **Retention**: None in these files.

## Logging

Not applicable: neither file makes a logging call; failures are thrown, not logged.

## Platform Notes

- **SwiftUI**: Not a view. The Swift source uses `Foundation` only: `JSONSerialization` for the schema and argument bodies, `Codable` for `ToolOutcome` and `ToolInvocation` (decoded through the module's `AgentsJSON`), and `async`/`await` with `Sendable` closures. A SwiftUI app consumes the loaded `[any AgentTool]` through its own model; nothing here is view-specific.
- **Compose**: Start from a Kotlin `interface AgentTool` with a `suspend fun run`, `kotlinx.serialization` data classes for the three shapes, and an `enum class ToolPermission` with serial names `auto`, `ask`, `never`. Use `Ktor` or `OkHttp` as the transport and map non-2xx replies to a sealed `RemoteAgentToolError`; the Swift `throws` becomes a thrown exception or a `Result`. Kotlin has no `Equatable`, so data classes provide equality.
- **React/Web**: Use a TypeScript interface for the tool with `run(argumentsJSON: string, context): Promise<ToolOutcome>`, string-literal unions for `ToolPermission`, and `fetch` as the transport (`GET tools`, `POST tools/<name>` with a JSON body). Differences: `JSON.parse` failure must be handled explicitly to reproduce the empty-object fallback, and object key order is not sorted unless you sort it when re-encoding the schema.
- **AppKit / UIKit**: The code is not UI, so there is nothing to build in AppKit or UIKit; on macOS the transport is typically `URLSession` to the daemon's loopback HTTP, or `NSXPCConnection`; the in-process `AgentHandlers` transport is used in tests.
- **WinUI 3**: Define `interface IAgentTool` with `Task<ToolOutcome> RunAsync(string argumentsJson, ToolCallContext context, CancellationToken ct)`, `ToolPermission` as an enum serialised as lowercase strings (`JsonStringEnumConverter` with a `JsonNamingPolicy.CamelCase`), and the three shapes as `record` types with `System.Text.Json` (`JsonSerializer`) in place of `Codable`. Implement the remote client as a class holding an `HttpClient` (or a `Func<HandlerRequest, Task<HandlerResponse>>` to match the Swift transport seam), parse the list with `JsonDocument` and sort schema keys when re-serialising to match `.sortedKeys`. Throw a `RemoteAgentToolException` with `Status` and `Message` properties for non-2xx replies. Since `ToolPermission` is not enforced here, a WinUI host that shows a permission prompt would bind a `ComboBox` to the enum through `INotifyPropertyChanged` outside this component. In an ASP.NET Core host the equivalents of the handlers are two minimal API routes, `MapGet("tools")` and `MapPost("tools/{name}")`, returning 404 for an unknown tool and 422 for a thrown one.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentTool.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/MCP/RemoteAgentTools.swift` | unverified |

## Design Decisions
**Decision**: A mutating tool declares itself with `isMutating` and returns its undo as data (`ToolOutcome.inverse`) rather than a closure.
**Rationale**: An undo has to outlive the call that made it and cross a process boundary in the reply body, so it must be a `Codable` value; a closure can be neither stored nor sent. The context of the original call is dropped because the inverse names a tool and its arguments, which is all a replay needs. No artifact owns persisting or replaying it yet.
**Approved**: pending

**Decision**: `ToolPermission` stays `auto | ask | never`, `permissionDefault` is the documented default, and this ingredient does not enforce it; the host's gate does.
**Rationale**: The effective permission is the permission set's override or the tool's default, which only the host can resolve (`ai/agents/agent-host`). The host gate raises `refused`, `denied` and `approvalTimedOut` before a call reaches `run`, so the tool contract needs only the type and the three error cases. A value outside the three is refused on decode so a stored setting is never silently reinterpreted.
**Approved**: pending

**Decision**: `AgentToolError` covers only a call that could not be run (an unknown tool, arguments that are not a JSON object, or a call the host's gate refused, denied or timed out); a tool that runs and fails throws its own error, which MAY conform to `ClassifiedToolError`.
**Rationale**: The host maps the first kind to 404 and the second to 422, so a caller can tell a bad call from a failed tool. Argument refusal is client-side and sends nothing. The classification protocol is optional so a tool opts in only when undo needs to tell a vanished target from one that moved on.
**Approved**: pending

**Decision**: A remote tool ignores the `ToolCallContext` and sends the `RemoteAgentTools` caller.
**Rationale**: The host sees this process as one caller, and the transport has no field for per-agent identity, so sending the context would claim an identity the host cannot verify.
**Approved**: pending

**Decision**: The transport is injected as a closure rather than a fixed HTTP client.
**Rationale**: The same client has to run over HTTP to a daemon, over XPC and over an in-process `AgentHandlers` in tests; a closure from request to response is the narrowest seam all three fit.
**Approved**: pending

**Decision**: A missing `mutating` falls back to false, and an unknown or missing `permission` falls back to `auto`, the most permissive value, with no error.
**Rationale**: The fallbacks keep `load()` working against a host that omits a field. The `auto` fallback is a known hazard, not a feature: it fails open, and it is safe today only because nothing here enforces permissions. A port may choose `ask` instead; changing the code is pending approval.
**Approved**: pending

**Decision**: A mutating tool's inverse is data (a `ToolInvocation` naming a tool and its arguments), run later through the host, rather than a closure or an undo performed inside the tool.
**Rationale**: The inverse has to outlive the call, be stored in the activity log and be run by a later, separate request (possibly after a restart), so it must be a `Codable` value the host can replay through its own tools; the host runs it without the gate because undo is the user's action. Naming a tool lets the inverse point at a hidden undo tool the host never offers to a model, over MCP or in the tool list, so an inverse can carry guards on the state the forward change left without widening what an agent may call. As an illustration only, a host with notices might keep one undo tool that restores each notice's state, snooze time and urgency but throws a conflict when a notice has changed since; that tool belongs to the host, not to this SDK. A tool whose run changed nothing says so with `changed: false`, which keeps no-op runs out of the log.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | reliability |

The contract types, the error type and the remote client are separate, and the transport and the host are injected or out of scope, so separation of concerns passes. Unit tests (the `RemoteAgentTools` suite) cover load, run, failure replies and a malformed list, but not a missing name, defaults for omitted fields, the event-stream reply, or the `AgentToolError` and `ToolPermission` types directly, so coverage is partial. Errors are thrown with typed cases and the host's message, and invalid argument JSON is refused with `invalidArguments` rather than sent (`remote-arguments-fallback`), but a missing or unknown `permission` is silently mapped to `auto` instead of being surfaced, so error handling is partial. The client sets no timeout and leaves it entirely to the transport, so timeout handling is failed.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.0 | 2026-12-06 | Mike Fullerton | tool-describe: describe(arguments:) and its default label for activity rows (phase 4) |
| 1.1.0 | 2026-12-06 | Mike Fullerton | Phase 2: ToolOutcome.changed, inverse capture, gate errors refused/denied/approvalTimedOut, ToolFailureKind and ClassifiedToolError |
| 1.0.0 | 2026-11-25 | Mike Fullerton | Initial creation |
