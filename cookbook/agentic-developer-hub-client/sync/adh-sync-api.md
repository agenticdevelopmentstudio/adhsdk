---
id: e7262e09-e6f7-4152-acff-7fa09c242088
title: "ADH Sync API Client"
type: ingredient
version: 2.1.1
status: review
language: en
created: 2026-09-23
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "ADHSyncAPI, the authenticated wire client for the backend's offline-sync pull/push endpoints, mapping HTTP status to typed failures without decoding bodies."
platforms:
  - swift
  - macos
  - ios
tags:
  - sync
  - networking
  - client
depends-on: []
related:
  - d3a0b65f-92c0-43c1-b04c-77638eb72044
references: []
approved-by: ""
approved-date: ""
---

# ADH Sync API Client

## Overview

`ADHSyncAPI` is the authenticated wire client for the Agentic Developer Hub
backend's offline-sync endpoints, `GET /sync/pull`, `POST /sync/push` and the `GET /sync/stream` wake-up stream. It
deliberately owns exactly three things — the request
URLs, attaching the caller's bearer credential, and mapping HTTP status codes
to a typed `Failure` — and decodes nothing: the wire shapes belong to the
backend and to the native sync core, so this package needs no sync-core
dependency. A host adapts `ADHSyncAPI` to the `SyncTransport` protocol the
sync engine ([adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044)) calls through, in about 20 lines. The stream endpoint is Server-Sent Events: `stream(deviceId:)` returns an `AsyncThrowingStream<SyncStreamSignal, Error>` that yields a signal per `stale` or `ready` event, parsed line by line by `SyncStreamReader`, a small value type in the same package. `SyncStreamSignal` and `SyncStreamReader` are public so a host can map the signals onto the sync engine's trigger source ([adhsdk.ingredient.data.sync.sync-triggers](cookbook:82d3214f-620d-4fab-b817-f194d93ac296)).

## Behavioral Requirements

### Initialization

- **default-base-url**: `ADHSyncAPI.init` MUST default `baseURL` to
  `DaemonContract.backendURL` when the caller supplies none.
- **default-session**: `ADHSyncAPI.init` MUST default `session` to
  `URLSession.shared` when the caller supplies none.
- **credentials-conformer-required**: `ADHSyncAPI.init` MUST require a
  `CredentialProvider` conformer for `credentials`; this parameter has no
  default value.
- **sendable-value-type**: `ADHSyncAPI` MUST be declared `Sendable`. It is a
  `struct` with three `let` stored properties (`baseURL: URL`,
  `credentials: any CredentialProvider`, `session: URLSession`), so an
  instance carries no mutable state and is safe to share across concurrency
  domains without additional synchronization.

### Pull

- **pull-http-method-and-path**: `pull(cursor:limit:)` MUST issue a `GET`
  request to `baseURL` with path `sync/pull` appended.
- **pull-limit-query-item**: `pull(cursor:limit:)` MUST always include a
  `limit` query item whose value is `String(limit)`.
- **pull-cursor-omitted-when-nil**: `pull(cursor:limit:)` MUST omit the
  `cursor` query item entirely when `cursor` is `nil`.
- **pull-cursor-query-item-verbatim**: `pull(cursor:limit:)` MUST include a
  `cursor` query item whose value is the exact string given, unmodified and
  unparsed, whenever `cursor` is non-`nil`. An empty string is currently sent as
  `cursor=`; a port MAY treat it the same as `nil`.

### Push

- **push-http-method-and-path**: `push(body:)` MUST issue a `POST` request to
  `baseURL` with path `sync/push` appended, and MUST set the
  `Content-Type` header to `application/json`.
- **push-body-passthrough**: `push(body:)` MUST set the exact `Data` it is
  given as the request's `httpBody`, unmodified. It MUST NOT construct,
  encode, or validate the body's shape; the caller supplies a pre-encoded
  `SyncPushRequest`.

### Stream

