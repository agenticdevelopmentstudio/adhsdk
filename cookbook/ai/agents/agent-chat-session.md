---
id: ae9812d2-a470-4d68-ae54-752277dbc05f
title: "Agent Chat Session"
type: ingredient
version: 1.2.1
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A headless ChatSession over an AgentClient that loads an agent session's history and folds live envelopes and activity-feed items into chat events and a session status."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - chat
  - session
depends-on:
  - f305da79-fa03-493e-9c08-7186530943c6
  - 2d091eee-b20e-458f-b889-ed958406a9cc
  - d711486e-1195-417b-9baf-7315354dae8d
  - 32d23acb-d6c7-4fd6-80bd-e826c6c31f19
related:
  - 4d0c6859-ed34-46ca-bfe4-ca87234ad684
  - 64f55cfa-9a46-47a2-8228-5aca3de87509
  - a69ff03b-1786-427a-9572-ef4c2f6a7af4
  - 1731c8c3-2c8c-4e59-90af-b1a92010b126
  - 91bd3986-da9d-418e-a969-c878efa88d50
references: []
approved-by: ""
approved-date: ""
---
# Agent Chat Session
## Overview
`AgentChatSession` is the headless `ChatSession` that puts an agent session into a chat window. It is built on an `AgentClient` and one session id. Its `events()` stream first loads the stored history (the user and assistant messages, the session's activity entries and its approval requests, interleaved by time) and emits it as one transcript. It then folds the session's live `AgentEnvelope`s into the chat events that the [Chat Stream Types](cookbook:f305da79-fa03-493e-9c08-7186530943c6) define: thinking rows that open and close, assistant text, one activity row per tool call that gains its summary, reason and Undo as the host reports them, approval cards, token usage and a failed-turn row with Retry. It also folds the activity feed so that a change undone elsewhere (the activity window, the CLI) shows as undone here.

It also publishes a session status (when the session started, how many changes it made, how many approvals wait, whether the agent is working, and the tokens used) that a chat window shows as its status row. Sending and interrupting go through the client; the reply to a sent turn is the envelopes themselves.

The view that shows these rows is [Chat View](cookbook:4d0c6859-ed34-46ca-bfe4-ca87234ad684), with the row views [Chat Activity Row View](cookbook:64f55cfa-9a46-47a2-8228-5aca3de87509) and [Chat Approval Card View](cookbook:a69ff03b-1786-427a-9572-ef4c2f6a7af4). [Agent Client](cookbook:2d091eee-b20e-458f-b889-ed958406a9cc) supplies the routes. The component is Swift, in `AgenticDeveloperHubSDK` as `Agents/Client/AgentChatSession.swift`, with no view code. It is written before the code (recipes first); the file does not exist yet.
## Behavioral Requirements
### Shape

- **session-conformance**: `AgentChatSession` MUST be a `final class`, `Sendable`, that conforms to `ChatSession` with `events()`, `send(_:)`, `interrupt()` and `close()`, created with `init(client: AgentClient, sessionId: UUID)`.
- **subscribe-once**: `events()` MUST follow the `ChatSession` contract of subscribing once; a second call MUST replace the first stream's subscriber without starting a second history load.
- **reload**: The session MUST offer `reload() async`, which loads the history again and emits `transcriptLoaded` again, for a host that reconnects after missing envelopes. Rows still running or pending in the live state MUST be replaced by what the stored history says.

### History

- **history-order**: `events()` MUST emit `transcriptLoaded` before any live event, built from three reads that MAY run concurrently: the session detail, the session's activity (`activity(limit: -1, agent: nil, session: id)`) and the pending approvals.
- **history-messages**: Stored user messages MUST become user messages and assistant messages assistant messages; tool-role messages MUST be skipped, and an assistant message with no text MUST be skipped.
- **history-activity**: Each activity entry of the session MUST become an activity row with its tool, summary, reason and entry id; an entry with `undone_at` set MUST be `.undone`, an entry with an inverse and no `undone_at` MUST be `.undoable`, and any other entry MUST be `.done`. Entries with `undo_of` set MUST be left out.
- **history-approvals**: Each approval request of the session MUST become an approval card with its request id, tool, summary, reason and expiry, `.pending` while it is pending, and `.approved`, `.denied` or `.expired` with the approver's name when it is not. The summary MUST be `AgentClient.describe` of the request's arguments.
- **history-refused-asks**: An activity entry whose approval outcome is `denied` or `expired` MUST become an approval card in that state, unless an approval card with the same request id is already in the history, in which case it MUST be left out.
- **history-interleave**: The three kinds MUST be merged in time order: a message by its creation time, an activity row by `at`, an approval card by the request's creation time. Items at the same time MUST order message, then activity row, then approval card, then the order they were read.
- **history-no-thinking**: The history MUST contain no thinking rows, because thinking is not stored.
- **history-failure**: When any of the three reads throws, `events()` MUST emit `transcriptLoaded` with what it has, followed by an error row whose text is the thrown `AgentClientError`'s description.

### Row identity

- **row-ids-live**: The chat message id of a live activity row MUST be derived deterministically from its `call_id`, so that every later event for the call upserts the same row.
- **row-ids-history**: The chat message id of a historical activity row MUST be derived from its entry id, and that of an approval card from its request id.
- **row-ids-distinct**: Distinct call ids, entry ids and request ids MUST give distinct message ids, and the same id MUST give the same message id on every run.

### Live events

- **fold-from-live**: After the history, `events()` MUST fold `client.events(session:)` into chat events. The live stream MUST be subscribed before the history is read, and an envelope that arrives during the read MUST be applied after the transcript, not dropped.
- **fold-thinking**: The first `thinking_delta` of a turn MUST create a thinking row (a new message id, role thinking, an empty text and no duration) through `rowUpserted` and then emit `thinkingDelta` with the text; each later delta MUST emit `thinkingDelta` with the same id.
- **fold-thinking-finish**: An open thinking row MUST be finished with `thinkingFinished`, carrying the seconds from its first delta to the first envelope that is not a `thinking_delta`: that is a `text_delta`, a `tool_started`, an `approval_requested`, a `turn_finished` or a `turn_failed`.
- **fold-text**: The first `text_delta` after the turn's start, or after a tool row, MUST emit `responseStarted` with a new assistant message id and then `responseDelta` with the text; later `text_delta`s MUST emit `responseDelta` for the same message.
- **fold-text-after-tool**: A `text_delta` that follows a `tool_started` MUST start a new assistant message, so the transcript reads text, tool row, text.
- **fold-tool-started**: A `tool_started` MUST emit `rowUpserted` with an activity row in state `.running`, with the call id, the tool, the summary `AgentClient.describe(tool:argumentsJSON:)` and, when the arguments carry a non-empty `reason` string, that reason.
- **fold-activity**: An `activity` envelope MUST upsert the row with the same `call_id`, setting its summary, reason, entry id, and state `.undoable` when the event's `undoable` is true and `.done` otherwise. An `activity` envelope with no `call_id`, or none that matches a row, MUST create an activity row of its own with the id of the entry.
- **fold-tool-finished**: A `tool_finished` with an `error` MUST set the row to `.failed(error)`. A `tool_finished` with no error MUST set a `.running` row to `.done` and MUST leave a `.done`, `.undoable` or `.undone` row unchanged; it MUST NOT downgrade a row the `activity` envelope already settled.
- **fold-read-tool**: A tool that produces no `activity` envelope MUST end as `.done` with no entry id, so the row has no Undo.
- **fold-approval**: `approval_requested` MUST upsert an approval card, `.pending`, with the request's id, tool, summary, reason and expiry; `approval_resolved` MUST upsert the same card (the same message id) in `.approved(by)`, `.denied(by)` or `.expired` according to the request's status.
- **fold-usage**: A `usage` envelope MUST add its input and output counts to the session's running total and emit `usage` with the total.
- **fold-turn-finished**: `turn_finished` MUST emit `responseFinished` for the open assistant message, if any, and `stateChanged(.ready)`.
- **fold-turn-failed**: `turn_failed` MUST emit an `error` row, then `turnFailed` with the message, then `stateChanged(.ready)` (the row first, so the transcript reducer adds no second, plain error row); the row MUST carry `.retry(<the turn's text>)` whenever that text is known, and no retry detail otherwise. The turn's text is the text this session sent for the turn in flight; for a turn it did not send, the last user message of the history it loaded. Both MUST be forgotten when a turn ends, so a later failure never resends an earlier turn's text.
- **turn-failed-reread**: A `turn_failed` for a turn this session did not send (no local text for the turn in flight) MUST NOT be folded until the history has been read again, as `reload()` reads it, so the stored user message of that turn is the retry text; input arriving meanwhile is held, as on any reload.
- **fold-turn-start-state**: A `thinking_delta`, `text_delta` or `tool_started` that arrives while the state is `.ready` (a turn another client started) MUST first emit `stateChanged(.responding)`.
- **fold-unknown-ignored**: An envelope whose event this build does not know MUST be ignored.

### The activity feed

- **feed-undone**: The session MUST fold `client.activityFeed()`. An `undone` item whose entry's session is this session MUST emit `rowUpserted` for the row whose entry id equals the entry's id, with state `.undone`; if no such row exists nothing MUST be emitted.
- **feed-recorded-ignored**: A `recorded` item MUST NOT change any row, because the same change reaches the session as an `activity` envelope.
- **feed-other-sessions**: Items for other sessions and items with no session MUST be ignored.

### Sending and interrupting

- **send-empty**: `send` of empty or whitespace-only text MUST do nothing and make no request.
- **send-flow**: `send` MUST emit `userMessage` with the text, then `stateChanged(.responding)`, remember the text as the last user text, and call `client.send(session:text:)`.
- **send-failure**: When `client.send` throws, `send` MUST emit an `error` row with the error's description and `.retry(<the text>)`, and `stateChanged(.ready)`. A 409 `conflict` (a turn already in progress) MUST NOT leave the state `.ready` if a live turn is in flight.
- **interrupt-call**: `interrupt()` MUST call `client.interrupt(session:)` and ignore a failure; the turn's end arrives as an envelope.
- **close**: `close()` MUST cancel the live stream and the feed subscription and finish the `events()` stream; calling `close()` twice MUST be safe.

### Row updates from the host

- **row-upsert**: `upsert(_:)` MUST emit `rowUpserted` with the given row and, for an activity row or an approval card, keep it as the row of its id, so the status counts it; a host uses it for the replies of Undo, Approve and Deny. After `close()` it MUST do nothing.
- **approval-apply**: `apply(_ request: ApprovalRequest)` MUST upsert the request's card exactly as an `approval_resolved` envelope would.

### Session status

- **status-fields**: The session MUST publish `sessionStatus` after every change to its rows, its state or its usage, with `startedAt` (the session's `createdAt` from the detail), `changes`, `waitingForApproval`, `isWorking` and `usage`.
- **status-changes**: `changes` MUST count the activity rows that have an entry id and are not `.undone` and not `.failed`.
- **status-waiting**: `waitingForApproval` MUST count the approval cards in `.pending`.
- **status-working**: `isWorking` MUST be true from a send, or from the first live event of a turn, until `turn_finished` or `turn_failed`.
- **status-usage**: `usage` MUST be the sum of the `usage` envelopes since the session object was created, not over the session's lifetime (decision 15).

### Side effects

- **no-persistence**: The session MUST perform no file, database or secure-storage access; everything it reads and writes goes through the client.
## Appearance
Not applicable: a headless session with no visible output; the rows it emits are drawn by the chat view.
## States
| State | Meaning |
|-------|---------|
| Loading | `events()` has been called and `transcriptLoaded` has not been emitted |
| Ready | The transcript is loaded and no turn is in flight; `stateChanged(.ready)` |
| Responding | A turn is in flight, from a send or from the first live event of another client's turn; `stateChanged(.responding)` |
| Closed | `close()` was called; the stream has finished |

An activity row moves running, then done or undoable, then undone; it can end failed. An approval card moves pending, then approved, denied or expired. A thinking row moves from streaming to finished.
## Accessibility
Not applicable: a headless session with no user interface.
## Conformance Test Vectors
Every vector is derived from the design (sections 4.2 and 5.1) and runs against a scripted transport behind an `AgentClient`: it queues the history replies and lets the test push envelopes and feed items.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-chat-session-001 | history-order, history-messages | History with user, assistant, tool and empty assistant messages | `transcriptLoaded` is the first event and holds only the user and the non-empty assistant messages, in order |
| agent-chat-session-002 | history-activity | Three activity entries: undone, with an inverse, with none; one with `undo_of` | Rows `.undone`, `.undoable`, `.done`; the `undo_of` entry is absent |
| agent-chat-session-003 | history-approvals, history-refused-asks | One pending request; an activity entry with approval outcome `denied` and its own request id; another denied entry whose request id is the pending one's | A pending card and one denied card; the third item is dropped as a duplicate |
| agent-chat-session-004 | history-interleave | A message at 10:41, an activity row at 10:41, an approval at 10:43 and a message at 10:42 | Order: message 10:41, activity 10:41, message 10:42, approval 10:43 |
| agent-chat-session-005 | history-no-thinking | Any history | No thinking row is present |
| agent-chat-session-006 | history-failure | The approvals read throws a 500 | `transcriptLoaded` with messages and activity, then an error row with the error text |
| agent-chat-session-007 | fold-thinking, fold-thinking-finish | Envelopes `thinking_delta` "a", `thinking_delta` "b", then `text_delta` "Hi" 3 s later | `rowUpserted` thinking row, `thinkingDelta` "a", `thinkingDelta` "b", `thinkingFinished` 3, then `responseStarted`, `responseDelta` "Hi" |
| agent-chat-session-008 | fold-thinking-finish | `thinking_delta` then straight to `tool_started` | `thinkingFinished` before the tool row appears |
| agent-chat-session-009 | fold-tool-started | `tool_started` for `set_urgency` with arguments `{"urgency":"fyi","reason":"routine"}` | Activity row `.running`, summary `urgency=fyi`, reason `routine` |
| agent-chat-session-010 | fold-activity, row-ids-live | After 009, `activity` with the same `call_id`, summary "6 notices → fyi", `undoable` true, entry id E | Same row id upserted: summary "6 notices → fyi", entry id E, `.undoable` |
| agent-chat-session-011 | fold-activity | `activity` with `undoable` false | Row `.done`, not `.undoable` |
| agent-chat-session-012 | fold-activity | `activity` whose `call_id` matches no row | A new activity row with the entry's id |
| agent-chat-session-013 | fold-tool-finished | `tool_finished` with `error` "boom" on a running row | Row `.failed("boom")` |
| agent-chat-session-014 | fold-tool-finished, fold-read-tool | `tool_finished` with no error on a `.running` row; and on an `.undoable` row | The first becomes `.done` with no entry id; the second stays `.undoable` |
| agent-chat-session-015 | fold-text-after-tool | `text_delta`, `tool_started`, `tool_finished`, `text_delta` | Two assistant messages with different ids, the tool row between them |
| agent-chat-session-016 | fold-approval | `approval_requested`, then `approval_resolved` with status approved by `user` | One card id upserted `.pending`, then `.approved("user")` |
| agent-chat-session-017 | fold-usage, status-usage | `usage` 100 in 20 out, then 50 in 10 out | `usage` events with totals 100/20, then 150/30 |
| agent-chat-session-018 | fold-turn-finished, status-working | A send, then `turn_finished` | `isWorking` true from the send; after the envelope `responseFinished`, `stateChanged(.ready)` and `isWorking` false |
| agent-chat-session-019 | fold-turn-failed | After `send("snooze it")`, `turn_failed` "529 overloaded" | an error row whose detail is `.retry("snooze it")`, then `turnFailed`, then `stateChanged(.ready)` |
| agent-chat-session-020 | fold-turn-failed | `turn_failed` before this session sent anything | An error row with no retry detail |
| agent-chat-session-021 | fold-turn-start-state | `tool_started` while `.ready`, with no send | `stateChanged(.responding)` first |
| agent-chat-session-022 | feed-undone, feed-recorded-ignored, feed-other-sessions | Feed items: `undone` for entry E of this session; `recorded` for another entry; `undone` for another session | Only E's row is upserted, `.undone`; the others change nothing |
| agent-chat-session-023 | send-empty | `send("  ")` | No request, no event |
| agent-chat-session-024 | send-flow, send-failure | `send("hi")` succeeds; then `send("x")` with the client throwing | `userMessage`, `.responding`, request made; then an error row with `.retry("x")` and `.ready` |
| agent-chat-session-025 | status-fields, status-changes, status-waiting | Two undoable rows, one undone, one pending card | `changes` 2, `waitingForApproval` 1, `startedAt` the session's `createdAt` |
| agent-chat-session-026 | reload | A reconnect with `reload()` while a row is `.running` | A new `transcriptLoaded`; the stored history replaces the running row |
| agent-chat-session-027 | close | `close()` twice | The stream finishes once; no error |
| agent-chat-session-028 | row-upsert, status-changes | A loaded session with one undoable row; `upsert` of that row set `.undone` | `rowUpserted` with the `.undone` row; `changes` drops to 0 |
| agent-chat-session-029 | approval-apply, status-waiting | A pending card; `apply` of the request approved by `user` | `rowUpserted` with the card `.approved(by: "user")`; `waitingForApproval` 0 |
| agent-chat-session-030 | fold-turn-failed | A loaded history ending with the user message "from the cli"; `turn_failed` "boom" with no send | An error row whose detail is `.retry("from the cli")`; `turnFailed` retryable |
| agent-chat-session-031 | fold-turn-failed | `send("snooze it")`, `turn_finished`, then `turn_failed` with no send | An error row with no retry detail |
| agent-chat-session-032 | turn-failed-reread, fold-turn-failed | A loaded, empty session; another client's message "from the cli" is stored; `turn_failed` arrives | A new `transcriptLoaded` holding "from the cli", then an error row whose detail is `.retry("from the cli")` |
## Edge Cases
- **Envelope during the history read**: held and applied after the transcript, never lost and never applied first (`fold-from-live`). Level: MUST.
- **Tool row with no activity envelope** (a read tool, a refused call, a failed call): ends `.done` or `.failed` with no entry id and no Undo (`fold-read-tool`). Level: MUST.
- **Approval resolved before the card was seen** (an `approval_resolved` for an unknown request): creates the card in its resolved state. Level: MUST.
- **Turn started by another client** (the CLI continues the same session): the live events arrive with no local send, the state moves to responding on the first one, and a failed turn reads the history again so its Retry resends the text the other client stored (`turn-failed-reread`). Level: MUST.
- **Very long thinking**: the row holds the whole text, but a `thinking_delta` merged by the host (`first_seq`) is one delta here. Level: MUST.
- **Duplicate `activity` for one call** (a replay after a reconnect): upserts the same row again, idempotently. Level: MUST.
- **Undo of an entry whose row is not in this transcript**: the `undone` feed item changes nothing (`feed-undone`). Level: MUST.
- **Missing `call_id` from an older daemon**: the row cannot be matched, so the tool row stays running until `tool_finished` and a second row appears for the entry; this is tolerated rather than guessed. Level: MUST NOT match by tool name.
- **Session deleted while open**: the next call answers 404; `send` reports it as an error row. Level: MUST.
- **Close during a turn**: `close()` stops the folding; the daemon's turn is not interrupted. Level: MUST.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `client` | `AgentClient` | none, required | The routes and the two live streams |
| `sessionId` | `UUID` | none, required | The agent session shown |
## Deep Linking
Not applicable: the session handles no URL scheme, route or deep link.
## Localization
The session shows no text of its own, except the error rows it builds from errors.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none | the thrown `AgentClientError`'s description | Text of an error row after a failed read or send |
| none | the envelope's `message` | Text of the error row after `turn_failed` |

The summaries and reasons it shows are the daemon's and the model's words and are not translated.
## Accessibility Options
Not applicable: the session has no user interface.
## Feature Flags
Not applicable: the session has no feature-flag checks.
## Analytics
Not applicable: the session records no events.
## Privacy
The session reads the user's conversation, the model's replies, tool arguments, reasons and summaries, and hands them to a chat view. It stores none of it and sends it nowhere except back to the daemon through the client (the user's own message in `send`). Thinking text is shown while it streams and is never stored or reloaded.
## Logging
Not applicable: the session performs no logging.
## Platform Notes
- **Swift**: a `final class` with its mutable state (open rows, thinking start, usage total, last user text) behind a lock or an actor-isolated helper, to stay `Sendable`; two `Task`s fold the envelope stream and the feed into one `AsyncStream<ChatEvent>`. The file is `Agents/Client/AgentChatSession.swift`, headless, for macOS and iOS.
- **Compose**: a Kotlin port is a class producing a `Flow<ChatEvent>` with a `channelFlow` merging the history load, the envelope flow and the feed flow.
- **React/Web**: a TypeScript port is an async generator or an event emitter over the same client; rows are keyed by the derived message ids so a reducer can upsert.
- **AppKit / UIKit**: not applicable, no view code; the chat window's view controller consumes the stream.
- **WinUI 3**: a C# class exposing `IAsyncEnumerable<ChatEvent>` built with `Channel<ChatEvent>`, with a `SemaphoreSlim` guarding the state.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Client/AgentChatSession.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Client/AgentChatFold.swift` | unverified |

## Design Decisions
**Decision**: The session subscribes to the live stream before it reads the history and applies held envelopes after the transcript.
**Rationale**: Reading first and subscribing second can lose the first envelopes of a turn that starts during the read; subscribing first and holding them cannot.
**Approved**: pending

**Decision**: A thinking row finishes at the first envelope that is not a thinking delta, not only at the first text delta.
**Rationale**: A model that thinks and then calls a tool sends no text in between, so waiting for text would leave "Thinking…" on screen beside a finished tool row; the mockup shows "Thought for N s" ahead of the first tool row.
**Approved**: pending

**Decision**: A tool row is matched to its activity entry only by `call_id`.
**Rationale**: Matching by tool name would attach one call's undo to another when a turn runs the same tool twice (decision 16). A missing `call_id` costs a second row, never a wrong Undo.
**Approved**: pending

**Decision**: Read-only calls end as a quiet done row with no Undo.
**Rationale**: They write no activity entry; the mockup's conversation shows only changes with Undo, and a read is one line.
**Approved**: pending

**Decision**: A refused ask that the history holds only as an activity entry becomes a denied or expired card, and a duplicate of a card is dropped by request id.
**Rationale**: The daemon keeps resolved approvals only for a short time, but the activity log keeps the refused ask for good, so the reloaded transcript can still show that a request was turned down.
**Approved**: pending

**Decision**: The session offers `reload()` rather than reconnecting on its own.
**Rationale**: Only the host knows when its transport reconnected (for XPC, `RoosterXPCClient.onReconnect`); the session stays free of transport details and the host calls `reload()` when envelopes may have been missed.
**Approved**: pending

**Decision**: The status's token count is summed since the session object was created.
**Rationale**: Decision 15: usage is not stored per session, and "since the window opened" is what the status row can truthfully say.
**Approved**: pending
## Compliance
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

The session turns daemon data into chat events and leaves routes to the client and drawing to the view, so separation of concerns passes. The code does not exist yet, so unit-test coverage is failed until the scripted-transport tests of the vectors are written.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.0 | 2026-12-07 | Claude Opus 5.5 | A failed turn always offers Retry when its text can be known: a failed send carries it, a turn this session did not send reads it from the history (turn-failed-reread), and a finished turn's text is forgotten; vectors 030-032 |
| 1.1.0 | 2026-12-06 | Claude Opus 5.5 | Row updates from the host (`upsert`, `apply(_:)`) for the chat window's Undo, Approve and Deny; vectors 028 and 029 |
| 1.0.0 | 2026-12-06 | Claude Sonnet 5.5 | Initial creation from the Phase 4 design (sections 4.2 and 5.1); code planned, not yet written |
