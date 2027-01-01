---
id: 2d091eee-b20e-458f-b889-ed958406a9cc
title: "Agent Client"
type: ingredient
version: 1.0.1
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A typed headless client over an AgentTransport for the agent and model routes, with streams for session events and the activity feed, decoded errors and a tool-argument summary."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - client
  - transport
depends-on:
  - f9f7ae23-0da9-41fb-a065-968a028d059e
  - d711486e-1195-417b-9baf-7315354dae8d
  - 32d23acb-d6c7-4fd6-80bd-e826c6c31f19
related: []
references: []
approved-by: ""
approved-date: ""
---
# Agent Client
## Overview
`AgentClient` is a typed, headless client for the agent and model routes that the agent handlers serve. A screen (the Agent settings panel, the chat window, the activity window) never builds a request by hand: it calls a method such as `agent(_:)`, `saveAgent(_:)`, `undo(entry:caller:)` or `resolve(role:)` and gets a decoded value or an `AgentClientError`. The client does not know how a request travels. It hands the method, the path segments, the query and the body to an `AgentTransport` and reads back a status and a body, so the same client runs over HTTP, over XPC or against a scripted transport in a test.

The transport also carries the two live streams the screens need: the envelopes of one session (`events(session:)`) and the feed of every activity entry (`activityFeed()`). The client forwards both and adds nothing to them. It also owns `describe(tool:argumentsJSON:)`, the short argument summary a running tool row shows before the host's own summary arrives.

The route contract is in [Agent Handlers](cookbook:f9f7ae23-0da9-41fb-a065-968a028d059e); the wire types it decodes are those of [Agent Host](cookbook:d711486e-1195-417b-9baf-7315354dae8d) and [Activity Log](cookbook:32d23acb-d6c7-4fd6-80bd-e826c6c31f19). The component is Swift, in `AgenticDeveloperHubSDK` under `Agents/Client/` (`AgentTransport.swift`, `AgentClient.swift`), with no view code, no I/O of its own and no stored state. It is written before the code (recipes first): neither file exists yet.
## Behavioral Requirements
### Transport

- **transport-protocol**: `AgentTransport` MUST be a `Sendable` protocol with exactly three requirements: `request(method: String, path: [String], query: [String: String], body: Data?) async throws -> AgentTransportReply`, `events(session: UUID) -> AsyncStream<AgentEnvelope>` and `activityFeed() -> AsyncStream<ActivityFeedItem>`.
- **reply-shape**: `AgentTransportReply` MUST be a public `Sendable` struct of `status: Int` and `body: Data`, with a public memberwise initializer.
- **path-below-mount**: A request's `path` MUST be the route's segments below the mount point, with no slash in any segment and no percent-encoding, for example `["agent","agents","notifications"]` or `["models","resolve"]`. The transport joins and encodes them and adds the mount.
- **method-names**: `method` MUST be one of `GET`, `POST`, `PUT` and `DELETE`, in upper case.
- **transport-does-not-interpret**: A transport MUST return every HTTP-shaped answer, including 4xx and 5xx, as a reply; it MUST throw only when no answer could be obtained (the daemon is unreachable, the connection dropped). It MUST NOT decode the body.
- **events-per-session**: `events(session:)` MUST yield only the envelopes of that session, as they happen, with no replay, and MUST finish when the consumer cancels or the connection ends.
- **activity-feed-all**: `activityFeed()` MUST yield every `ActivityFeedItem` the host records or undoes, for every session, as they happen, with no replay, and MUST finish when the consumer cancels or the connection ends.
- **send-returns-on-accept**: For `POST sessions/<id>/messages`, a transport MUST return as soon as the host has accepted the turn, with status 200 (an HTTP stream whose body the transport does not wait to read) or 202 (XPC); the turn's envelopes reach the caller through `events(session:)`, not through the reply body.

### The client