- **stream-http-method-and-path**: `stream(deviceId:)` MUST issue a `GET` request to `baseURL` with path `sync/stream` appended, with `Accept: text/event-stream`.
- **stream-device-id-query-item**: `stream(deviceId:)` MUST include a `deviceId` query item with the exact string given when `deviceId` is non-`nil`, and MUST omit the query item entirely when it is `nil`.
- **stream-timeout**: `stream(deviceId:)` MUST set the request's `timeoutInterval` to 90 seconds, so a stream survives a few missed 15-second server pings and no more.
- **stream-status-mapping**: `stream(deviceId:)` MUST treat only status `200` as success; it MUST map `401` to `Failure.unauthorized`, `410` to `Failure.resyncRequired` and any other status (including other 2xx) to `Failure.http(statusCode)`, and a non-HTTP response to `Failure.transport("non-HTTP response")`. These are the same mappings `pull` and `push` use, through one shared private check.
- **stream-signals**: `stream(deviceId:)` MUST yield one `SyncStreamSignal` per completed SSE block whose event name is `stale` or `ready`, and MUST ignore every other block. Each signal MUST be yielded as soon as the blank line ending its block arrives, while the connection is still open, never held until the server closes it. The stream MUST be read from the raw response bytes, cut into lines at each LF or CR byte and fed to the reader with the terminator kept, because a line reader that drops empty lines (Foundation's `AsyncBytes.lines` does) removes every block end. After the last byte it MUST feed any unterminated tail and flush the reader, so a final block with no trailing blank line still yields.
- **stream-clean-finish**: The stream MUST finish without an error when the server closes the connection (the server does so after at most five minutes, with no terminal event). A caller reconnects.
- **stream-errors**: A `Failure` raised while opening or reading MUST finish the stream by throwing that `Failure`; any other error MUST finish it by throwing `Failure.transport(String(describing: error))`, except that an error raised after the consuming task was cancelled MUST finish the stream cleanly.
- **stream-cancellation**: Terminating the consumer MUST cancel the underlying request task.
- **stream-bearer-attached**: `stream(deviceId:)` MUST read `credentials.currentCredentials()` when it is called and attach `Authorization: Bearer <token>` when a token exists, as `pull` and `push` do.

### SyncStreamReader

- **reader-line-feed**: `SyncStreamReader.feed(line:)` MUST strip trailing CR and LF characters from the line, treat an empty line as the end of an event block, and ignore comment lines (a leading `:`).
- **reader-field-parse**: The reader MUST split a field at its first `:`, drop one space after the colon, record only the `event` field's value, and ignore every other field, including multi-line `data:`.
- **reader-flush**: A block end MUST yield `.stale` for event `stale` and `.ready` for event `ready`, and `nil` for an unknown or missing event name or a block with no field lines. Every block end MUST reset the event name and the field flag.
- **reader-finish**: `finish()` MUST first feed any partial line `feed(text:)` is holding, then flush a final block that has no trailing blank line.
- **reader-feed-text**: `feed(text:)` MUST split a chunk on LF, CRLF or CR (a CR followed by LF is one break), feed each complete line, and return the signals produced. A chunk is any slice of the stream: an unterminated tail MUST be held as reader state and joined to the next chunk (or fed by `finish()`), never fed as a line, and a CR ending one chunk followed by an LF opening the next MUST count as one break.

### Response Handling

These requirements govern both `pull` and `push`.

- **success-returns-raw-body**: On a response whose status is in
  `200...299`, `pull` and `push` MUST return the response `Data` unmodified. It MUST
  NOT decode, parse, or otherwise inspect the body.
- **maps-401-to-unauthorized**: A `401` response MUST cause `pull` and `push`
  to throw `Failure.unauthorized`.
- **maps-410-to-resync-required**: A `410` response MUST cause `pull` and `push`
  to throw `Failure.resyncRequired`.
- **maps-other-status-to-http**: Any status outside `200...299`, `401`, and
  `410` MUST cause `pull` and `push` to throw `Failure.http(statusCode)` carrying
  only the numeric status code. The response body for these statuses MUST
  NOT be read, retained, or exposed by `Failure.http` — a `503` whose body
  is a JSON error object loses that body entirely, by construction (see
  Design Decisions).
- **maps-transport-errors**: Any error thrown by the underlying
  `URLSession.data(for:)` call — a network failure, a cancellation, or any
  other `Error` — MUST be caught and rethrown as a
  `Failure.transport` whose payload is the error's description. Cancellation is
  not a separate case (see Design Decisions).
- **maps-non-http-response**: A response that cannot be cast to
  `HTTPURLResponse` MUST cause `pull` and `push` to throw
  `Failure.transport("non-HTTP response")`.
- **failure-is-equatable**: `Failure` MUST conform to `Error`, `Sendable`,
  and `Equatable`, so callers and tests can compare a thrown failure by
  value.

### Authentication

This sub-section addresses the security concerns of token handling, per
[adc.guideline.cookbook.recipe-quality.cookbook-compliance](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0d3aaa29-0ce3-4803-8f8a-a7023713b574)'s
requirement that a recipe involving token handling include one.

- **bearer-attached-per-request**: `pull` and `push` MUST read the current
  credential via `credentials.currentCredentials()` at the moment each
  request is made — never a value captured once at `init` — and, when
  `currentCredentials()?.token` is non-`nil`, MUST attach it as
  `Authorization: Bearer <token>`.
- **unauthenticated-when-absent**: When `credentials.currentCredentials()`
  returns `nil`, the request MUST be sent with no `Authorization` header
  rather than failing locally; the outcome is left to the server (typically
  a `401`, mapped by `maps-401-to-unauthorized`).
- **token-storage-and-lifetime-delegated**: `ADHSyncAPI` MUST NOT persist,
  cache, or itself manage the lifetime of the credential; it holds only a
  reference to the injected `CredentialProvider`. That provider owns
  storage and revocation — `KeychainCredentialStore` persists the token in
  the macOS Keychain until `clear()` is called, and `InMemoryCredentialStore`
  holds it only for the process's lifetime (both in
  `Auth/CredentialStore.swift`, not part of `ADHSyncAPI.swift` itself). Both
  `Credentials.Kind` cases, `jwt` and `apiToken`, are sent identically as a
  bearer value; `ADHSyncAPI` does not distinguish them (`Auth/Credentials.swift`).
