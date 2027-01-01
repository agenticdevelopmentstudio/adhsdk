---
id: 9c6338b6-9a7a-4692-8164-a75800875031
title: "Chat Coordinator"
type: ingredient
version: 2.1.1
status: review
language: en
created: 2026-09-23
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Actor that lazily creates one adh conversation, posts messages with no history, and translates the SSE reply stream into InboundEvent values."
platforms:
  - swift
  - macos
  - ios
tags:
  - chat
  - backend
  - networking
  - streaming
  - logic
depends-on: []
related:
  - 447d0e33-c66e-4bf9-8511-e7823bdbcf9b
references: []
approved-by: ""
approved-date: ""
---

# Chat Coordinator

## Overview

`PersonaChatCoordinator` is the Apple implementation of the
`persona-chat-coordinator` ingredient of the persona-chat ([adhsdk.ingredient.chat.modes.persona-chat](cookbook:447d0e33-c66e-4bf9-8511-e7823bdbcf9b)) recipe: a `Backend`-conforming actor that
turns a chat UI's `send`/`inboundEvents` contract into calls against adh's
chat API. adh orchestrates the turn — it resolves the persona from its slug,
assembles the prompt, reads and writes history, calls the provider, and
streams the reply — so the coordinator itself holds no history, no prompt,
and no credentials of its own (a host supplies them through an `Authorize` closure or a `PersonaChatCredentials` source). When the host gives it a `deviceID` and a `deviceTools` handler, it also answers the persona's `device_tool_call` events: it runs the tool beside the stream and posts the result to adh's `tool_results` endpoint. With a `deviceDelegate` handler it also answers `device_delegate` events, running a delegated role's task on this device and posting the role's answer, with the usage it reports, to the same endpoint. It lazily creates one adh conversation per instance,
posts each outgoing message with no history attached, and translates the
resulting Server-Sent Events stream (`open`, `status`, `token`,
`tool_call_started`, `tool_call_completed`, `device_tool_call`, `device_delegate`, `done`, `error`) into
`InboundEvent` values a consumer such as `ChatViewModel` can render.

`SSEParser` is its private, single-purpose collaborator: an incremental
reader that turns raw byte chunks into complete `event:`/`data:` blocks,
buffering across chunk boundaries so a block split mid-word or
mid-separator is never truncated or duplicated.

## Behavioral Requirements

### Sending a message

- **send-returns-local-id-immediately**: `send(text:attachments:)` MUST
  return a freshly generated `localID` (a `UUID` string) as soon as the
  turn's `Task` has been created and adopted by `TurnControl`, without
  waiting for any network request or reply; the reply arrives later on
  `inboundEvents`.
- **no-history-in-request**: The JSON body posted to
  `.../conversations/<id>/messages` MUST contain exactly one field,
  `message`, set to the text passed to `send` — no prior conversation
  history is ever included — plus `device_id` only when
  `options.deviceID` is set (see the Device tools requirements).
- **attachments-unsupported**: `send` MUST throw
  `PersonaChatError.attachmentsUnsupported` and MUST NOT perform any network
  request when `attachments` is non-empty.
- **destroyed-rejects-send**: `send` MUST throw `PersonaChatError.destroyed`
  and MUST NOT perform any network request once `destroy()` has been called.
- **local-typing-noop**: `setLocalTyping(_:)` MUST return successfully
  without performing any action or emitting any event, because adh has no
  channel for reporting the local participant's typing state.
- **widget-response-unsupported**: `submitWidgetResponse(_:)` MUST always
  throw `PersonaChatError.widgetsUnsupported`; the coordinator supports no
  interactive widgets.
- **message-encode-failure-swallowed**: NEEDS REVIEW: Not implemented in source. `request.httpBody = try? JSONEncoder().encode(SendMessageBody(message: text))` discards an encoding failure, so `runTurn` would send a bodyless POST; no behavior or test defines this case (see Design Decisions).

### Conversation management

- **conversation-lazy-creation**: The coordinator MUST NOT make any network
  request when constructed; it MUST create the backing adh conversation only
  on the first call to `send` that reaches `ensureConversation()`.
- **conversation-reuse**: Once `ensureConversation()` has successfully
  returned a conversation id for a `PersonaChatCoordinator` instance, every
  subsequent turn MUST reuse that same id rather than creating a new
  conversation.
- **model-override**: The conversation-creation body MUST include a `model`
  field set to `options.model` when it is non-`nil`; when `options.model` is
  `nil`, the synthesized `Encodable` conformance MUST omit the `model` key
  entirely (Swift's compiler-generated `encodeIfPresent` behavior for an
  `Optional` stored property) rather than encoding it as JSON `null`.
- **conversation-creation-failure-status**: `ensureConversation()` MUST
  throw `PersonaChatError.conversationFailed(status:)` when the
  conversation-creation response's status code is outside `200..<300`.
- **conversation-creation-failure-reported-as-message-failure**: A failure
  raised by `ensureConversation()` MUST surface as
  `InboundEvent.messageFailed(localID:, reason:)` for the `localID` of the
  `send` call that triggered it, never as a `transportError` — nothing
  reached adh, so it is the message's failure, not the transport's.

### Status reporting

- **turn-status-thinking-on-start**: Every turn MUST report
  `TurnStatus.thinking` before any network request for that turn begins.
- **turn-status-responding-on-first-token**: The coordinator MUST report
  `TurnStatus.responding` exactly once per turn, at the first `token` block
  received, and MUST NOT report it again for later tokens in the same turn.
- **turn-status-retrying-on-server-signal**: A `status` SSE block whose
  decoded `phase` is exactly `"retrying"` MUST cause the coordinator to
  report `TurnStatus.retrying`; any other or undecodable `phase` value MUST
  produce no status report.
- **turn-status-cleared-on-exit**: Every turn MUST report a `nil` status
  exactly once when it ends, regardless of whether it committed, failed, or
  was cancelled.
- **status-dual-channel**: Every status transition MUST be reported through
  both the `onStatus` callback (when supplied) and an
  `InboundEvent.statusChanged` event on `inboundEvents`, callback first.
- **status-kind-mapping**: `statusChanged`'s `ChatStatus.kind` MUST map
  `TurnStatus.thinking` to `ChatStatusKind.think`, `.responding` to
  `.respond`, and `.retrying` to `.retry` via `ChatStatusKind.init(_:)`; a
  `nil` `TurnStatus` MUST produce a `nil` `ChatStatus`.
- **status-words-always-nil**: Every `ChatStatus` the coordinator constructs
  MUST leave `words` at its default of `nil` — the coordinator never
  supplies its own present/past word pairs, leaving status vocabulary to the
  consuming application.
- **status-not-a-transcript-event**: A `statusChanged` event, including
  `retrying`, MUST NOT be represented as a `Message`, a `draftUpdated`, or
  any other transcript-shaped event.

### Streaming translation

- **draft-accumulates-full-text**: Each `draftUpdated` event MUST carry the
  entire accumulated reply text so far — every `token` fragment received in
  the turn, concatenated in arrival order — never just the newest fragment.
- **heartbeat-dropped**: An `open` SSE block MUST produce no event of any
  kind; it is a connection heartbeat, not a transcript event.
- **unknown-events-ignored**: An SSE block whose `event` is not one of
  `open`, `status`, `token`, `tool_call_started`, `tool_call_completed`,
  `done`, or `error` MUST be ignored, and block processing MUST continue
  with the next block.
- **malformed-token-fallback**: A `token` block whose `data` fails to decode
  as `TokenPayload`, or whose `text` field is absent, MUST be treated as an
  empty-string fragment rather than aborting the turn.