- **client-type**: `AgentClient` MUST be a `final class` that is `Sendable`, created with `init(transport: any AgentTransport)`.
- **client-stateless**: The client MUST keep no cache and no mutable state, so every call asks the transport again.
- **streams-forwarded**: `events(session:)` and `activityFeed()` on the client MUST return the transport's streams unchanged.
- **json-dialect**: Request bodies MUST be encoded, and reply bodies decoded, with `AgentsJSON` (ISO-8601 dates, sorted keys, unescaped slashes).
- **success-statuses**: A reply whose status is 200, 201, 202 or 204 MUST count as success; any other status MUST throw an `AgentClientError`.
- **empty-success**: A method with no result (`interrupt`, `send`, `approve` on a 202) MUST succeed on a success status with an empty body and MUST NOT try to decode it.

### Agents and sessions

- **agents-list**: `agents()` MUST `GET ["agent","agents"]` and return `[AgentDefinition]`.
- **agent-get**: `agent(_ id: String)` MUST `GET ["agent","agents",id]` and return the `AgentDefinition`.
- **agent-save**: `saveAgent(_ agent: AgentDefinition)` MUST `PUT ["agent","agents",agent.id]` with the whole definition as the body and return the definition the host saved.
- **agent-default**: `defaultAgent(_ id: String)` MUST `GET ["agent","agents",id,"default"]` and return the `AgentDefinition`; a 404 with code `no_default` MUST throw an `AgentClientError` carrying that code.
- **sessions-list**: `sessions(agent: String?)` MUST `GET ["agent","sessions"]`, sending `agent` as a query item only when it is given, and return `[AgentSessionInfo]`.
- **session-get**: `session(_ id: UUID)` MUST `GET ["agent","sessions",id]` and return the `AgentSessionDetail`.
- **session-create**: `createSession(agent: String, title: String)` MUST `POST ["agent","sessions"]` with `{"agent":…,"title":…}` and return the created `AgentSessionInfo`.
- **session-send**: `send(session: UUID, text: String)` MUST `POST ["agent","sessions",id,"messages"]` with `{"text":…}` and return when the host accepts the turn (see **send-returns-on-accept**).
- **session-interrupt**: `interrupt(session: UUID)` MUST `POST ["agent","sessions",id,"interrupt"]`.

### Tools, permissions and approvals

- **tools-list**: `tools()` MUST `GET ["agent","tools"]` and return the tool infos (`name`, `description`, `input_schema`, `permission`, `default`, `mutating`) in the host's order.
- **permissions-list**: `permissions(set: String)` MUST `GET ["agent","permissions",set]` and return `[ToolPermissionInfo]`; `set` is an agent id or `external`.
- **permission-set**: `setPermission(set:tool:permission:)` MUST `PUT ["agent","permissions",set,tool]` with `{"permission":"auto"|"ask"|"never"}`, or `{"permission":null}` (the key present, the value null) when the permission is nil, and return the tool's updated `ToolPermissionInfo`.
- **approvals-list**: `approvals()` MUST `GET ["agent","approvals"]` and return the pending `[ApprovalRequest]`.
- **approval-get**: `approval(_ id: UUID)` MUST `GET ["agent","approvals",id]` and return the `ApprovalRequest`.
- **approval-resolve**: `approve(_ id: UUID, by: String)` and `deny(_ id: UUID, by: String)` MUST `POST ["agent","approvals",id,"approve"]` or `…"deny"` with `{"by":…}` and return the resulting `ApprovalRequest`.

### Activity and models

- **activity-list**: `activity(limit: Int, agent: String?, session: UUID?)` MUST `GET ["agent","activity"]` with `limit` always sent (-1 means every entry) and `agent` and `session` sent only when given, and return `[ActivityEntry]`, newest first, as the host answers.
- **activity-undo**: `undo(entry: UUID, caller: String)` MUST `POST ["agent","activity",id,"undo"]` with `{"caller":…}` and return the `UndoResult`.
- **model-resolve**: `resolve(role: String)` MUST `GET ["models","resolve"]` with `role` as a query item and return the `ModelEntry`; a 404 MUST throw an `AgentClientError` with status 404.
- **models-list**: `models()` MUST `GET ["models"]` and return `[ModelEntry]`.