- **failure-excludes-credential**: `Failure.transport` and `Failure.http` MUST NOT
  carry the bearer token or the request's headers —
  `Failure.transport`'s payload is the thrown `Error`'s own description (or
  the literal `"non-HTTP response"`), and `Failure.http`'s payload is only
  the numeric status code.

### Concurrency

- **no-internal-serialization**: `ADHSyncAPI` MUST NOT serialize or order
  concurrent `pull`/`push` calls against each other; each call is
  independent because the type holds no mutable state. Ordering guarantees
  across calls (e.g., applying pull pages in sequence) are the caller's
  responsibility — the sync engine that owns cursor state serializes
  through its own actor ([adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044)).

### Persistence and Caching

- **no-local-persistence**: `ADHSyncAPI` MUST NOT persist or cache request
  or response data. Every `pull`/`push` call performs exactly one round
  trip through `session.data(for:)` and returns.

## Appearance

Not applicable — this is a wire client for the sync API, not a visual
component.

## States

Not applicable — this is a wire client for the sync API, not a visual
component.

## Accessibility

Not applicable — this is a wire client for the sync API, not a visual
component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| hub-client-sync-001 | default-base-url | Inspect `ADHSyncAPI.init`'s signature | The `baseURL` parameter's default value is `DaemonContract.backendURL`, and the `session` parameter's default is `URLSession.shared`. An inspection check: every test in `ADHSyncAPITests` overrides `session` to install `StubURLProtocol`. |
| hub-client-sync-003 | sendable-value-type | Inspect the declaration of `ADHSyncAPI` | It is declared `Sendable`, and every stored property is a `let`; a compile-time check, with no runtime assertion. |
| hub-client-sync-004 | pull-http-method-and-path, pull-limit-query-item, bearer-attached-per-request | `pull(cursor: "abc123", limit: 250)` against a 200 stub, with credentials returning token `"tok-sync"` | Captured request has `httpMethod == "GET"`, path `"/sync/pull"`, query items containing `cursor=abc123` and `limit=250`, and header `Authorization` equal to `"Bearer tok-sync"` — `ADHSyncAPITests.pullRequestShape`. |
| hub-client-sync-005 | pull-cursor-omitted-when-nil | `pull(cursor: nil, limit: 500)` against a 200 stub | Captured request's query items contain no item named `cursor` — `ADHSyncAPITests.pullFirstSync`. |
| hub-client-sync-006 | pull-cursor-query-item-verbatim | `pull(cursor: "", limit: 10)` against a 200 stub | Captured request's query items include a `cursor` item whose value is the empty string, because `cursor` is non-`nil`. Not covered by an existing test. |
| hub-client-sync-007 | push-http-method-and-path | `push(body: <push-request fixture>)` against a 200 stub | Captured request has `httpMethod == "POST"`, `url?.path == "/sync/push"`, and header `Content-Type` equal to `"application/json"` — `ADHSyncAPITests.pushRoundTrip`. |
| hub-client-sync-008 | push-body-passthrough | `push(body: <push-request fixture bytes>)` | Captured request's `httpBody` is byte-identical to the fixture's bytes, with no transformation applied — `ADHSyncAPITests.pushRoundTrip` (the same fixture is used to build the request and is not re-derived by `ADHSyncAPI`). |
| hub-client-sync-009 | success-returns-raw-body | `pull` and `push` each against a 200 stub whose body is `pull-response.json` / `push-response.json` | Returned `Data` equals the fixture bytes exactly; no JSON decoding is performed by `ADHSyncAPI` — `ADHSyncAPITests.pullRequestShape`, `pushRoundTrip`. |
| hub-client-sync-010 | maps-401-to-unauthorized, maps-410-to-resync-required, maps-other-status-to-http | `pull(cursor: nil, limit: 1)` against stubs returning, in turn, 401, 410, and 503, each with body `{"error":{"message":"x"}}` | Thrown `Failure` equals `.unauthorized`, `.resyncRequired`, and `.http(503)` respectively; the JSON error body is discarded in all three cases — none of the thrown `Failure` values carries it — `ADHSyncAPITests.errorMapping`. |
| hub-client-sync-011 | maps-transport-errors | `pull(cursor: nil, limit: 1)` where `session.data(for:)` throws `URLError(.notConnectedToInternet)` | Thrown error is a `Failure.transport` (case match only; the associated string is `String(describing: error)` and is not asserted verbatim) — `ADHSyncAPITests.transportFailureMapping`. |
| hub-client-sync-012 | maps-non-http-response | `pull` or `push` where the underlying `URLResponse` is not an `HTTPURLResponse` | Thrown error is `Failure.transport("non-HTTP response")`. Not covered by an existing test, since `StubURLProtocol` always answers with an `HTTPURLResponse`. |
| hub-client-sync-013 | failure-is-equatable | Compare two `Failure.http(503)` values, and separately compare `Failure.unauthorized` against `Failure.resyncRequired` | `Failure.http(503) == Failure.http(503)` is `true`; `Failure.unauthorized == Failure.resyncRequired` is `false` — traced to `Failure: Error, Sendable, Equatable`; exercised implicitly by `ADHSyncAPITests.errorMapping`'s `#expect(throws: expected)`. |
| hub-client-sync-014 | unauthenticated-when-absent | `pull` or `push` where `credentials.currentCredentials()` returns `nil` | Captured request carries no `Authorization` header. Not covered by an existing test, since every case in `ADHSyncAPITests` constructs `InMemoryCredentialStore` with a non-`nil` credential. |
| hub-client-sync-015 | token-storage-and-lifetime-delegated, failure-excludes-credential | Inspect the `Failure` values thrown during `errorMapping`/`transportFailureMapping`, and inspect `ADHSyncAPI`'s stored properties | Neither thrown `Failure` case nor any `ADHSyncAPI` property holds the bearer token string; `Credentials`'s `description` prints `"<redacted>"` in place of the token when interpolated — traced to `Auth/Credentials.swift`'s `CustomStringConvertible` conformance, and to `ADHSyncAPI`'s three stored properties, none of which is a bare token. |
| hub-client-sync-016 | no-internal-serialization | Inspect the declaration of `ADHSyncAPI` | It has only `let` stored properties and no lock, queue or actor, so concurrent `pull` calls share no mutable state. An inspection check, not covered by an existing test. |
| hub-client-sync-017 | no-local-persistence | Two sequential `pull` calls against stubs returning different bodies each time | Each call returns exactly the body from its own stub response; no value from the first call is reused or cached by the second. Not covered by an existing test. |
| hub-client-sync-018 | stream-http-method-and-path, stream-device-id-query-item, stream-timeout, stream-bearer-attached | `stream(deviceId: "dev-1")` against a stubbed session | Captured request is a `GET` to `sync/stream?deviceId=dev-1` with `Accept: text/event-stream`, a 90 s timeout and the bearer header; with `deviceId: nil` there is no query item. |
| hub-client-sync-019 | stream-signals, stream-clean-finish | A 200 response whose body is `event: stale`, a blank line, `event: ready`, a blank line | The stream yields `.stale` then `.ready` and finishes without an error. |
| hub-client-sync-020 | stream-status-mapping | Stream responses with 401, 410, 503 and 204 | `Failure.unauthorized`, `Failure.resyncRequired`, `Failure.http(503)` and `Failure.http(204)` respectively. |
| hub-client-sync-021 | reader-line-feed, reader-field-parse, reader-flush | Feed `:ping`, `event: stale`, `data: {}`, an empty line | One `.stale`; the comment and data lines yield nothing; CRLF endings behave the same. |
| hub-client-sync-022 | reader-finish, reader-feed-text | `feed(text: "event: stale\r\n\r\nevent: ready")` then `finish()` | `feed(text:)` returns `[.stale]`; `finish()` returns `.ready`. |
| hub-client-sync-023 | reader-feed-text | `feed(text: "event: st")` then `feed(text: "ale\n\n")`, then `finish()` | The second call returns `[.stale]`; nothing else is yielded. |
| hub-client-sync-024 | reader-feed-text | `feed(text: "event: stale\r")` then `feed(text: "\nevent: ready\r\n\r\n")` | One block whose later event name wins: `[.ready]` only. Treating the split CRLF as two breaks would end the block early and also yield `.stale`. |
| hub-client-sync-025 | reader-finish, reader-feed-text | `feed(text: "event: ready")` (no terminator) then `finish()` | `feed(text:)` returns `[]`; `finish()` returns `.ready`. |
| hub-client-sync-026 | stream-signals | Bytes of `: open\r\n\r\nevent: stale\r\ndata: {}\r\n\r\n` arrive and the connection stays open | `.stale` is yielded before any more input or the end of the stream; `event: ready`, `data: {}` and a blank line arriving later yield `.ready` the same way. |
## Edge Cases