- **commit-once**: A `done` block MUST cause the coordinator to emit exactly
  one `messageReceived` event carrying the full accumulated text, followed
  immediately by exactly one `draftCleared` event, and MUST end the turn as
  committed. This MUST occur even when the accumulated text is empty (an
  empty reply still commits, so the transcript records that the turn
  happened).
- **received-message-shape**: The `Message` committed on `done` MUST have
  `id: nil`, a freshly generated `localID` (independent of the `send`
  call's own `localID`), `senderID` equal to `participantID`, `timestamp`
  set to the commit time, empty `attachments`, and `deliveryStatus:
  .delivered`.
- **no-commit-on-abort**: If the SSE body ends — successfully or by
  throwing — before a `done` or `error` block is seen, the coordinator MUST
  NOT emit a `messageReceived` event, but MUST still emit a `draftCleared`
  event so no half-typed draft is left on screen.
- **in-band-error-terminal**: An `error` block MUST end the turn as not
  committed and MUST emit `messageFailed(localID:, reason:)`, with `reason`
  taken from the block's decoded `message`, or `"Chat failed."` when the
  payload does not decode. A `2xx` HTTP status on the message request MUST
  NOT be treated as evidence the turn succeeded — adh answers `200` and
  reports failure in-band.
- **transport-error-on-stream-failure**: If reading the SSE body throws for
  a reason other than the coordinator having been destroyed, the coordinator
  MUST emit `transportError(message:)` with the underlying error's
  description (or a fallback string). If `control.destroyed` is `true`
  when the throw is caught, no `transportError` MUST be emitted for it.
- **error-description-prefers-persona-chat-error**: `describe(_:fallback:)`
  MUST return `PersonaChatError.description` for a `PersonaChatError`, MUST
  return `fallback` for a `CancellationError`, MUST return `(error as
  NSError).localizedDescription` for any other error when that string is
  non-empty, and MUST return `fallback` when it is empty.

### Tool call correlation

- **tool-call-opened**: A `tool_call_started` block MUST emit
  `commandInvoked` carrying a freshly generated invocation `id`,
  `commandName` and `argumentsJSON` taken from the payload (`arguments`
  defaults to an empty string when absent), `invokerID` equal to
  `participantID`, `invokerKind: .other`, and `requestedAt` set to the time
  the block was processed. A block that fails to decode MUST produce no
  event.
- **tool-call-ids-distinct**: Two invocations of the same `commandName`
  within a turn MUST receive distinct `id` values.
- **tool-call-closed**: A `tool_call_completed` block MUST be correlated to
  the oldest still-open invocation sharing its `commandName` (first-in,
  first-out per command name), consuming that invocation; it MUST emit
  `commandCompleted` with that invocation's `id` as `result.invocationID`,
  `ok` taken from the payload, `resultJSON` set to the payload's `result`
  (or `""` if absent) when `ok` is `true` and `nil` when `ok` is `false`,
  `errorMessage` set to `nil` when `ok` is `true` and to the payload's
  `result` (or `""` if absent) when `ok` is `false`, and `completedAt` set
  to the time the block was processed. A completion whose `commandName` has
  no open invocation MUST produce no event — it is dropped rather than
  invented.
- **tool-payloads-excluded-from-draft**: `tool_call_started` and
  `tool_call_completed` blocks MUST NOT contribute any text to
  `draftUpdated` or to the committed `Message`; only `token` block text is
  accumulated.
- **open-invocations-cleared-per-turn**: `openInvocations` MUST be cleared
  at the end of every turn, so an invocation left open by an aborted turn
  can never be matched to a `tool_call_completed` block belonging to a
  later turn.

### Cancellation and destruction

- **destroy-cancels-and-closes**: `destroy()` MUST cancel the coordinator's
  in-flight turn (if any) and every device tool still running, MUST emit exactly one `draftCleared` event for
  `participantID`, and MUST finish `inboundEvents` — all synchronously,
  without the caller awaiting anything.
- **destroy-idempotent-flag**: After the first call to `destroy()`,
  `destroyed` MUST read `true` for the remaining lifetime of the
  coordinator.
- **destroy-nonisolated**: `destroy()` MUST be callable synchronously from
  any isolation context — including a `deinit` or a SwiftUI
  `onDisappear` — without first hopping onto the coordinator's actor, so a
  `send` already queued on the actor cannot start a new turn after the
  caller believes the coordinator is gone.
- **device-tool-owned-by-control**: Each device tool MUST run as a task the
  turn control owns, recorded under its lock as it is created and released
  when it finishes. A call that arrives after `destroy()` MUST NOT start a
  task. A tool that finishes after `destroy()`, or whose task was cancelled,
  MUST NOT post its result: the host believes the conversation is gone, and
  the post would carry the user's credentials. A delegation is the one
  exception, for its usage only (device-delegate-usage-outlives-destroy).
- **turn-control-thread-safe**: The in-flight turn reference, the running
  device tools and the destroyed flag MUST be readable and writable from any isolation context without
  awaiting, and every access MUST be serialized, so `destroy()` cancels
  synchronously. The mechanism is in Design Decisions and Platform Notes.

### Concurrency and isolation

- **coordinator-state-isolation**: The coordinator's turn state
  (`conversationID`, `openInvocations`) MUST only ever be mutated by one call
  at a time, while `inboundEvents`, `participantID`, `conversationsURL` and
  the turn control MUST be safe to touch synchronously from any context.
  `PersonaChatCoordinator` achieves this as an `actor` with those members
  `nonisolated` (see Platform Notes).
- **authorize-injected**: The coordinator MUST attach no credentials of its
  own. Every outgoing `URLRequest` MUST be passed through the
  caller-supplied `Authorize` closure, and the coordinator MUST hold no
  host, credential, or session state beyond `options` and that closure.
- **authorize-is-sendable**: `Authorize` MUST be declared `@Sendable
  (URLRequest) async throws -> AuthorizedResponse`, so a host's
  implementation MUST be safe to invoke from the coordinator's actor
  context without additional synchronization supplied by the coordinator.
- **concurrent-turns**: NEEDS REVIEW: Not implemented in source. `TurnControl` tracks one task and `ensureConversation()` is reentrant across `await`, so overlapping `send()` calls have no defined behavior and no test (see Design Decisions).

### Device tools

- **device-id-in-send-body**: When `options.deviceID` is non-`nil`, the message body MUST carry it as `device_id` (snake_case); when it is `nil` the key MUST be omitted. Sending it is what makes adh offer device tools to the persona.
- **device-tool-call-dispatch**: A `device_tool_call` SSE block MUST decode to a `DeviceToolCall` and be dispatched off the stream's read loop, so a slow tool does not stall the reply. A block that does not decode MUST be ignored, since there is no call id to answer.
- **device-tool-call-decoding**: `DeviceToolCall` MUST accept both `callId`/`requiresApproval` and `call_id`/`requires_approval`, MUST default `arguments` to the empty string and `requiresApproval` to `false`, and MUST fail to decode without a call id or `name`.
- **device-tool-result-post**: The result MUST be posted as JSON to `<baseURL>/v1/chats/<id>/tool_results` with body `{"call_id": ..., "result": {"ok", "data"?, "error"?, "code"?}}`, through the injected `Authorize`. A failed post MUST be dropped, because adh settles an unanswered call itself, but MUST NOT be silent: a non-2xx reply MUST be logged with its status and the start of its body, and a transport error with its description (see Logging).
- **device-tool-no-handler**: With no `deviceTools` handler set, every call MUST be answered with a failure whose code is `no_handler`.
- **device-delegate-dispatch**: A `device_delegate` SSE block MUST decode to a `DeviceDelegateCall` (`callId`/`call_id`, `role`, `providerKind`/`provider_kind`, `model`, `task`; a missing call id or provider kind fails to decode, while a missing, null or non-string `role`, `model` or `task` MUST decode as the empty string, since a call id is enough to answer) and be dispatched off the read loop to `options.deviceDelegate`, as a task the turn control owns exactly like a device tool (device-tool-owned-by-control). A block that does not decode MUST be ignored and logged (see Logging). The `deviceTools` handler MUST NOT answer a delegation.
- **device-delegate-no-handler**: With no `deviceDelegate` handler set, every delegation MUST be answered with a failure whose code is `no_handler`.
- **device-delegate-result-post**: The answer MUST be posted to the same `<baseURL>/v1/chats/<id>/tool_results` route, with the same body, limits and logging as a device tool result, plus `usage` when the answer carries entries: an array of at most 32 snake_case objects (`provider_kind`, `model`, `input_tokens`, `output_tokens`, and `role`, `cache_read_tokens`, `cache_write_tokens`, `reasoning_tokens`, `partial` when set). Entries past 32 MUST be folded in rather than dropped, so the spend is kept: each is summed, count by count (capped at 10,000,000), into the last of the first 32 with the same provider kind and model, or into the 32nd when none has them, and the fold is logged (see Logging). A successful answer's data MUST be `{"text": <answer>}`, which `DeviceDelegateAnswer.answer(text:usage:)` builds. A `result_too_large` fallback MUST still carry the usage, since the tokens were spent. A device tool result MUST NOT carry `usage`, because adh refuses it on a tool call.
- **device-delegate-usage-outlives-destroy**: The tokens a delegation spent are recorded even when the coordinator is gone. A delegation whose handler returns after `destroy()`, or whose task was cancelled, MUST NOT post its answer, but when the answer carries usage it MUST post a failure with code `cancelled` carrying that usage, under the same limits as any usage. The post is best effort: it MUST NOT be aborted by the cancellation, MUST NOT delay `destroy()` or block teardown, and a failure is logged like any other post. With no usage nothing is posted.
- **device-delegate-usage-limits**: Each usage entry MUST be brought within adh's `tool_results` schema before it is posted, because adh refuses the whole post, answer included, over one bad entry: token counts clamped to 0 through 10,000,000, `model` trimmed and cut to 200 UTF-16 code units, and a `role` that does not match `^[a-z][a-z0-9_-]{0,31}$` left out, so adh fills in the delegation's role. An entry whose provider kind is not `openai`, `anthropic` or `gemini`, or whose model is empty once trimmed, MUST be dropped and the drop logged (see Logging).
- **device-tool-result-limits**: `error` MUST be truncated to 4000 and `code` to 64 UTF-16 code units, the unit adh's zod validator counts (JavaScript string length), on a character boundary so no surrogate pair or grapheme is split. When the serialized result exceeds 65,536 bytes, or `dataJSON` is not valid JSON, the coordinator MUST post a failure with code `result_too_large` instead of leaving the persona waiting.

### SSEParser

- **sse-block-boundary**: `SSEParser.consume(_:)` MUST buffer partial input
  across calls and only yield a block once a complete `\n\n` separator has
  been seen, so a block split across chunk boundaries — mid-word or
  mid-separator — is neither truncated nor duplicated.
- **sse-default-event-name**: A block with no `event:` line MUST be treated
  as `event: "message"`.
- **sse-comments-ignored**: Within a block, a line that is neither
  `event:`-prefixed nor `data:`-prefixed (including a `:` comment, an
  `id:` line, or a `retry:` line) MUST be ignored; multiple `data:` lines
  MUST be joined with `\n` in encounter order.
- **sse-single-leading-space-stripped**: A `data:` line's value MUST have
  at most one leading space stripped (the SSE convention), never every
  leading space.
- **sse-invalid-utf8-dropped**: A block whose raw bytes cannot be decoded
  as UTF-8 text, or that decodes to an empty string, MUST be silently
  dropped and MUST NOT be yielded from `consume(_:)`.

### Side effects, persistence, and defaults

- **network-only-side-effect**: The coordinator's only side effect MUST be
  network I/O performed through the injected `Authorize` closure — a `POST`
  to `<baseURL>/v1/chats`, a `POST` to
  `<baseURL>/v1/chats/<id>/messages`, and, for each device tool call, a `POST` to `<baseURL>/v1/chats/<id>/tool_results`. Apart from the log
  entries for a refused or failed result post, it MUST NOT read or write
  the file system, spawn a process, or post a system notification.
- **no-persistent-storage**: The coordinator MUST NOT write any state to
  disk. `conversationID` and `openInvocations` MUST exist only in actor
  memory for the lifetime of the `PersonaChatCoordinator` instance, and
  MUST be lost when the instance is deallocated.
- **default-authorize-factory**: The module MAY provide
  `urlSessionAuthorize(session:)`, a default `Authorize` built on
  `URLSession.bytes(for:)` that forwards each completed line (through its
  trailing `\n`, plus any final partial line at stream end) to the caller
  as one `Data` chunk. Called with no token source it attaches no credentials.
- **credentials-init**: `PersonaChatCoordinatorOptions.init(personaSlug:baseURL:credentials:session:...)` MUST build the `Authorize` from a `PersonaChatCredentials` source (declared in the SDK target so it stays Foundation-only; the HubAuth target adapts a `CredentialProvider`), asking it for `bearerToken()` on every request and setting `Authorization: Bearer <token>` when it returns one, and sending the request unauthenticated when it returns `nil`. `urlSessionAuthorize(session:bearerToken:)` is the underlying factory.
- **credential-provider-adapter**: A host using the hub's `CredentialProvider` MUST adapt it through `CredentialProviderChatCredentials` (HubAuth), whose `bearerToken()` MUST return `provider.currentCredentials()?.token`, read fresh on each call and `nil` when the provider holds no credential.

## Appearance

Not applicable — this is a non-UI actor (a backend coordinator), not a
visual component.

## States

Not applicable — this is a non-UI actor (a backend coordinator), not a
visual component. Its runtime phases (`TurnStatus.thinking` /
`.responding` / `.retrying`, and the `destroyed` flag) are specified under
Behavioral Requirements, not here.

## Accessibility

Not applicable — this is a non-UI actor (a backend coordinator), not a
visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected | Verification |
|----|-------------|-------|----------|--------------|
| pcc-001 | conversation-lazy-creation | Coordinator constructed; no `send()` called | Zero HTTP requests recorded — `test_pcc001_lazyConversation_constructedCoordinatorMakesNoRequests` | tested |
| pcc-002 | conversation-reuse | `send("one")`, wait for the turn to reach 4 events, then `send("two")` | Exactly 1 request to `/conversations`, 2 requests to `/messages` — `test_pcc002_conversationReuse_twoSendsShareOneConversation` | tested |
| pcc-003 | no-history-in-request | `send(text: "hello", attachments: [])` | POST body to `/messages` has JSON keys exactly `["message"]`, `message == "hello"` — `test_pcc003_noHistory_requestCarriesOnlyTheNewMessage` | tested |
| pcc-004 | draft-accumulates-full-text | SSE `token("Hel")`, `token("lo")`, `done` | `draftUpdated.text` sequence is `["Hel", "Hello"]`, not `["Hel", "lo"]` — `test_pcc004_accumulate_draftsCarryTheWholeTextSoFar` | tested |
| pcc-005 | commit-once | Same stream as pcc-004 | Exactly one `messageReceived` with `text == "Hello"`, followed by a `draftCleared`; the commit event precedes the clear event — `test_pcc005_commitOnce_oneMessageThenTheDraftClears` | tested |
| pcc-006 | no-commit-on-abort, transport-error-on-stream-failure | Stream yields `token("par")` then the body throws mid-turn (a network error) instead of `done` or `error` | No `messageReceived`; a `draftCleared` and a `transportError` are both emitted — `test_pcc006_noCommitOnAbort_truncatedReplyDoesNotCommit` | tested |
| pcc-007 | heartbeat-dropped | SSE `open`, `token("hi")`, `done` | `draftUpdated.text == ["hi"]`; exactly 3 non-status-changed events total (draft, message, clear) — `test_pcc007_dropOpen_theHeartbeatIsNotATranscriptEvent` | tested |
| pcc-008 | unknown-events-ignored | SSE `quux` (unrecognized event), `token("hi")`, `done` | Turn completes normally; committed message text is `"hi"` — `test_pcc008_unknownEvents_areIgnoredAndTheStreamContinues` | tested |
| pcc-009 | tool-call-opened, tool-call-closed | SSE `tool_call_started(name: "search", arguments: {"q":"x"})`, `tool_call_completed(name: "search", ok: true, result: {"hits":2})`, `done` | `commandInvoked.invocation.commandName == "search"`, `argumentsJSON == {"q":"x"}`; `commandCompleted.result.invocationID == invocation.id`, `ok == true`, `resultJSON == {"hits":2}` — `test_pcc009_toolCalls_completionCorrelatesToItsInvocation` | tested |
| pcc-010 | tool-call-ids-distinct | Two `tool_call_started(name: "search")` blocks with no completions, then `done` | The two `commandInvoked.invocation.id` values are distinct — `test_pcc010_invocationIDs_twoCallsOfOneCommandGetDistinctIDs` | tested |
| pcc-011 | tool-payloads-excluded-from-draft | `token("Looking")`, `tool_call_started(name: "search", arguments: {"q":"secret"})`, `tool_call_completed(name: "search", result: "classified")`, `token(" — found it.")`, `done` | `draftUpdated.text` sequence is `["Looking", "Looking — found it."]`; neither draft contains `"secret"` or `"classified"`; committed message is `"Looking — found it."` — `test_pcc011_toolTextSeparation_theDraftCarriesNoToolPayloads` | tested |
| pcc-012 | in-band-error-terminal | `token("par")`, `error({"message":"upstream exploded"})` | No `messageReceived`; `messageFailed(localID, "upstream exploded")` emitted for the `send`'s own `localID` — `test_pcc012_errorTerminal_theTurnFailsInsteadOfCommitting` | tested |
| pcc-013 | in-band-error-terminal | SSE body is a single `error({"message":"model refused"})` block on an HTTP 200 response | `messageFailed` reason is `"model refused"`; no `messageReceived` — `test_pcc013_inBandErrors_http200IsNotSuccess` | tested |
| pcc-014 | destroy-cancels-and-closes, transport-error-on-stream-failure | `send()` a turn whose stream hangs after one `token`; call `destroy()` mid-turn | The in-flight cancellation flag becomes true; a `draftCleared` is emitted; no `messageReceived`; no `transportError` (because `control.destroyed` is true when the cancellation is caught) — `test_pcc014_destroyAuthoritative_cancelsTheInFlightTurn` | tested |
| pcc-015 | destroyed-rejects-send | `destroy()`, then `send(text: "hey", attachments: [])` | Throws `PersonaChatError.destroyed`; zero HTTP requests recorded — `test_pcc015_noReuseAfterDestroy_sendFailsFast` | tested |
| pcc-016 | turn-status-thinking-on-start, turn-status-retrying-on-server-signal, turn-status-responding-on-first-token, turn-status-cleared-on-exit, status-dual-channel, status-kind-mapping, status-words-always-nil | SSE `status({"phase":"retrying"})`, `token("hi")`, `done` | `onStatus` callback sequence is `[.thinking, .retrying, .responding, nil]`; every one of those four also arrives as a `statusChanged` event whose `status?.kind` is `.think`/`.retry`/`.respond`/`nil` respectively and whose `status?.words` is always `nil`; exactly 3 non-status-changed transcript events total — `test_pcc016_statusOutOfBand_retryDrivesStatusNotTheTranscript` | tested |
| pcc-017 | conversation-creation-failure-status, conversation-creation-failure-reported-as-message-failure | `/conversations` responds with HTTP 500 | `messageFailed(reason: "Couldn't start the conversation (500).")`; no request to `/messages` is made — `test_conversationCreationFailure_isReportedAgainstTheMessage` (unnumbered test) | tested |
| pcc-018 | turn-status-cleared-on-exit | Truncated stream (no `done` or `error`) | The last `onStatus` value observed is `nil` — `test_statusClearsOnEveryExitPath` | tested |
| pcc-019 | attachments-unsupported | `send(text: "hey", attachments: [StubAttachment()])` | Throws `PersonaChatError.attachmentsUnsupported`; zero HTTP requests recorded — `test_attachmentsAreRefusedRatherThanDroppedSilently` | tested |
| pcc-020 | commit-once | SSE body is a single `done({})` block, no `token` blocks | One `messageReceived` with `text == ""` — `test_emptyReplyStillCommits` | tested |
| pcc-021 | sse-block-boundary | `SSEParser.consume` fed the bytes of one `event:token\ndata:{"text":"hi"}\n\n` block split across two arbitrary byte-range chunks, mid-word | Zero blocks returned from a `consume` call that ends before the full `\n\n` separator has arrived; exactly one `SSEBlock(event: "token", data: "{\"text\":\"hi\"}")` returned once the separator completes — `test_pcc021_sseBlockBoundary_splitMidWordYieldsOneBlockOnceSeparatorArrives` | tested |
| pcc-022 | sse-default-event-name, sse-comments-ignored | Block text `": a comment\ndata: hello\n\n"` (no `event:` line) | Returned block has `event == "message"`, `data == "hello"`; the comment line contributes nothing — `test_pcc022_sseDefaultEventNameAndComments_commentLineContributesNothing` | tested |
| pcc-023 | sse-single-leading-space-stripped | Block text `"event: token\ndata:  two spaces\n\n"` | Returned `data == " two spaces"` (only the first space stripped) — `test_pcc023_sseSingleLeadingSpaceStripped_onlyTheFirstSpaceGoes` | tested |
| pcc-024 | sse-invalid-utf8-dropped | A chunk containing an invalid UTF-8 byte sequence between two `\n\n` separators | `consume` returns no block for that segment; parsing continues normally on the next segment — `test_pcc024_sseInvalidUTF8Dropped_parsingContinuesWithTheNextSegment` | tested |
| pcc-025 | model-override | `PersonaChatCoordinatorOptions.model = "model-x"` vs. `model = nil` | The `/conversations` POST body includes `"model":"model-x"` in the first case and omits the `model` key entirely in the second — `test_pcc025_modelOverride_bodyCarriesTheModelOnlyWhenSet` | tested |
| pcc-026 | send-returns-local-id-immediately | `send(text:, attachments: [])` called against a stream that never emits any block | The call returns a `String` `localID` before any SSE block has been read — `test_pcc026_sendReturnsLocalIDImmediately_beforeAnyBlockIsRead` | tested |
| pcc-027 | local-typing-noop | `setLocalTyping(true)` | Returns without throwing and produces no `InboundEvent` — `test_pcc027_localTypingNoop_returnsAndEmitsNothing` | tested |
| pcc-028 | widget-response-unsupported | `submitWidgetResponse(_:)` called with any `WidgetResponse` | Throws `PersonaChatError.widgetsUnsupported` unconditionally — `test_pcc028_widgetResponseUnsupported_alwaysThrowsWidgetsUnsupported` | tested |
| pcc-029 | destroy-idempotent-flag, destroy-nonisolated | `destroy()` called twice in a row, then `send(...)` | after the first call and again after the second, `send` throws `PersonaChatError.destroyed` — `test_pcc029_destroyIdempotent_secondDestroyKeepsSendRejected` | tested |
| pcc-030 | open-invocations-cleared-per-turn | Turn A opens `tool_call_started(name: "x")` then aborts without a matching completion; a later, fresh turn B receives `tool_call_completed(name: "x")` | Turn B's completion finds no open invocation for `"x"` and produces no `commandCompleted` — `test_pcc030_openInvocationsClearedPerTurn_laterCompletionFindsNothingOpen` | tested |
| pcc-031 | error-description-prefers-persona-chat-error | `ensureConversation()` throws `PersonaChatError.conversationFailed(status: 503)`, reaching `describe(_:fallback:)` | Returned string is exactly `"Couldn't start the conversation (503)."` — `PersonaChatError.description`, not the `fallback` and not an `NSError` bridge — `test_pcc031_errorDescriptionPrefersPersonaChatError_conversationFailureText` | tested |
| pcc-032 | authorize-injected, authorize-is-sendable, no-persistent-storage, network-only-side-effect, coordinator-state-isolation, turn-control-thread-safe | Inspection of the type declarations, not a runtime call | Turn state is isolated to one call at a time and `destroy()` is callable synchronously from any context; `Authorize` is declared `@Sendable`; the test calls `destroy()` from a plain GCD thread and the event stream finishes (the no-`FileManager`/`Process`/`UserDefaults` property is a code-inspection fact, not asserted at runtime) — `test_pcc032_isolationAndSendable_destroyIsCallableSynchronouslyFromAnyContext` | tested |
| pcc-033 | default-authorize-factory | `urlSessionAuthorize()` used as the `Authorize` against a `URLSession` whose response streams bytes incrementally | Each `AuthorizedResponse.body` chunk ends with `\n` (or is the final partial line at stream end); `statusCode` reflects the underlying `HTTPURLResponse.statusCode`, or `0` if the response is not an `HTTPURLResponse` — `test_pcc033_defaultAuthorizeFactory_chunksEndWithNewlineAndStatusIsReported` | tested |
| pcc-034 | device-id-in-send-body | `send` with `deviceID` set, then with it `nil` | Body has `device_id` only in the first case | tested |
| pcc-035 | device-tool-call-dispatch, device-tool-call-decoding | A `device_tool_call` block in camelCase, then snake_case, then one with no call id | First two reach the handler with the same fields; the third is ignored | tested |
| pcc-036 | device-tool-result-post | A handler returns success with JSON data | One POST to `.../tool_results` with `call_id` and `result.ok == true` and the data | tested |
| pcc-037 | device-tool-no-handler | A `device_tool_call` with no `deviceTools` set | A posted failure with code `no_handler` | tested |
| pcc-038 | device-tool-result-limits | A handler returns data over 65,536 bytes, and one returns invalid JSON | A posted failure with code `result_too_large` in both cases | tested |
| pcc-039 | credentials-init | The credentials initializer with a source returning a token, then `nil` | `Authorization: Bearer <token>` on every request in the first case; no header in the second | tested |
| pcc-040 | device-tool-owned-by-control, destroy-cancels-and-closes | A handler that waits until released; `destroy()` while it waits, then release it | The handler's task reads as cancelled when released, and nothing is posted to `.../tool_results` — `test_destroyCancelsARunningToolAndNothingIsPosted` | tested |
| pcc-041 | device-tool-result-limits | A failure whose error is `"a"` plus 2,500 emoji (5,001 UTF-16 code units) and whose code is 40 emoji | `error` is `"a"` plus 1,999 emoji (3,999 units: one more would be 4,001) and `code` is 32 emoji; a ZWJ family emoji is kept whole or dropped whole — `test_emojiErrorIsTruncatedToAdhsUnit`, `test_truncationKeepsGraphemesWhole` | tested |
| pcc-042 | device-tool-result-post | `rejectionDetail` for a 202, a 400 with a body, a 500 with none, and a 413 with a 5,000-byte body | `nil`; the body; `(empty reply)`; the first 1,024 bytes — `test_refusedPostIsReportedForTheLog` | tested |
| pcc-043 | device-delegate-dispatch, device-delegate-result-post | A camelCase `device_delegate` block; the handler answers text with one usage entry | The handler gets the call's five fields; one POST to `.../tool_results` with `call_id`, `result.ok == true`, `result.data.text`, and `usage[0]` in snake_case with no unset keys — `test_camelCaseCallReachesHandlerAndAnswerPostsTextAndUsage` | tested |
| pcc-044 | device-delegate-dispatch | A snake_case `device_delegate` block, then one with no provider kind | The first reaches the handler with the same fields and its answer is posted for `d2`; the second never reaches the handler, leaves no call running at the turn's end, and nothing is posted — `test_snakeCaseCallAlsoDecodes`, `test_callMissingProviderKindIsIgnored` | tested |
| pcc-045 | device-delegate-no-handler | A `device_delegate` block with no `deviceDelegate` set, with and without a `deviceTools` handler | A posted failure with code `no_handler` and no `usage` in both cases — `test_noHandlerPostsNoHandlerFailureWithoutUsage`, `test_deviceToolHandlerDoesNotAnswerADelegation` | tested |
| pcc-046 | device-delegate-result-post | A failure with usage; 40 usage entries; an answer over 65,536 bytes with usage; a tool result | The failure's code and usage are posted; 32 entries are sent, the last carrying the 8 folded in so the total is 40; the fallback `result_too_large` keeps the usage; the tool body has no `usage` — `test_failureCarriesItsCodeAndUsage`, `test_usageIsCappedAt32Entries`, `test_oversizeAnswerFallsBackAndKeepsUsage`, `test_toolCallBodyNeverCarriesUsage` | tested |
| pcc-047 | device-delegate-usage-limits | Usage with a negative count, a count over 10,000,000, a 250-character padded model and an invalid role; a valid entry; an unknown provider kind; a blank model | The answer is posted; two entries are sent: counts clamped to 0 and 10,000,000, the model trimmed to 200 characters, no `role`; then the valid entry unchanged — `test_usageIsClampedToAdhsLimits`, `test_roleValidationMatchesAdh` | tested |
| pcc-048 | device-delegate-dispatch | A `device_delegate` block with a call id and provider kind, a numeric `role`, a null `model` and no `task` | The handler gets the call with `role`, `model` and `task` empty, and its answer is posted for that call id — `test_callWithNullOrMissingFieldsStillReachesHandler` | tested |
| pcc-049 | device-delegate-usage-outlives-destroy, device-tool-owned-by-control | A delegation that waits until released; `destroy()` while it waits, then release it answering with usage, and again with none | The handler's task reads as cancelled; with usage, one POST carries `result.ok == false`, code `cancelled`, no `data`, and the usage; with none, nothing is posted — `test_destroyedDelegationStillPostsItsUsageAsCancelled`, `test_destroyedDelegationWithoutUsagePostsNothing` | tested |
| pcc-050 | device-delegate-result-post | One anthropic entry, 31 openai entries, then an anthropic entry past the cap and a gemini one | 32 entries: the anthropic overflow is summed into the first entry (counts, cache read, `partial`), the gemini one into the last, counted as unmatched; 32 entries or fewer pass through unchanged — `test_foldingSumsPerProviderAndModel` | tested |
## Edge Cases

- **Empty text (MUST)**: `text: ""` is sent to `/messages` as
  `{"message":""}` with no client-side validation; a successful empty reply
  (`done` with no prior `token`) still commits as a `Message` with `text:
  ""` (`commit-once`, `pcc-020`).
- **Empty attachments (MUST)**: `attachments: []` is the only value for
  which `send` proceeds. Any non-empty array, even a single attachment,
  throws `attachmentsUnsupported` before any request is made
  (`attachments-unsupported`).
- **Unbounded message length (SHOULD)**: The source imposes no maximum
  length on `text`. An arbitrarily large string is passed through
  `JSONEncoder` and posted in a single request with no chunking, since
  neither `SendMessageBody` nor `runTurn` size-limits it.
- **`participantID` boundary (MUST)**: When `options.participantID` is
  `nil`, it MUST default to `options.personaSlug` exactly, so every emitted
  event's `participantID` is the persona slug unless the host overrides it.
- **Concurrent sends (open question)**: the open question on
  concurrent-turns — two `send()` calls issued before the first
  turn ends are not given a defined ordering by the source or its test
  suite; both the single-task `TurnControl` and the reentrant
  `ensureConversation()` check are affected.
- **Concurrent tool correlation (depends on concurrent-turns)**: `openInvocations` is
  coordinator-wide, not per-turn, so if two turns are ever in flight at
  once, which `concurrent-turns` leaves undefined, a `tool_call_completed` block would be
  matched to the oldest open invocation of that command name regardless of
  which turn opened it — the source's per-command FIFO does not
  distinguish turns.
- **Conversation creation fails (MUST)**: A non-`2xx` status from
  `/conversations` throws `conversationFailed(status:)`, reported as
  `messageFailed` for the triggering `send`'s `localID`; no `/messages`
  request is attempted (`pcc-017`).
- **Message request transport failure (MUST)**: If `options.authorize`
  itself throws while posting the message (e.g. no route to host, DNS
  failure), it is caught in `runTurn` and reported as
  `messageFailed(localID:, reason:)` via `describe(_:fallback: "The chat request failed.")`. The conversation id already
  cached by `ensureConversation()` is NOT cleared, so the next `send` still
  reuses it.
- **In-band error on HTTP 200 (MUST)**: An `error` SSE block is treated as
  a failure regardless of the HTTP status code the message POST returned;
  a `2xx` status is never itself evidence of success (`in-band-error-terminal`,
  `pcc-013`).
- **Connectivity lost mid-stream (MUST)**: If the `for try await chunk in
  body` loop throws mid-turn, the coordinator catches it in
  `consumeStream`; if not destroyed, it emits `transportError(message:)`
  with the underlying error's description. Either way, no `messageReceived`
  is emitted for that turn (`pcc-006` models this with a stream that throws
  mid-turn). If the loop instead ends cleanly — the body closes without
  `done` or `error` but without throwing — `consumeStream` simply falls out
  of the loop and returns `false`; `runTurn` emits only `draftCleared`, with
  no `transportError` for that case.
- **No client-driven retry (MUST NOT)**: The coordinator itself never
  re-issues the HTTP request after a transport failure or a dropped
  connection. Only a server-declared `status: "retrying"` block is relayed
  as `TurnStatus.retrying`; the source contains no retry loop or backoff
  logic of its own.
- **`destroy()` mid-turn (MUST)**: The in-flight `Task` is cancelled,
  `draftCleared` is emitted, and `inboundEvents` finishes. Because
  `control.destroyed` becomes `true` before the resulting
  `CancellationError` is caught in `consumeStream`, no `transportError` is
  emitted for that cancellation (`pcc-014`).
- **`destroy()` while a device tool runs (MUST)**: The tool's task is
  cancelled with the turn. A handler that ignores cancellation still
  finishes, but its result is never posted.
- **`destroy()` while a delegation runs (MUST)**: The task is cancelled
  the same way and the answer is never posted, but usage the answer carries
  is posted as a `cancelled` failure from a detached task, so the spent
  tokens are still recorded; `destroy()` does not wait for it.
- **`destroy()` with no turn ever started (MUST)**: `control.destroy()`
  returns no tasks (nothing to cancel); `draftCleared` and the stream finish
  still occur, which is harmless since no consumer has an active draft.
- **`destroy()` called twice (SHOULD)**: Effectively idempotent —
  `isDestroyed` is already `true` and `events.finish()` was already called,
  so the second call's `draftCleared` yield and second `finish()` land on
  an already-finished `AsyncStream` and have no observable effect on a
  consumer.
- **Malformed SSE payloads (MUST)**: A block whose `data` fails to decode
  is handled per event type rather than aborting the stream: `token` falls
  back to an empty-string fragment (`malformed-token-fallback`),
  `status`/`error` are treated as if the field were absent, and
  `tool_call_started` is dropped entirely with no event.
- **Unmatched tool completion (MUST)**: A `tool_call_completed` block
  naming a command with no open invocation is dropped — `closeInvocation`
  returns `nil` and no `commandCompleted` is emitted, "dropped rather than
  invented" per the source's own comment.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `personaSlug` | `String` | *(required)* | Persona to converse with; adh resolves everything else — display name, avatar, model, system prompt — from this slug. |
| `baseURL` | `URL` | *(required)* | Root of the adh chat API, e.g. `https://adh.example.com/api`; `v1/chats`, `v1/chats/<id>/messages` and `v1/chats/<id>/tool_results` are appended to it. |
| `authorize` | `Authorize` (`@Sendable (URLRequest) async throws -> AuthorizedResponse`) | *(required)* | Credential-attaching transport injected by the host; the coordinator never constructs or stores credentials itself. |
| `model` | `String?` | `nil` | Overrides the persona's configured model for the conversation this coordinator creates; omitted from the request entirely when `nil`. |
| `participantID` | `String?` | `nil` (resolves to `personaSlug`) | Identifies the persona in every `InboundEvent` the coordinator emits. |
| `onStatus` | `(@Sendable (TurnStatus?) -> Void)?` | `nil` | Receives turn-phase transitions in addition to the `statusChanged` event; cleared with `nil` when a turn ends. |
| `deviceID` | `String?` | `nil` | Identifies this device to adh (1 to 64 characters); sent as `device_id`, which makes adh offer device tools. Omitted when `nil`. |
| `deviceTools` | `DeviceToolHandler?` | `nil` | Runs each `DeviceToolCall` and returns a `DeviceToolResult`; with none set every call is answered with a `no_handler` failure. |
| `deviceDelegate` | `DeviceDelegateHandler?` | `nil` | Runs each `DeviceDelegateCall` (a role task adh delegates to this device) and returns a `DeviceDelegateAnswer`, the role's text plus the usage it spent; with none set every delegation is answered with a `no_handler` failure. The `deviceTools` handler never answers a delegation. |
| `credentials` (second initializer) | `any PersonaChatCredentials` | *(required for that initializer)* | Replaces `authorize`; supplies the bearer token per request. The initializer also takes `session` (default `.shared`). |
| `session` (via `urlSessionAuthorize(session:)`) | `URLSession` | `.shared` | Underlying session used only when a host opts into the coordinator's own default `Authorize` factory instead of supplying one. |

## Deep Linking

Not applicable: `PersonaChatCoordinator` exposes no URL scheme or route of
its own. `baseURL` is an API root supplied by the caller, not a
deep-linkable app URL, and neither source file parses or constructs a
`{{app_scheme}}://` or `https://{{app_domain}}/` link.

## Localization

`InboundEvent.messageFailed(reason:)`
and `.transportError(message:)` carry only the hardcoded English strings
produced by `PersonaChatError.description` and the `fallback` arguments to
`describe(_:fallback:)`: `"PersonaChatCoordinator has been destroyed."`,
`"PersonaChatCoordinator does not support attachments."`,
`"PersonaChatCoordinator does not support widgets."`,
`"Couldn't start the conversation (\(status))."`,
`"Couldn't start the conversation."`, `"The chat request failed."`,
`"The chat stream failed."`, and `"Chat failed."`. None of these is backed
by `NSLocalizedString`, a string catalog, or any other lookup mechanism, and
no error code travels alongside `reason`/`message`, so localizing these messages is the host's job: it switches on the thrown
`PersonaChatError` case, not on the English text. A port keeps the same
strings as its fallback text.

## Accessibility Options

Not applicable — this is a non-UI actor (a backend coordinator); it has no
visual presentation to apply Reduce Motion, Increase Contrast, or
Differentiate Without Color to.

## Feature Flags

Not applicable: no feature-flag or remote-config check appears anywhere in
`PersonaChatCoordinator.swift` or `SSEParser.swift`; every code path this
ingredient describes is unconditional.

## Analytics

Not applicable: neither source file emits an analytics or telemetry event.
The only outbound calls are the two adh HTTP requests described under
Behavioral Requirements.

## Privacy

- **Data collected**: The literal text passed to `send(text:attachments:)`,
  plus the caller-supplied `personaSlug`, `model` override, and
  `participantID`. The coordinator collects nothing else — it has no
  analytics or telemetry, and, per `no-history-in-request`, no memory of
  prior turns.
- **Storage**: In-memory only, for the lifetime of the
  `PersonaChatCoordinator` actor instance: the cached `conversationID`, and
  the accumulating draft text of the in-flight turn (`accumulated`, a local
  variable in `consumeStream`, never persisted). Nothing is written to
  disk, `UserDefaults`, or any cache the source constructs
  (`no-persistent-storage`).
- **Transmission**: The message text and persona identifiers are sent as
  the JSON body of two requests to `baseURL` (`.../v1/chats` and
  `.../v1/chats/<id>/messages`), through the caller-injected
  `Authorize` closure. Credentials themselves are never seen by the
  coordinator — `Authorize` is an opaque closure the host injects to attach
  whatever credential it holds directly to the `URLRequest`
  (`authorize-injected`). The source does not itself verify that `baseURL`
  uses `https`; enforcing transport security is the caller's
  responsibility.
- **Retention**: None beyond the active turn and the cached
  `conversationID`, both released when the coordinator instance is
  deallocated or `destroy()` is called. adh's own retention of conversation
  history is out of this coordinator's scope — it holds no history itself.

## Logging

`PersonaChatCoordinator` conforms to `Loggable` (OSLog, category
`PersonaChatCoordinator`). It logs only what has no caller to throw to
and no event to emit: posting the result of a device tool call or a
device delegation (the log names which), a `device_delegate` block it had
to ignore, and usage it had to drop or fold to fit adh's limits.

- **Refused result** (`error`): a non-2xx reply from `.../tool_results`.
  The kind of call, the call id and the status are `.public`; the first
  1,024 bytes of the reply are `.private`, since adh's validation message
  can echo what the tool or role returned.
- **Failed post** (`error`): the transport threw. The kind of call, the
  call id and the error's description are `.public`.
- **Undecodable delegation** (`error`): a `device_delegate` block with no
  call id or provider kind, which cannot be answered and is ignored. The
  decoding error is `.public`; it names the missing key or the
  mismatched type, not the task's text.
- **Folded usage** (`notice`): a delegation reported more than 32 usage
  entries, and the extra ones were summed into the kept ones. The number
  folded, how many had no kept entry of their provider and model, and the
  call id are `.public`.
- **Dropped usage** (`error`): a delegation's usage entries that adh would
  refuse whatever their counts (an unknown provider kind or an empty model).
  The count and the call id are `.public`.

Everything else is surfaced only through `InboundEvent` values and thrown
`PersonaChatError` values, never written to a log. `SSEParser` logs nothing.

## Platform Notes

- **SwiftUI**: This is the source: `PersonaChatCoordinator.swift` and
  `SSEParser.swift`, plain `Foundation` with no SwiftUI dependency at all —
  no `@Observable`, no `View`, no SwiftUI-specific types anywhere in either
  file. A SwiftUI host binds to it only indirectly, through a view model
  (e.g. `ObservableChatViewModel`) that subscribes to `inboundEvents`.
  `PersonaChatCoordinator` is an `actor`; `inboundEvents`, `participantID`,
  `conversationsURL` and `control` are `nonisolated`. `TurnControl` is a
  `final class: @unchecked Sendable` whose `task`, `tools` (the running
  device-tool tasks, keyed by a `UUID`) and `isDestroyed` state sit behind an
  `NSLock`, so `destroy()` can mutate it synchronously.
- **Compose**: Start from `kotlinx.coroutines` and `kotlinx.serialization`.
  `AsyncStream<InboundEvent>` maps to a `kotlinx.coroutines.flow.Flow`, or a
  `Channel<InboundEvent>` if buffering semantics need to match
  `.unbounded`. `SSEParser`'s buffered block reader ports directly (Kotlin
  has no built-in SSE parser either). The actor's single-writer guarantee
  has no direct Kotlin analogue — use a single-threaded `CoroutineDispatcher`
  or a `Mutex` guarding `conversationID`/`openInvocations` — and
  `TurnControl`'s `NSLock` becomes a `kotlinx.atomicfu` `AtomicRef`/`Mutex`
  pair holding a cancellable `Job` instead of a `Task`.