### Errors

- **error-shape**: `AgentClientError` MUST be a `struct` that is an `Error`, `Equatable` and `Sendable`, with `status: Int`, `code: String` and `message: String`.
- **error-decoding**: For a non-success reply the client MUST read the body as a JSON object. When it has a `message` string, `code` MUST be its `error` string and `message` its `message`. When it has no `message` but has a `code` string, `code` MUST be that and `message` its `error` string. A body that is not such an object MUST give code `http_<status>` and an empty message.
- **error-description**: `AgentClientError` MUST describe itself, through `LocalizedError.errorDescription`, as its message, and when the message is empty as its code.
- **error-unreachable**: When the transport throws, the client MUST throw `AgentClientError(status: 0, code: "unreachable", message: <the error's localized description>)`, except for `CancellationError`, which MUST propagate unchanged.
- **error-unreachable-flag**: `AgentClientError` MUST expose `isUnreachable`, true exactly when `status` is 0 and `code` is `unreachable`.
- **error-bad-reply**: A success reply whose body does not decode as the expected type MUST throw `AgentClientError(status: <the status>, code: "bad_reply", message: <the decoding error's description>)`.

### Describing a tool call

- **describe-signature**: `AgentClient.describe(tool: String, argumentsJSON: String) -> String` MUST be a pure `static` function.
- **describe-arguments**: It MUST parse `argumentsJSON` as a JSON object, drop the `reason` key, and render every other key in sorted order as `key=value`, joined with `, `.
- **describe-values**: A string value MUST be shown as is, a number or boolean as its JSON literal, null as `null`, an array of three or fewer scalars as its elements joined with `, ` inside brackets and any other array as `<N> items`, and an object as `{…}`.
- **describe-truncation**: Any value longer than 40 characters MUST be cut to 40 characters and end in `…`; the whole summary MUST be cut to 120 characters and end in `…`.
- **describe-empty**: Arguments that are not a JSON object, that are empty, or that hold only `reason` MUST give the empty string.
- **describe-ignores-tool**: The summary MUST NOT include the tool name; the row shows it separately. The `tool` parameter exists so a later host can tailor the summary per tool.

### Concurrency and side effects