- **Nil cursor (first sync).** Input: `pull(cursor: nil, limit: N)`. The
  `cursor` query item is omitted entirely rather than sent as an empty or
  placeholder value. MUST — `pull-cursor-omitted-when-nil`,
  `ADHSyncAPITests.pullFirstSync`.
- **Empty-string cursor.** Input: `pull(cursor: "", limit: N)`. Because
  `""` is non-`nil`, it is sent as `cursor=` (an empty query value) rather
  than being treated as equivalent to `nil`. Current behavior —
  `pull-cursor-query-item-verbatim`; a port MAY treat `""` as `nil`.
- **Non-positive or oversized `limit`.** Input: `limit` of `0`, a negative
  number, or `Int.max`. `pull` performs no local validation or clamping;
  `String(limit)` is sent to the server unmodified, and any resulting
  rejection surfaces through the ordinary status-mapping path
  (`maps-other-status-to-http`). Current behavior of
  `pull-limit-query-item`; no client-side bound exists in the source, and a port MAY clamp.
- **Concurrent calls on one instance.** Two or more `pull`/`push` calls
  issued concurrently on the same `ADHSyncAPI` value proceed independently;
  `ADHSyncAPI` has no shared mutable state to race on, and it enforces no
  ordering between the calls' completions. MUST — `no-internal-serialization`.