- **React/Web**: The toolkit already ships a TypeScript counterpart to this
  exact spec, `PersonaChatBackend.ts`
  (`packages/web/packages/chat/src/backends/`) — start there rather than
  re-deriving the contract. It replaces `URLSession.bytes(for:)` with
  `fetch` plus a `ReadableStream` reader, replaces `AsyncStream` with a
  plain event emitter or async generator, and needs no actor-equivalent
  lock at all, since JavaScript's single-threaded event loop already
  serializes calls the way the Swift `actor` does; `AbortController`
  replaces `TurnControl`.
- **AppKit / UIKit**: Same answer as the SwiftUI bullet — the coordinator
  is plain `Foundation` logic with no UI framework tie. Both an AppKit and
  a UIKit host consume it through the same `Backend` protocol and the same
  `inboundEvents` stream; nothing in `PersonaChatCoordinator.swift` differs
  between the two.
- **WinUI 3**: Implement the coordinator as a class registered as a
  singleton or scoped service, using `System.Net.Http.HttpClient` for both
  POSTs. Read the SSE body via
  `HttpResponseMessage.Content.ReadAsStreamAsync()` wrapped in a
  `StreamReader`, buffering into blocks the same way `SSEParser` does — a
  hand-rolled block accumulator, since `HttpClient` has no built-in SSE
  support. Serialize and deserialize with `System.Text.Json`
  (`JsonSerializer.Serialize<SendMessageBody>` /
  `JsonSerializer.Deserialize<TokenPayload>`, mirroring the
  encode/decode-with-fallback pattern). Replace `AsyncStream<InboundEvent>`
  with a `System.Threading.Channels.Channel<InboundEvent>`, exposed to
  WinUI as an `IAsyncEnumerable<InboundEvent>` via
  `ChannelReader.ReadAllAsync()` so a page can `await foreach` it on the UI
  thread. Replace the actor's single-writer serialization with a
  `SemaphoreSlim(1, 1)` guarding `conversationID` and `openInvocations`,
  since C# has no actor-isolation model; replace `TurnControl`'s
  `NSLock` + `Task` pair with a `CancellationTokenSource` field, cancelled
  synchronously from a `Destroy()` method. `Windows.Storage` has no role
  here at all — like the Swift source, the port MUST persist nothing to
  disk. `ObservableCollection` and `INotifyPropertyChanged` belong to the
  *consuming* chat view model, not the coordinator itself, exactly as
  `ObservableChatViewModel` — not `PersonaChatCoordinator` — owns
  presentation state on Apple.