- **concurrency-sendable**: Every method MUST be callable from any task, with no ordering between concurrent calls.
- **no-side-effects**: Apart from what the transport does, the client MUST perform no file, database, secure-storage, logging or network access.
## Appearance
Not applicable: a headless client with no visible output.
## States
Not applicable: a headless client; each call succeeds or throws, and it holds no state between calls.
## Accessibility
Not applicable: a headless client with no user interface. Error messages are text for a host to show, and a host is responsible for presenting them accessibly.
## Conformance Test Vectors
The source does not exist yet; every vector is derived from the design (section 6.1) and is tested against a scripted transport that records each request and replies from a queue.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-client-001 | agent-get, path-below-mount, method-names | `agent("notifications")` | One request: `GET`, path `["agent","agents","notifications"]`, no query, no body |
| agent-client-002 | agent-save, json-dialect | `saveAgent` of a definition with id `notifications` | One request: `PUT`, path `["agent","agents","notifications"]`, body the whole definition in `AgentsJSON`; returns the decoded reply |
| agent-client-003 | agent-default, error-decoding | `defaultAgent("x")`; reply 404 `{"error":"no_default","message":"No default for 'x'"}` | Throws `AgentClientError(status: 404, code: "no_default", message: "No default for 'x'")` |
| agent-client-004 | sessions-list | `sessions(agent: nil)` and `sessions(agent: "notifications")` | The first sends an empty query; the second sends `agent=notifications` |
| agent-client-005 | session-create | `createSession(agent: "notifications", title: "Chat")`; reply 201 with a session | Body `{"agent":"notifications","title":"Chat"}`; returns the decoded session |
| agent-client-006 | session-send, send-returns-on-accept, empty-success | `send` with the transport answering 202 and an empty body | Returns without a value and without trying to decode |
| agent-client-007 | permission-set | `setPermission(set: "external", tool: "hide", permission: .ask)` then the same with nil | Bodies `{"permission":"ask"}` and `{"permission":null}`; path `["agent","permissions","external","hide"]` |
| agent-client-008 | approval-resolve | `approve(id, by: "Rooster app")` and `deny(id, by: "Rooster app")` | Paths end in `approve` and `deny`; each body is `{"by":"Rooster app"}` |
| agent-client-009 | activity-list | `activity(limit: -1, agent: nil, session: s)` | Query `limit=-1` and `session=<s>`, no `agent` item |
| agent-client-010 | activity-undo, error-decoding | `undo(entry: e, caller: "Rooster app")`; reply 409 `{"error":"conflict","message":"changed since"}` | Body `{"caller":"Rooster app"}`; throws code `conflict`, status 409 |
| agent-client-011 | model-resolve, error-shape | `resolve(role: "smart")`; reply 404 | Query `role=smart`; throws status 404 |
| agent-client-012 | error-decoding | A 500 whose body is not JSON; a 400 whose body is `{"error":"bad","code":"bad_request"}` | `code` `http_500` with an empty message; code `bad_request` with message `bad` |
| agent-client-013 | error-unreachable, error-unreachable-flag | The transport throws a connection error | `AgentClientError` with status 0, code `unreachable`, `isUnreachable` true |
| agent-client-014 | error-unreachable | The transport throws `CancellationError` | `CancellationError` propagates, not wrapped |
| agent-client-015 | error-bad-reply | A 200 whose body is `[]` for a call that decodes an object | Throws status 200, code `bad_reply` |
| agent-client-016 | streams-forwarded | A transport whose `events` yields three envelopes | `client.events(session:)` yields the same three, in order |
| agent-client-017 | describe-arguments, describe-values | `describe(tool: "set_urgency", argumentsJSON: "{\"ids\":[1,2,3,4],\"urgency\":\"fyi\",\"reason\":\"r\"}")` | `ids=4 items, urgency=fyi` |
| agent-client-018 | describe-truncation, describe-empty | A 60-character string value; arguments `"[]"`; arguments `{"reason":"r"}` | The value is cut to 40 characters ending in `…`; the other two give an empty string |
## Edge Cases
- **Reply with an empty body on a success status that expects a value**: for example 200 with no body from `agent(_:)`. It MUST throw `bad_reply`. Level: MUST.
- **204 from a method with a result**: treated like any other success status, so it throws `bad_reply` because there is nothing to decode. Level: MUST.
- **Non-UTF-8 or non-object error body**: gives `http_<status>` and an empty message (`error-decoding`). Level: MUST.
- **A route the daemon does not have** (no agent host, or an older daemon): answers 404 `not_found`; the client reports it as any 404 and the caller decides what it means. Level: MUST.
- **Stream consumer that never cancels**: the stream is the transport's; the client holds no reference to it. Level: not applicable to the client.
- **Session id or tool name with a slash**: a segment is one path element and the transport encodes it, so it cannot add a route level. Level: MUST.
- **Large activity list**: `limit: -1` returns every entry; the client does not page. Level: not specified.
- **Unknown JSON keys in a reply**: ignored by decoding, so a newer daemon's extra fields do not fail an older client. Level: MUST.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `transport` | `any AgentTransport` | none, required | The carrier for requests and both streams; the only argument of `AgentClient.init(transport:)` |
| `limit` | `Int` | none, required | `activity(limit:agent:session:)`; -1 returns every entry |

The client reads no setting, environment variable or file.
## Deep Linking
Not applicable: the client handles no URL scheme, route or deep link.
## Localization
The client returns data and errors; it shows nothing.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (hardcoded) | `unreachable` | The error code when the transport throws; a host maps it to its own text |
| none (hardcoded) | `bad_reply` | The error code when a success body does not decode |
| none (hardcoded) | `http_<status>` | The error code when an error body has no code |