- **Missing or revoked credential.** Input: `credentials.currentCredentials()`
  returns `nil` (no token available), or returns a token the server no
  longer honors. The former sends the request unauthenticated; the latter
  is indistinguishable from any other `401` at this layer — both resolve
  through the server's response, mapped to `Failure.unauthorized`. MUST —
  `unauthenticated-when-absent`, `maps-401-to-unauthorized`.
- **Resync required.** Input: server responds `410`. `pull`/`push` throw
  `Failure.resyncRequired` and perform no local resync themselves — that
  policy belongs to the caller (the `SyncEngine` in [adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044)).
  MUST — `maps-410-to-resync-required`.
- **Unreachable server / offline device.** Input: `session.data(for:)`
  throws (verified in source with `URLError(.notConnectedToInternet)`).
  The call throws `Failure.transport(String(describing: error))`; no retry
  is attempted by `ADHSyncAPI` itself. MUST —
  `maps-transport-errors`, `ADHSyncAPITests.transportFailureMapping`.
- **Task cancellation mid-request.** Input: the calling `Task` is cancelled
  while `session.data(for:)` is in flight. `URLSession` surfaces this as a
  thrown error (typically `URLError(.cancelled)`), which `pull`/`push` catch
  through the same generic `catch` as any other transport error and
  rethrows as `Failure.transport(String(describing: error))`; a caller
  cannot distinguish a user-cancelled request from any other transport
  failure except by inspecting that description string, which is not
  documented as a stable format. Current behavior — `maps-transport-errors`
  (the same code path; see the cancellation Design Decision for why it is
  not a distinct `Failure` case).
- **Non-HTTP response.** Input: the `URLResponse` returned by
  `session.data(for:)` cannot be cast to `HTTPURLResponse`. `pull`/`push`
  throw `Failure.transport("non-HTTP response")`. MUST —
  `maps-non-http-response`.