- **Apple device tools**: `DeviceToolCall.swift` (same folder as `PersonaChatCoordinator.swift`) declares `PersonaChatCredentials`, `DeviceToolCall`, `DeviceToolResult` and the `DeviceToolHandler` typealias. `dispatchDeviceToolCall` is `nonisolated` and runs the handler in a `Task` that `TurnControl.runTool` creates and records under its lock, so `destroy()` cancels it; the `tool_results` body is built by the internal `DeviceToolResultBody`, which also holds the UTF-16 truncation and the refusal detail the log line uses. The HubAuth target adapts a `CredentialProvider` through `CredentialProviderChatCredentials.swift`.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Coordinator/` | confirmed (1.1.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/HubAuth/CredentialProviderChatCredentials.swift` | confirmed (1.1.0) |

## Design Decisions

**Decision**: `describe(_:fallback:)` names the concrete
`PersonaChatError` type in its `as?` cast instead of casting to
`CustomStringConvertible`.
**Rationale**: `any Error` bridges to `NSError` on Apple platforms, and
`NSError` itself conforms to `CustomStringConvertible` — so `error as?
CustomStringConvertible` succeeds for every error, not just
`PersonaChatError`, which silently skipped the `NSError.localizedDescription`
fallback for every non-`PersonaChatError` case and surfaced a raw Swift
`String(describing:)` dump (e.g. a verbose `DecodingError` case) instead
of the friendlier message the function exists to prefer. This is a fixed
workaround, documented inline in the source, not a hypothetical risk.
**Approved**: pending
**Decision**: `send`'s turn `Task` captures `self` weakly and is
deliberately detached from the caller's own task rather than being a
child task.
**Rationale**: The turn outlives the `send` call that started it — the
reply arrives later, on `inboundEvents` — so tying it to the caller's
task would cancel the reply the moment the caller's own work finished.
The capture is `weak` because `TurnControl` holds the task and the actor
holds `TurnControl`; a strong capture would keep the coordinator alive
for as long as a turn it is no longer wanted for.
**Approved**: pending
**Decision**: Cancellation state (`TurnControl`) lives outside the actor,
guarded by an `NSLock` instead of actor isolation.
**Rationale**: `destroy()` has to cancel a turn immediately, from any
context, including one holding no async capability at all — a `deinit`,
a SwiftUI `onDisappear`. Actor isolation would turn `destroy()` into a
request to cancel (queued behind whatever the actor is doing) rather
than an immediate cancellation.
**Approved**: pending
**Decision**: Tool call correlation is by `commandName` and FIFO arrival
order, not by a server-supplied invocation id.
**Rationale**: adh's `tool_call_completed` payload carries a `name` and
no id, so the coordinator has nothing else to correlate on; it assumes
adh completes calls to the same command in the order it started them.
**Approved**: pending
**Decision**: A turn-phase transition is reported through both the
`onStatus` callback and the `statusChanged` event, with neither derived
from the other at the call site.
**Rationale**: `onStatus` is kept for its existing callers (in the apple package today only `TestSupport.swift` passes it) and can be deleted once no host passes it, a removal the SDK maintainer owns, while
`statusChanged` is the newer, out-of-band channel
(`status-not-a-transcript-event`); both are driven from the same single
`report(_:via:)` call so they can never disagree, but the source
maintains them as two explicit sinks rather than one deriving from the
other.
**Approved**: pending