The messages inside `AgentClientError` are the daemon's own English text, or the transport's localized description. A host that shows its own text maps on `code` and `status`.
## Accessibility Options
Not applicable: the client has no user interface.
## Feature Flags
Not applicable: the client has no feature-flag checks.
## Analytics
Not applicable: the client records no events.
## Privacy
The client carries tool arguments, reasons, prompts and activity summaries between a screen and the daemon. It keeps none of it, logs none of it and sends it only to the transport it was given. Model secrets never appear in a reply the client decodes; the registry routes never carry one.
## Logging
Not applicable: the client performs no logging.
## Platform Notes
- **Swift**: `AgentTransport` is a `Sendable` protocol, `AgentClient` a `final class` with a `let transport`, so `Sendable` needs no locks. `async throws` methods and `AsyncStream` carry the live data. The files are `Agents/Client/AgentTransport.swift` and `Agents/Client/AgentClient.swift`, headless, so they build for macOS and iOS.
- **Compose**: a Kotlin port uses an interface with `suspend fun request(...)` and `Flow<AgentEnvelope>` for the streams, and a class holding the transport. Differs: errors are a sealed class rather than a thrown `struct`.
- **React/Web**: a TypeScript port is a class over `fetch` plus `EventSource` for the streams; the transport interface keeps the same three members. Differs: 202-without-stream does not occur, because the browser talks HTTP.
- **AppKit / UIKit**: not applicable, no view code.
- **WinUI 3**: a C# interface `IAgentTransport` with `Task<AgentTransportReply> RequestAsync(...)` and `IAsyncEnumerable<AgentEnvelope>` for the streams; `AgentClient` is a sealed class over it; errors are an `AgentClientException`.
- **Transports in the repo**: Rooster's app provides one over XPC `handleRequest` plus the `agent.event` and `agent.activity` channels, and an HTTP and SSE one for an isolated instance; the CLI keeps its own synchronous transport. Neither belongs to this component.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Client/AgentClient.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Client/AgentTransport.swift` | unverified |

## Design Decisions
**Decision**: The client takes a transport protocol with three members instead of a URL or an HTTP session.
**Rationale**: Rooster's app reaches the daemon over XPC in normal use and over HTTP in an isolated instance, and its streams are channels in one case and SSE in the other. A transport hides that, so the screens and the chat session are written once and tested against a scripted transport.
**Approved**: pending

**Decision**: A transport returns every HTTP-shaped answer as a reply and throws only when nothing answered; the client alone turns a status into an error.
**Rationale**: Error decoding, the 404 `no_default` and 409 refusal codes, and the unreachable flag are the same for every transport, so they live in one place.
**Approved**: pending

**Decision**: The error code comes from the handlers' `error` key when a `message` is present, and from a `code` key otherwise.
**Rationale**: The handlers answer `{"error":"<code>","message":"…"}`, while the design text names the keys `error` and `code`. Accepting both costs one branch and keeps the client right whichever shape a daemon speaks.
**Approved**: pending

**Decision**: A transport failure becomes `AgentClientError(status: 0, code: "unreachable")`.
**Rationale**: The Agent panel must tell "roosterd is not running" from "no agent host" (a 404) without catching two kinds of error, and `isUnreachable` gives it one test.
**Approved**: pending

**Decision**: `send` returns when the turn is accepted, and the turn's output arrives only through `events(session:)`.
**Rationale**: The same call must work over XPC, which answers 202 and pushes envelopes on a channel, and over HTTP, where the reply is an SSE body. One path for the output means the chat session folds a single stream.
**Approved**: pending

**Decision**: `describe(tool:argumentsJSON:)` is generic and does not name the tool.
**Rationale**: A running row needs something to show before the host's own summary arrives in the `activity` event. The row already shows the tool name, and tool-specific wording belongs to the tool.
**Approved**: pending
## Compliance
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

The client keeps routing, decoding and error mapping apart from transport and presentation, so separation of concerns passes. The code does not exist yet, so unit-test coverage is failed until the scripted-transport tests of the vectors are written.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (section 6.1); code planned, not yet written |