- **Stream closed by the server.** Input: the connection ends after the last event with no terminal event. `stream(deviceId:)` finishes cleanly; reconnecting is the caller's policy. MUST — `stream-clean-finish`.
- **A long-lived stream.** Input: the server keeps the connection open for minutes and sends `stale` blocks as changes land. Each signal is yielded when its block's blank line arrives, not when the server hangs up; reading lines through a reader that drops empty lines would deliver nothing until the close. MUST — `stream-signals`.
- **Stream ends mid-block.** Input: the last event has no trailing blank line. The reader's `finish()` flushes it. MUST — `stream-signals`, `reader-finish`.
- **A line or a CRLF split across chunks.** Input: `event: st` then `ale\n\n`, or `event: stale\r` then `\n...`. The reader holds the partial line and the trailing CR between calls, so the line is read whole and the CRLF is one break. MUST — `reader-feed-text`.
- **Unknown stream events and comments.** Input: `:ping` comments, `event: other`, `data:` lines. None yields a signal. MUST — `reader-flush`, `reader-field-parse`.
- **Stream consumer cancelled.** Input: the consuming task is cancelled mid-read. The request task is cancelled and the stream finishes without an error. MUST — `stream-cancellation`, `stream-errors`.
- **Non-200 stream status.** Input: a `204` or `503` from `/sync/stream`. Both throw (`Failure.http`), because only `200` is success for the stream. MUST — `stream-status-mapping`.
- **Error body on a non-2xx, non-401, non-410 status.** Input: a `503`
  response body carrying a structured JSON error (as in
  `ADHSyncAPITests.errorMapping`'s `{"error":{"message":"x"}}` fixture).
  `Failure.http(503)` carries only the status code; the body is never read
  for these statuses. MUST — `maps-other-status-to-http`.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `baseURL` | `URL` | `DaemonContract.backendURL` | Base URL the two endpoint paths are appended to. Caller-overridable; tests override it implicitly by installing `StubURLProtocol` on the `session` instead. |
| `credentials` | `any CredentialProvider` | none (required) | Supplies the bearer token, read fresh via `currentCredentials()` on every request. The initializer requires a `CredentialProvider` conformer; omitting it fails to compile. |
| `session` | `URLSession` | `.shared` | The `URLSession` the requests are issued through. Defaults to `URLSession.shared` when the caller supplies none. |
| `deviceId` (stream parameter) | `String?` | none (required argument, may be `nil`) | Sent as the `deviceId` query item when non-`nil`; omitted when `nil`. |
| `cursor` (pull parameter) | `String?` | `nil` | Opaque, server-issued sync cursor; omitted from the query when `nil`. |
| `limit` (pull parameter) | `Int` | none (required) | Requested page size for `/sync/pull`; forwarded to the server without local validation. |
| `body` (push parameter) | `Data` | none (required) | Pre-encoded `SyncPushRequest` JSON; forwarded to the server without local validation. |

No environment variables or persisted settings keys are read by this source.

## Deep Linking

Not applicable: `ADHSyncAPI` is a headless wire client with no URL scheme or
app route of its own; its `baseURL`-relative paths (`sync/pull`, `sync/push`)
are HTTP API endpoints, not deep links.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none — hardcoded, not looked up by key) | `"non-HTTP response"` | Literal string embedded in `Failure.transport("non-HTTP response")`, produced when the response cannot be cast to `HTTPURLResponse`. It is English-only and not routed through any string catalog or localization mechanism. |

`Failure.transport(String(describing: error))`'s other payload comes from the
underlying `Error`'s own, unlocalized description — it is not authored by
`ADHSyncAPI` and carries whatever language `URLError`/`Error` produces.

## Accessibility Options

Not applicable: `ADHSyncAPI` has no visual surface, so it responds to none of
Reduce Motion, Increase Contrast, or Differentiate Without Color.

## Feature Flags

Not applicable: no flag key, feature-toggle field, or conditional gate
appears anywhere in `ADHSyncAPI.swift`; both `pull` and `push` are always
available.

## Analytics

Not applicable: no analytics event type, tracking call, or telemetry hook
appears anywhere in `ADHSyncAPI.swift`.

## Privacy

- **Data collected**: `ADHSyncAPI` does not collect data on its own; it
  forwards whatever `cursor`, `limit`, and pre-encoded `body` the caller
  supplies to `pull`/`push`, plus the bearer token obtained from the
  injected `CredentialProvider`'s `currentCredentials()`.
- **Storage**: `ADHSyncAPI` itself stores nothing — none of its three
  stored properties (`baseURL`, `credentials`, `session`) is a credential,
  cursor, or response body. Storage of the credential is entirely the
  injected `CredentialProvider`'s concern: `KeychainCredentialStore`
  persists it in the macOS Keychain until `clear()` is called;
  `InMemoryCredentialStore` holds it only for the process's lifetime
  (`Auth/CredentialStore.swift`).
- **Transmission**: The bearer token leaves the process on every
  `pull`/`push` call, as an `Authorization: Bearer <token>` header, over
  whatever scheme `baseURL` uses. `ADHSyncAPI` does not itself validate or
  reject a non-`https` `baseURL`, though its own default
  (`DaemonContract.backendURL`) is `https`. The push request body and the
  pull/push response bodies also cross the process boundary over that same
  connection; `ADHSyncAPI` adds no encryption of its own beyond what the
  transport (TLS, when `baseURL` is `https`) provides.