**Decision**: `message-encode-failure-swallowed` stays open: a `send`-time encoding failure either throws synchronously (matching `ensureConversation()`) or fails the turn via `messageFailed`.
**Rationale**: The source uses `try?` and sends a bodyless POST if `JSONEncoder` ever fails, unlike `ensureConversation()`, which propagates the equivalent failure. `SendMessageBody` holds only a `String`, so failure is unlikely, but no test exercises it.
**Approved**: pending

**Decision**: `concurrent-turns` stays open: serialize `send()` behind an actor-held queue, track one task per turn in `TurnControl`, or reject a second concurrent `send()` as a caller error.
**Rationale**: `TurnControl` stores a single task, so a second `send()` before the first turn ends overwrites it and `destroy()` cancels only the latest turn. `ensureConversation()` re-checks `conversationID` before `await options.authorize(request)`, so two back-to-back sends can each create a conversation. `test_pcc002_conversationReuse_twoSendsShareOneConversation` serializes its sends, so no test covers this.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-define-retention-period ([adc.guideline.implementing.data.data-retention-and-deletion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6d8ae093-8610-468b-932a-be2fb19eb260)) | passed | Privacy and Data |

`should-return-typed-errors` is partial: in-band SSE errors, conversation
creation failures, and stream-transport failures each surface as a typed
`InboundEvent` or thrown `PersonaChatError`, but the outbound message
body's encoding failure is swallowed by `try?` with no error path (see
the open question on message-encode-failure-swallowed), and several
malformed-payload cases — an undecodable SSE block, an unmatched
`tool_call_completed` — are dropped silently by design rather than
surfaced as an error. `must-degrade-gracefully` passes: every one of those
malformed-input paths degrades to "drop the block and keep streaming"
rather than crashing or corrupting the transcript. `should-fail-gracefully-in-production-loudly-in-debug` is
partial because of the open question on concurrent-turns:
`TurnControl` tracks only one in-flight task, so
overlapping `send()` calls can leave a turn `destroy()` cannot cancel, and
`ensureConversation()`'s reentrant check can create two orphaned server-side
conversations. `should-separate-ui-logic-and-data` passes: the coordinator holds no
history, no prompt assembly, and no credentials, delegating all three to
adh and the injected `Authorize` closure. `must-unit-test-business-logic` passes: pcc-001 to pcc-020 are backed by `PersonaChatCoordinatorTests.swift` and pcc-021 to pcc-033 by `PersonaChatCoordinatorConformanceTests.swift` (SSEParser tests, a `URLProtocol`-stubbed `urlSessionAuthorize` test, and the option, destroy and tool-correlation edges). Nothing in the repo exercises the concurrent-`send()` scenario above, which stays an open question rather than a vector.
`must-require-tls-1-2-minimum` is partial: requests go through the caller's
`Authorize` closure and whatever `baseURL` scheme the host configures, but
the source never checks that `baseURL` uses `https`, so an `http://` base
would be sent unencrypted with no warning from the coordinator.
`should-collect-only-what-is-needed` and `must-define-retention-period` pass: the coordinator
holds no history and retains nothing beyond the active turn and the cached
conversation id.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-23 | Mike Fullerton | Initial creation |
| 1.0.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.0.2 | 2026-09-25 | Mike Fullerton | Fixed pcc-006 to match throwing-close test; noted clean-close emits no transportError. |
| 1.0.3 | 2026-11-14 | Mike Fullerton | Rewrote mechanism requirements as observable guarantees, moved the two open-question analyses into pending Design Decisions, renumbered test vectors to match the tests, added a Verification column and linked persona-chat. |
| 2.0.0 | 2026-11-29 | Mike Fullerton | Add persona device tools (deviceID, deviceTools, device_tool_call handling and tool_results post) and the PersonaChatCredentials initializer. destroy() now also cancels running device tools, which the turn control owns, and a tool that finishes after destroy() posts nothing. |
| 2.1.0 | 2026-11-29 | Mike Fullerton | Adds device_delegate: DeviceDelegateCall, DeviceDelegateAnswer with usage, the deviceDelegate option, requirements device-delegate-dispatch, -no-handler, -result-post and vectors pcc-043 to pcc-046. |
| 2.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