- **Retention**: Not applicable to `ADHSyncAPI` — it retains nothing after
  a call returns. Credential retention is the injected
  `CredentialProvider`'s policy (see Storage above); this source specifies
  no retention duration.

## Logging

Not applicable: no log, print, or diagnostic-emission call appears anywhere
in `ADHSyncAPI.swift`; every failure is communicated to the caller by
throwing a typed `Failure` value, never by writing to a log.

## Platform Notes

- **Apple / Swift** (source platform — `macOS 14.0` / `iOS 17.0`, one
  multi-destination target): `ADHSyncAPI.swift`
  (`packages/apple/AgenticDeveloperHubClient/Sources/Sync/ADHSyncAPI.swift`)
  and `SyncStreamReader.swift` (the SSE line reader and `SyncStreamSignal`, same folder) with their tests, `ADHSyncAPITests.swift`, `SyncStreamReaderTests.swift`
  (`.../Tests/AgenticDeveloperHubClientTests/`, using `StubURLProtocol`).
  Built on `URLSession`/`async`/`await` directly, importing
  `FoundationEssentials` where available
  (`#if canImport(FoundationEssentials)`), a `Sendable` value type, and the
  sibling `CredentialProvider`/`Credentials` types under `Auth/`.
- **Compose** (Android/Kotlin): start from `OkHttpClient` (or Ktor's
  `HttpClient`) for the two requests, a pair of `kotlinx.coroutines`
  `suspend fun`s mirroring `pull`/`push`, and a sealed interface
  (`Unauthorized` / `ResyncRequired` / `Http(code: Int)` /
  `Transport(message: String)`) matching `Failure`'s four cases exactly.
  Read the bearer token from an injected credential interface on every
  call — the same way `credentials.currentCredentials()` is read fresh
  on each call — rather than capturing it once at construction.
- **React/Web**: start from `fetch` (or the project's existing HTTP
  wrapper) with two `async` functions mirroring `pull`/`push`, a
  discriminated union mirroring `Failure` (`{ kind: "unauthorized" }`,
  `{ kind: "resyncRequired" }`, `{ kind: "http", status: number }`,
  `{ kind: "transport", message: string }`), and a credential accessor
  called at request time rather than captured once.
- **SwiftUI**: no UI layer; `ADHSyncAPI` is not a view.
- **AppKit / UIKit**: no UI layer; both AppKit and UIKit hosts consume the same
  `AgenticDeveloperHubClient` package target unmodified.
- **WinUI 3**: start from `System.Net.Http.HttpClient` for the two calls
  (`GetAsync("sync/pull?...")`, `PostAsync("sync/push", ...)`), reaching for
  `System.Text.Json` only if a port chooses to decode — this source does
  not — and `Task`/`async`/`await` for the asynchronous surface. Model
  `Failure` as four small exception types or a discriminated result
  (`UnauthorizedSyncException`, `ResyncRequiredSyncException`,
  `HttpSyncException(int statusCode)`, `TransportSyncException(string message)`)
  thrown from the two methods. Read the bearer token from an injected
  `ICredentialProvider.CurrentCredentials()` on every request — never
  cached on the client object, mirroring `credentials.currentCredentials()`
  being called on each call rather than once in the constructor — and
  attach it via
  `request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token)`.
  Credential storage (a DPAPI-backed store, mirroring
  `KeychainCredentialStore`) belongs to whatever `ICredentialProvider`
  implementation a Windows port pairs with this client, not to the client
  itself.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubClient/Sources/Sync/ADHSyncAPI.swift` | confirmed (2.1.0) |
| apple | `packages/apple/AgenticDeveloperHubClient/Tests/AgenticDeveloperHubClientTests/ADHSyncAPITests.swift` | confirmed (2.1.0) |
| apple | `packages/apple/AgenticDeveloperHubClient/Tests/AgenticDeveloperHubClientTests/TestSupport.swift` | confirmed (2.1.0) |
| apple | `packages/apple/AgenticDeveloperHubClient/Sources/Sync/SyncStreamReader.swift` | confirmed (2.1.0) |

## Design Decisions

- **Decision**: `Failure.http(Int)` carries only the numeric status code,
  never the response body.
  **Rationale**: the status mapping discards `data` for every branch except
  `200...299`. `ADHSyncAPI`'s own doc comment scopes its job narrowly to
  "URLs, auth, and HTTP error mapping," not error-body diagnostics — a
  caller that needs the server's structured error detail (as
  `ADHSyncAPITests.errorMapping`'s `{"error":{"message":"x"}}` stub
  happens to include) cannot get it from this type; it would need its own
  additional read of the response.
  **Approved**: pending

- **Decision**: `ADHSyncAPI` performs no retry, backoff, or timeout
  customization of its own.
  **Rationale**: every call is a single attempt. The type's doc comment
  scopes it to URLs, auth, and error mapping only; the sibling
  [adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044) ingredient's `SyncEngine` — not this type — owns
  retry, backoff, and treating `resyncRequired`/`unauthorized` as
  engine-level pause/reset triggers.
  **Approved**: pending

- **Decision**: the bearer credential is read via
  `credentials.currentCredentials()` on every call, never
  captured once at `init`.
  **Rationale**: `CredentialProvider`'s own doc comment states this is
  deliberate — a token rotation (a refresh, or a freshly issued API token)
  takes effect on the very next call with no need to rebuild the client.
  **Approved**: pending

- **Decision**: an absent credential (`currentCredentials() == nil`) sends
  the request unauthenticated rather than failing locally.
  **Rationale**: `ADHSyncAPI` has no opinion on whether a given endpoint
  requires authentication; letting the server answer (typically `401`,
  mapped to `Failure.unauthorized`) keeps that policy in one place instead
  of duplicating it client-side.
  **Approved**: pending

- **Decision**: `baseURL` is caller-overridable with no scheme validation —
  a non-`https` value is not rejected.
  **Rationale**: `ADHSyncAPITests` substitutes `StubURLProtocol` rather
  than a real host, which requires an overridable `baseURL`; the type's
  own default (`DaemonContract.backendURL`) is `https`. Enforcing TLS
  inside `ADHSyncAPI` would duplicate what `must-require-tls-1-2-minimum` in [adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af) already
  expects of any production caller while blocking the test seam this type
  is built around.
  **Approved**: pending


- **Decision**: cancellation is not a distinct `Failure` case; it arrives as
  `Failure.transport` like any other error from the underlying call.
  **Rationale**: `Failure` is kept to the four outcomes the sync engine acts on
  (`unauthorized`, `resyncRequired`, `http`, `transport`), and the type's scope is URLs,
  auth and status mapping. A caller that must tell a cancelled request apart can only
  inspect the unstable description string; a port MAY add a `cancelled` case.
  **Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| if-frontmatter-complete ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-behavioral-requirements ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-test-vectors ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-platform-notes ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-design-decisions ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-compliance ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-change-history ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | security |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | partial | security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | privacy-and-data |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

`must-require-tls-1-2-minimum` is `partial`: the default `baseURL` is `https`, but
`ADHSyncAPI` does not itself reject a caller-supplied non-`https` value (see
Design Decisions). `should-keep-access-tokens-short-lived` is `partial`: `ADHSyncAPI` neither
issues nor refreshes tokens nor enforces a lifetime — that is fully delegated
to the injected `CredentialProvider`, and neither `CredentialStore.swift` nor
`Credentials.swift` defines an expiry or rotation policy for the `jwt` kind.
`must-use-platform-secure-storage` is `passed` on the basis that `ADHSyncAPI` persists
nothing itself and delegates all storage to the `CredentialProvider`
(`KeychainCredentialStore` is Keychain-backed). `should-retry-transient-failures` is
`partial`: failures are always surfaced as a typed `Failure`, but no retry of
a transient failure is attempted at this layer (delegated to the caller).
`should-make-operations-safe-to-repeat` is `partial`: `push` forwards the caller's body
verbatim with no idempotency key or dedup logic of its own; the opId-based
idempotency [adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044) describes is enforced by the caller's
`SyncEngine`, not by this transport. `must-unit-test-business-logic` is `partial`:
`ADHSyncAPITests` covers the pull/push request shape and the three explicit
status mappings plus one transport failure, but not the nil-credential path,
the non-HTTP-response path, or the default `baseURL`/`session` values (see
Conformance Test Vectors 001, 002, 006, 012, 014, 016, and 017, none of which
cite an existing test).

`should-fail-gracefully-in-production-loudly-in-debug` is `partial`: failures surface as typed values, but `ADHSyncAPI` makes a single attempt with no retry, so tolerance of a transient fault is delegated to the caller. `must-leave-consistent-state-on-timeout` is `partial`: no timeout is set beyond the `URLSession` default, matching the Design Decision that this type performs no timeout customization.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.1.0 | 2026-11-29 | Mike Fullerton | Add the /sync/stream wake-up stream (stream(deviceId:)) and SyncStreamReader / SyncStreamSignal. |
| 2.0.0 | 2026-11-14 | Mike Fullerton | Restore requirements lost in the lint pass: default-session, credentials-conformer-required |
| 1.0.0 | 2026-09-23 | Claude Sonnet 5 | Initial creation |
