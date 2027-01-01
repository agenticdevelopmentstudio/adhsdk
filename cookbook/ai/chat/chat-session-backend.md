---
id: 1731c8c3-2c8c-4e59-90af-b1a92010b126
title: "Chat Session Backend"
type: ingredient
version: 1.0.7
status: review
language: en
created: 2026-11-29
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Actor that runs a ChatSession behind the toolkit's Backend contract, folding transcript-style ChatEvents into bus-style InboundEvents."
platforms:
  - swift
  - macos
tags:
  - chat
  - chat-session
  - backend
  - streaming
depends-on: []
related:
  - 91bd3986-da9d-418e-a969-c878efa88d50
  - 91891cc2-3511-4d00-888a-1ff7585c0b64
  - 447d0e33-c66e-4bf9-8511-e7823bdbcf9b
references: []
approved-by: ""
approved-date: ""
---

# Chat Session Backend

## Overview

`ChatSessionBackend` is an `actor` that conforms to the toolkit's `Backend` contract and drives a `ChatSession` underneath it, so an AI-plugin chat session can feed the toolkit's chat window (`ChatWindowController` and `InlineChatView`) instead of a hand-rolled view. The two contracts describe one conversation from opposite ends. A `ChatSession` is a transcript producer: it announces that a response started, emits chunks, and announces that it finished. A `Backend` is a bus: it states that a participant's draft is now exactly some text and, at the end, hands over one immutable `Message`. The component folds the first into the second.

A caller constructs it with a `ChatSession`, the `participantID` that replies are attributed to, and the `localParticipantID` that replayed user messages are attributed to. The bridge never emits a local echo itself; the view model draws it. It exposes `inboundEvents`, an `AsyncStream<InboundEvent>`, plus the `Backend` operations `send(text:attachments:)`, `setLocalTyping(_:)` and `submitWidgetResponse(_:)`, and three session-control operations: `interrupt()`, `clear()` and `close()`. Its source comment names three pieces of bookkeeping every host would otherwise get wrong: deltas accumulate into whole drafts, the local echo is resolved rather than re-emitted, and a send made mid-turn is queued rather than silently dropped.

## Behavioral Requirements

### Construction and stream lifecycle

- **actor-isolation**: The component MUST be an `actor` so that its mutable bookkeeping (`draft`, `unacknowledged`, `inFlightLocalID`, `awaitingTurnStart`, `isResponding`, `queuedSends`, `terminalReason`, `openInvocations`) is only touched serially. `inboundEvents` is `nonisolated` so a consumer can iterate it without hopping onto the actor.
- **init-starts-pump**: Construction MUST call `session.events()` synchronously, before `init` returns, and then start one background task that reads that stream and folds each `ChatEvent` into zero or more `InboundEvent` values. No caller action is needed to begin folding. Subscribing inside the task instead would let a `send` made straight after construction reach the session before anyone listens, and `LocalChatSession` drops events emitted with no subscriber.
- **unbounded-inbound-buffer**: `inboundEvents` MUST be created with an unbounded buffering policy. The source comment gives the reason: dropping an event would drop a token out of the middle of a reply, and `draftUpdated` has no way to recover it.
- **stream-ends-with-session**: When the session's event stream ends, the component MUST finish `inboundEvents`. The source comment states that the session's stream ends only after `close()`, so this is the end of the conversation, not a gap in it.
- **single-pump-subscription**: The component MUST subscribe to `session.events()` exactly once, matching the `ChatSession` contract that says "Subscribe once".

### Folding rules (ChatEvent to InboundEvent)

- **delta-accumulates-into-draft**: On `ChatEvent.responseDelta`, the component MUST append the chunk to its stored `draft` and yield `InboundEvent.draftUpdated` carrying the whole accumulated text for the replying `participantID`, with an empty attachment list. `draftUpdated` replaces what came before, so forwarding chunks verbatim would leave every reply with only its last token.
- **response-start-resets-draft**: On `ChatEvent.responseStarted`, the component MUST empty `draft` and yield `InboundEvent.statusChanged` for `participantID` with a `ChatStatus` of kind `.respond`.
- **response-finish-commits-message**: On `ChatEvent.responseFinished` with a non-empty accumulated draft, the component MUST yield `InboundEvent.messageReceived` first and `InboundEvent.draftCleared` second. The message's `id` and `localID` MUST both be the finished response's `messageID`, its `senderID` MUST be `participantID`, its `text` MUST be the accumulated draft, its `attachments` MUST be empty and its `deliveryStatus` MUST be `.delivered`. The source comment gives the order: clearing first would blank the reply on screen for the moment between the two.
- **response-finish-timestamp-is-local**: The committed reply's `timestamp` MUST be the time the finish event was folded (`Date()`). The `stopReason` carried by `ChatEvent.responseFinished` is not read.
- **response-finish-empty-draft**: On `ChatEvent.responseFinished` with an empty draft, the component MUST yield only `InboundEvent.draftCleared` and MUST NOT yield a `messageReceived`. After either path the stored draft MUST be empty.
- **user-message-resolves-echo**: On `ChatEvent.userMessage`, the component MUST NOT yield a `Message`. When `unacknowledged` is non-empty it MUST remove the oldest pending `localID` and yield `InboundEvent.messageAccepted` (that `localID`, the session message's `id` as `serverID`, and the session message's `timestamp`), then `InboundEvent.messageDelivered` for the same `id` and `timestamp`. The reason is in the source: `ObservableChatViewModel.submitMessage` already appends the user's message optimistically, so relaying it would print everything the user types twice.
- **user-message-without-pending-ignored**: On `ChatEvent.userMessage` while `unacknowledged` is empty, the component MUST yield nothing.
- **transcript-replay**: On `ChatEvent.transcriptLoaded`, the component MUST yield one `InboundEvent.messageReceived` per message, in order. Each MUST use the message's `id` for both `id` and `localID`, its `text`, its `timestamp`, an empty attachment list and `deliveryStatus` `.delivered`, with `senderID` equal to `localParticipantID` for role `.user` and `participantID` for every other role.
- **tool-start-invokes-command**: On `ChatEvent.toolCall` with phase `.started`, the component MUST generate a fresh `UUID().uuidString` invocation id, append it to the open invocations for that tool name, and yield `InboundEvent.commandInvoked` for `participantID`. The invocation's `commandName` MUST be the tool name, `invokerID` MUST be `participantID`, `invokerKind` MUST be `.other`, `argumentsJSON` MUST be `"{}"` and `requestedAt` MUST be the current time. The source comment says `.other` is used because the tool is the persona's to call, never the local user's.
- **tool-complete-closes-oldest**: On `ChatEvent.toolCall` with phase `.completed`, the component MUST close the oldest open invocation of that tool name and yield `InboundEvent.commandCompleted` for `participantID` with `invocationID` set to that id, `ok` true, no `resultJSON`, no `errorMessage` and `completedAt` set to the current time. The event carries only a name and a phase, so correlation is oldest-first per name, the same correlation `PersonaChatCoordinator` makes for adh's wire format.
- **tool-complete-without-open-ignored**: On a `.completed` tool phase with no open invocation of that name, the component MUST yield nothing. When the last open invocation of a name is closed, the name's entry MUST be removed.

### Session state mapping

- **state-connecting**: On `ChatSessionState.connecting`, the component MUST yield `InboundEvent.statusChanged` for `participantID` with kind `.think`. It MUST NOT change `isResponding`.
- **state-responding**: On `ChatSessionState.responding`, the component MUST set `isResponding` and yield `statusChanged` with kind `.think`.
- **state-ready**: On `ChatSessionState.ready`, unless it is ignored under stale-ready-ignored, the component MUST clear `terminalReason`, `isResponding` and `inFlightLocalID`, yield `statusChanged` with a nil status, and then attempt to drain one queued send.
- **stale-ready-ignored**: After the component hands a text to `session.send(_:)`, it MUST ignore `.ready` states, yielding nothing and changing nothing, until the session shows that turn has started: a `userMessage`, a `.responding` state, a `responseStarted` or a `turnFailed`. `LocalChatSession` yields an initial `.ready` when it is subscribed, and if the pump folds that after a send, the component would believe the session idle mid-turn and forward the next send to a session that drops it.
- **state-closed**: On `ChatSessionState.closed`, the component MUST yield `statusChanged` with a nil status and then abandon the send in flight, as terminal-abandons-in-flight describes, with the reason "Not answered: the chat was closed." (`ChatSessionBackend.closedReason`), and then end the session's sends as terminal-fails-queue describes, with the reason "Not sent: the chat was closed." (`ChatSessionBackend.closedSendReason`).
- **state-failed**: On `ChatSessionState.failed(error)`, the component MUST yield `statusChanged` with a nil status, then abandon the send in flight with `error.message` as the reason, as terminal-abandons-in-flight describes, then end the session's sends as terminal-fails-queue describes with the reason "Not sent: " followed by `error.message` (`ChatSessionBackend.failedSendReason(_:)`), then yield `InboundEvent.transportError` carrying `error.message`.
- **terminal-fails-queue**: Ending the session's sends MUST set `terminalReason` to the given reason and then, for each queued send, oldest first, remove its `localID` from `unacknowledged` and yield `InboundEvent.messageFailed` for it with that reason, leaving `queuedSends` empty. A queue is otherwise released only by `.ready`, which a closed or failed session does not send, so the queued messages would sit at "sending" with no word to the user.
- **terminal-abandons-in-flight**: Abandoning the send in flight MUST clear `isResponding` and `awaitingTurnStart`, and, when `inFlightLocalID` is set, clear it, remove that `localID` from `unacknowledged` and yield `InboundEvent.messageFailed` for it with the given reason. A closed or failed session will never finish that turn, so without this its message would stay pending and a turn that never started would leave every later `.ready` ignored.
- **ready-after-terminal-honoured**: Because a terminal state clears `awaitingTurnStart`, a `.ready` that follows `closed` or `failed` MUST be treated as a real `.ready` under state-ready, not ignored as stale. A host can reopen a session after a terminal state, and the bridge has to follow it.

### Sending and queueing

- **send-returns-local-id**: `send(text:attachments:)` MUST generate a fresh `UUID().uuidString` `localID`, append it to `unacknowledged` unless the send is refused under send-refused-after-terminal, and return it. It does not itself yield an `InboundEvent`.
- **send-refused-after-terminal**: While `terminalReason` is set, `send(text:attachments:)` MUST NOT queue the text, forward it or add its `localID` to `unacknowledged`. It MUST return the `localID` and yield `InboundEvent.messageFailed` for it with `terminalReason` as the reason. That yield MUST come from a task on the actor started inside `send`, so that it follows the return: `ObservableChatViewModel.submitMessage` appends its optimistic echo only after `send` returns, and drops a failure for a `localID` it does not hold yet.
- **send-forwards-when-idle**: When no turn is in flight (`isResponding` false) and the send is not refused, `send(text:attachments:)` MUST mark the component as responding, record the `localID` as `inFlightLocalID`, set `awaitingTurnStart`, and call `session.send(_:)` with the text.
- **in-flight-tracks-the-forwarded-send**: `inFlightLocalID` MUST name the `localID` of the text most recently handed to `session.send(_:)`, set both when a send is forwarded directly and when a queued send is released. A `.ready` state MUST clear it before the queue is drained, and abandoning the send in flight (terminal-abandons-in-flight) clears it too. An echo does not clear it, because the session echoes the message before the turn runs and a turn can still fail after that.
- **send-queues-when-responding**: When a turn is in flight, `send(text:attachments:)` MUST append the text, paired with its `localID`, to `queuedSends` and MUST NOT call `session.send(_:)`. The source comment explains why: `LocalChatSession.send` is a silent no-op while a turn is in flight, the composer is not disabled and the error path in `InlineChatView.sendTapped` does nothing, so a message typed mid-turn would otherwise vanish with no trace.
- **queue-drains-one-per-ready**: Each `.ready` state MUST release at most one queued text, oldest first, by marking the component responding, recording its `localID` as `inFlightLocalID`, and calling `session.send(_:)`. The remaining texts stay queued until a later `.ready`.
- **attachments-dropped**: `send(text:attachments:)` MUST ignore its `attachments` argument and MUST NOT fail the send because of it. The source comment gives the reason: `ChatSession.send` takes text only, and failing the send would lose the words as well as the files.
- **send-never-throws**: `send(text:attachments:)` is declared `async throws` to satisfy `Backend` but MUST NOT throw on any input in this implementation.

### Failure reporting

- **turn-failed-reporting**: On `ChatEvent.turnFailed(error)`, the component MUST empty its draft and yield, in order, `InboundEvent.draftCleared`, then `InboundEvent.messageFailed` (when a target `localID` exists) with `reason` set to `error.message`, then `InboundEvent.transportError` with `error.message`. The source comment states why both channels are used: `messageFailed` is the failure line `InlineChatView` actually draws, while `transportError` is observable by a host but not drawn by that view.
- **turn-failed-target-selection**: The `localID` marked failed MUST be `inFlightLocalID`, the send whose turn failed, never a queued send. It MUST then be removed from `unacknowledged` if still there, and `inFlightLocalID` MUST be cleared. When no send is in flight, the component MUST yield `draftCleared` and `transportError` but no `messageFailed`.
- **turn-failed-keeps-queue**: A `turnFailed` MUST NOT clear `queuedSends` or `isResponding`. The queue is released by the next `.ready` the session reports.

### Backend operations with fixed behavior

- **typing-is-noop**: `setLocalTyping(_:)` MUST do nothing and MUST NOT throw. The source comment says the session has no typing channel, nobody is watching for one, and an error there would be a failure the user caused by typing.
- **widgets-refused**: `submitWidgetResponse(_:)` MUST always throw `ChatSessionBackend.UnsupportedOperation.widgets`. The source comment prefers saying so over accepting the response and discarding it.
- **unsupported-operation-description**: `UnsupportedOperation.widgets` MUST describe itself as "This chat has no interactive widgets to respond to."

### Session control

- **interrupt-abandons-unstarted-turn**: When `interrupt()` is called while `awaitingTurnStart` is set, it MUST first abandon the send in flight as terminal-abandons-in-flight describes, with the reason "Not sent: the reply was stopped first.". A forwarded send whose turn never shows a `userMessage`, `.responding`, `responseStarted` or `turnFailed` would otherwise hold `awaitingTurnStart` set for good, so every later `.ready` would be ignored and every later send would queue. A turn that has started is left to the session, which decides how it ends.
- **interrupt-clears-queue**: `interrupt()` MUST remove every queued send and then call `session.interrupt()` exactly once. The source comment gives the intent: what was about to happen no longer happens.
- **interrupt-fails-dropped-sends**: For each queued send that `interrupt()` removes, the component MUST, through the same routine as terminal-fails-queue but without setting `terminalReason`, remove its `localID` from `unacknowledged` and yield `InboundEvent.messageFailed` for that `localID` with the reason "Not sent: the reply was stopped first.", oldest first, before calling `session.interrupt()`. Left in `unacknowledged`, a dropped id would be resolved by the next echo, so the thrown-away message would show as delivered and the message actually sent would stay pending forever.
- **clear-forwards**: `clear()` MUST call `session.clear()` once and MUST NOT reset the component's own bookkeeping.
- **close-forwards**: `close()` MUST call `session.close()` once. It does not finish `inboundEvents` itself; that follows when the session ends its stream.

### Concurrency

- **actor-serialised-state**: Every mutation of the bookkeeping fields MUST run on the actor, from either the pump task or a caller of the actor's methods. The compiler enforces this, so there is no unordered access to a field.
- **no-timeout-no-cancellation-of-pump**: The component MUST NOT impose a timeout on a turn, and it holds no handle to cancel the pump task. The pump ends only when the session's stream ends. Recovery from a turn that never starts comes from `interrupt()` or a terminal state, not from a timer.

## Appearance

Not applicable — this is a headless protocol bridge, not a visual component.

## States

Not applicable — this is a headless protocol bridge, not a visual component. Its runtime state (idle versus `isResponding`, the pending-echo queue, the send queue and the open tool invocations) is described under Behavioral Requirements, not in a visual-state table.

## Accessibility

Not applicable — this is a headless protocol bridge, not a visual component.

## Conformance Test Vectors

Vectors are derived from `ChatSessionBackendTests`, which drives the component with a hand-scripted `ChatSession` and reads `inboundEvents` to its end. Persona is `persona` and the local user is `me`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-session-backend-001 | response-start-resets-draft, delta-accumulates-into-draft, response-finish-commits-message | Session emits `responseStarted("a1")`, `responseDelta("a1", "Hel")`, `responseDelta("a1", "lo")`, `responseFinished("a1", nil)` | Events include `draftUpdated` with "Hel", `draftUpdated` with "Hello", and `messageReceived` from `persona` with "Hello", with that message before the final `draftCleared` (`replyAccumulates`) |
| chat-session-backend-002 | send-returns-local-id, send-forwards-when-idle, user-message-resolves-echo | `send(text: "hi", attachments: [])`, then session emits `userMessage` with id `srv-1` | The session received exactly `["hi"]`; events are exactly `messageAccepted(localID, srv-1)` then `messageDelivered(srv-1)`, with no `messageReceived` (`sendAndEcho`) |
| chat-session-backend-003 | transcript-replay | Session emits `transcriptLoaded` with a user message "q" (id 1) and an assistant message "a" (id 2) | Events are `messageReceived` from `me` with "q", then `messageReceived` from `persona` with "a" (`transcriptLoaded`) |
| chat-session-backend-004 | tool-start-invokes-command, tool-complete-closes-oldest, tool-complete-without-open-ignored | Session emits `toolCall(search, started)`, `toolCall(search, completed)`, `toolCall(other, completed)` | Events are `commandInvoked` for "search" then `commandCompleted` with `ok` true; the unmatched "other" completion yields nothing (`toolPhases`) |
| chat-session-backend-005 | turn-failed-reporting, turn-failed-target-selection | `send("hi")` returns a `localID`, then session emits `turnFailed(ChatError("boom"))` | Events are exactly `draftCleared`, `messageFailed(localID, "boom")`, `transportError("boom")` (`failedTurn`) |
| chat-session-backend-006 | state-failed | Session emits `stateChanged(.failed(ChatError("down")))` | Events are exactly `statusChanged` with nil status, then `transportError("down")` (`sessionFailed`) |
| chat-session-backend-007 | send-queues-when-responding, queue-drains-one-per-ready | Three sends "one", "two", "three", then session emits `.responding` and one `.ready` | After the three sends the session has received `["one"]`; after one `.ready` it has received `["one", "two"]` (`queuedSendsDrainOnePerReady`) |
| chat-session-backend-008 | queue-drains-one-per-ready, state-responding | Three sends, then session emits `.responding`, `.ready`, `.responding`, `.ready` | The session has received `["one", "two", "three"]`, in order (`eachReadyReleasesNext`) |
| chat-session-backend-009 | interrupt-clears-queue | Sends "one" and "two", `interrupt()`, then session emits `.responding` and `.ready` | `session.interrupts` is 1 and the session has received only `["one"]` (`interruptDropsQueue`) |
| chat-session-backend-010 | clear-forwards | `clear()` | `session.clears` is 1 (`clearForwards`) |
| chat-session-backend-011 | close-forwards, stream-ends-with-session | `close()`, then iterate `inboundEvents` | `session.closes` is 1 and iteration ends with zero events (`closeEndsStream`) |
| chat-session-backend-012 | widgets-refused | `submitWidgetResponse(...)` with any response | Throws `ChatSessionBackend.UnsupportedOperation` (`widgetsUnsupported`) |
| chat-session-backend-013 | typing-is-noop | `setLocalTyping(true)` then `setLocalTyping(false)` | Neither throws and `inboundEvents` yields no event (`typingNoOp`) |
| chat-session-backend-014 | response-finish-empty-draft | Session emits `responseStarted("a1")` then `responseFinished("a1", nil)` with no deltas | Events include `statusChanged` with a status, then `draftCleared`, and no `messageReceived` (no test asserts this; derived from the source) |
| chat-session-backend-015 | attachments-dropped, send-never-throws | `send(text: "hi", attachments: [anyAttachment])` | Returns a `localID` without throwing and the session receives `["hi"]` (no test asserts this; derived from the source) |
| chat-session-backend-016 | interrupt-fails-dropped-sends, user-message-resolves-echo | `send("A")`, `send("B")` (queued), echo `srv-a`, `interrupt()`, `.ready`, `send("C")`, echo `srv-c` | The session received `["A", "C"]`; events include `messageAccepted(A, srv-a)`, `messageFailed(B, "Not sent: the reply was stopped first.")` and `messageAccepted(C, srv-c)`, and B is never accepted (`interruptFailsDroppedSends`) |
| chat-session-backend-017 | turn-failed-target-selection, in-flight-tracks-the-forwarded-send | `send("A")`, echo `srv-a`, `send("B")` (queued), `turnFailed("boom")`, `.ready`, echo `srv-b` | Events include `messageFailed(A, "boom")` and `messageAccepted(B, srv-b)`; B is never marked failed (`failedTurnMarksTheInFlightSend`) |
| chat-session-backend-018 | stale-ready-ignored, send-queues-when-responding | `send("one")`, then session emits `.ready` with no turn started, then `send("two")` | The session has received only `["one"]`; "two" is queued; after `.responding` and `.ready` it has received `["one", "two"]` (`readyBeforeTurnStartIsIgnored`) |
| chat-session-backend-019 | init-starts-pump | A session that, like `LocalChatSession`, drops events emitted with no subscriber; construct the bridge and `send("hi")` at once; the session echoes inside `send` | The echo resolves the send: events include `messageAccepted` for its `localID` (`subscribesBeforeInitReturns`) |
| chat-session-backend-020 | interrupt-abandons-unstarted-turn, interrupt-fails-dropped-sends | `send("one")` with no echo or state change ever, `send("two")` (queued), `interrupt()`, `send("three")` | The session received `["one", "three"]`; events are exactly `messageFailed(one, "Not sent: the reply was stopped first.")` then `messageFailed(two, "Not sent: the reply was stopped first.")` (`interruptRecoversATurnThatNeverStarted`) |
| chat-session-backend-021 | interrupt-abandons-unstarted-turn | `send("one")`, echo `srv-1` folded, `interrupt()`, `send("two")` | The session received only `["one"]` and "one" is never marked failed (`interruptLeavesAStartedTurn`) |
| chat-session-backend-022 | state-failed, state-closed, terminal-abandons-in-flight | On one session `send("one")` then `.failed("down")`; on another `send("two")` then `.closed` | Events are exactly `statusChanged` nil, `messageFailed(one, "down")`, `transportError("down")`; and exactly `statusChanged` nil, `messageFailed(two, "Not answered: the chat was closed.")` (`terminalStateAbandonsTheInFlightSend`) |
| chat-session-backend-023 | ready-after-terminal-honoured | `send("one")`, `.failed("down")`, `.ready` | Two `statusChanged` nil events, the last event being the one from `.ready` (`readyAfterTerminalStateIsHonoured`) |
| chat-session-backend-024 | state-failed, state-closed, terminal-fails-queue | On one session `send("one")`, `send("two")` (queued), `.failed("down")`; on another `send("one")`, `send("two")`, `send("three")`, `.closed` | Each session received only `["one"]`; events are exactly `statusChanged` nil, `messageFailed(one, "down")`, `messageFailed(two, "Not sent: down")`, `transportError("down")`; and exactly `statusChanged` nil, `messageFailed(one, "Not answered: the chat was closed.")`, `messageFailed(two, "Not sent: the chat was closed.")`, `messageFailed(three, "Not sent: the chat was closed.")` (`terminalStateFailsQueuedSends`) |
| chat-session-backend-025 | send-refused-after-terminal | On one session `.failed("down")` then `send("late")`; on another `.closed` then `send("late")` | Neither session received anything; events are exactly `statusChanged` nil, `transportError("down")`, `messageFailed(late, "Not sent: down")`; and exactly `statusChanged` nil, `messageFailed(late, "Not sent: the chat was closed.")` (`sendAfterTerminalStateIsRefused`) |
| chat-session-backend-026 | state-ready, send-refused-after-terminal | `.failed("down")`, `.ready`, `send("again")`, echo `srv-again` | The session received `["again"]`; events include `messageAccepted(again, srv-again)` and no failure for it (`readyAfterTerminalStateReopensSends`) |

## Edge Cases

- **Empty or missing input**: `send(text:attachments:)` performs no trimming and no emptiness check, so an empty `text` is forwarded to the session or queued like any other. MUST.
- **Reply with no deltas**: A `responseFinished` after no deltas yields only `draftCleared`, never an empty `messageReceived`. MUST.
- **Finish without a start**: `responseFinished` does not require a prior `responseStarted`; it commits whatever the stored draft holds, which is empty at construction. MUST.
- **Echo with nothing pending**: A `userMessage` echo while `unacknowledged` is empty (for example a session that echoes a message this bridge never sent) is ignored. MUST.
- **Completion with no matching start**: A tool `.completed` for a name with no open invocation is ignored. MUST.
- **Repeated tool name**: Two `.started` calls of one name close in start order; the second `.completed` closes the second invocation. MUST.
- **Failure with no pending send**: `turnFailed` with no send in flight (before any send, or after `.ready` closed the last turn) yields `draftCleared` and `transportError` only. MUST.
- **Failure after the echo was resolved**: `turnFailed` after `userMessage` has already acknowledged the in-flight message still marks that message, because `inFlightLocalID` outlives the echo. A message queued behind it is not touched and is released by the next `.ready`. MUST.
- **Boundary — queue depth**: `queuedSends` has no maximum size. Three sends during one turn release one text per `.ready`. MUST.
- **Ready before the turn starts**: A `.ready` folded after a send but before any sign that the send's turn began (the initial `.ready` a session yields on subscription, folded late) is ignored, so the component stays responding and keeps queuing. MUST.
- **Send straight after construction**: The subscription exists before `init` returns, so a send made at once loses none of the session's events. MUST.
- **Ready never arrives**: The queue is only released by `.ready`. A session that fails a turn and never reports `.ready` leaves queued texts held and `isResponding` set until `interrupt()` fails them or a terminal state fails them with the in-flight send. The component has no timeout or retry. MUST.
- **Queued sends at a terminal state**: `closed` or `failed` fails every queued message, oldest first, with "Not sent: the chat was closed." or "Not sent: " and the session's error, after the in-flight message's own failure line. None of them reaches the session. MUST.
- **Send after a terminal state**: After `closed` or `failed`, a send is refused: it returns its `localID`, nothing reaches the session, and a `messageFailed` with the same reason follows the return. A later honoured `.ready` lifts the refusal, so a host that reopens the session can send again. MUST.
- **Refusal after the stream ends**: A session that finishes its event stream on close (as `LocalChatSession` does) ends `inboundEvents` too, so a refusal yielded after that reaches no one. The send still does not reach the session. MUST (a consequence of stream-ends-with-session).
- **Attachments**: Attachments are dropped without any signal to the caller; the text is still sent. MUST (deliberate, per the source comment).
- **Concurrent access**: Calls from several tasks, and the pump task, are serialised by the actor. Two sends racing are ordered by actor entry, and each receives its own `localID`. MUST.
- **Backpressure**: The inbound buffer is unbounded, so a consumer that reads slowly accumulates events in memory rather than losing them. MUST.
- **Cancellation**: The component takes no part in task cancellation. `interrupt()` is the only mid-turn control: it abandons a send whose turn never started, fails each queued send, drops their ids from `unacknowledged`, clears the queue, then defers to `session.interrupt()`. MUST.
- **Interrupt with sends queued**: Every queued message gets a failure line saying it was not sent, and none of them can be matched to a later echo. A send in flight whose turn has started is not failed by the interrupt; the session decides how that turn ends. MUST.
- **Mismatched message ids**: `responseDelta` and `responseFinished` are folded without comparing their `messageID` to the open `responseStarted`. A delta from another response is appended to the current draft, and a finish commits the draft under whatever id it carries.
- **Clear during a response**: `clear()` only forwards to `session.clear()`. A half-built `draft`, the open tool invocations, the pending echoes and the queued sends are all left as they were.
- **Turn that never starts**: A forwarded send whose turn never produces a `userMessage`, `.responding`, `responseStarted` or `turnFailed` leaves `awaitingTurnStart` set, so later `.ready` states are ignored and later sends queue, until `interrupt()` or a `closed` or `failed` state abandons it. Either fails that message, clears `isResponding` and `awaitingTurnStart`, and lets the next send go straight to the session. MUST.
- **Echo racing an interrupt**: `interrupt()` judges whether the turn has started from the events already folded. An echo the session has emitted but the pump has not yet folded counts as not started, so the in-flight message is failed, and the late echo then resolves the next pending `localID`, if there is one. MUST (a consequence of the actor's ordering, not a choice).
- **Terminal state with a send in flight**: `closed` fails the in-flight message with "Not answered: the chat was closed." and `failed` with the session's error message, and a `.ready` that follows either is honoured. MUST.
- **Error states — dependency failure**: A failed turn or failed session is surfaced through `messageFailed` and `transportError` as described above; nothing is swallowed. The component itself has no network, file or process dependency.
- **Offline or disconnected state**: Not applicable to this component directly — it performs no I/O. A disconnected transport appears to it only as `ChatSessionState.failed` or `turnFailed` from the session, both handled above.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `session` | `any ChatSession` | none (required) | The chat engine to bridge. Its `events()` stream is subscribed once at construction. |
| `participantID` | `String` | none (required) | The participant that replies, status changes, drafts and tool calls are attributed to. Also the sender of replayed non-user messages. |
| `localParticipantID` | `String` | none (required) | The participant that replayed user messages are attributed to. The view model compares it with its own `localParticipantID` to choose which side a bubble lands on. |

The component reads no environment variable and no settings key. The inbound buffering policy is fixed at unbounded.

## Deep Linking

Not applicable: the component defines no URL scheme, route or navigation destination; it is a headless bridge between two chat contracts.

## Localization

- **unsupported-operation-string**: `UnsupportedOperation.widgets` carries a hardcoded English `errorDescription`, "This chat has no interactive widgets to respond to.", with no localization lookup. This is a user-facing error string stated as a fact.
- **interrupted-reason-string**: `ChatSessionBackend.interruptedReason`, the `messageFailed` reason given to each queued send that `interrupt()` throws away, is the hardcoded English "Not sent: the reply was stopped first.", with no localization lookup. It is drawn as the failure line under the message.
- **closed-reason-string**: `ChatSessionBackend.closedReason`, the `messageFailed` reason given to the send in flight when the session closes before answering it, is the hardcoded English "Not answered: the chat was closed.", with no localization lookup. It is drawn as the failure line under the message.
- **closed-send-reason-string**: `ChatSessionBackend.closedSendReason`, the `messageFailed` reason for a queued send when the session closes and for a send refused after it closed, is the hardcoded English "Not sent: the chat was closed.", with no localization lookup. `failedSendReason(_:)` prefixes the session's error message with the hardcoded English "Not sent: ".
- **forwarded-failure-text**: `messageFailed` and `transportError` pass the session's `ChatError.message` through unchanged, so their language is whatever the session produced.

## Accessibility Options

Not applicable: the component presents no UI, so it responds to no Reduce Motion, Increase Contrast or Differentiate Without Color setting.

## Feature Flags

Not applicable: the component contains no feature-flag or settings-key reference.

## Analytics

Not applicable: the component contains no analytics or event-tracking call.

## Privacy

- **Data collected**: The component handles the user's message text and the assistant's reply text, plus tool names. It adds no identifier beyond generated `UUID` local ids and invocation ids, and it holds no credential or token.
- **Storage**: In memory only: the current draft, pending local ids, the in-flight local id, the queue of unsent texts and the open tool invocation ids. Nothing is written to disk, and all of it is released with the actor.
- **Transmission**: None by this component. It forwards text to the injected `ChatSession`, which decides whether anything leaves the device. Dropped attachments are never forwarded.
- **Retention**: Queued texts and the accumulated draft are held only until released or cleared. `inFlightLocalID` is held until the turn it names ends.

## Logging

Not applicable: the component contains no logging call; failures are surfaced as `InboundEvent` values rather than logged.

## Platform Notes

- **SwiftUI**: The source is `packages/apple/AgenticDeveloperHubSDK/Core/Chat/ChatSessionBackend.swift`, in the `AgenticDeveloperHubSDKCore` framework beside the `ChatSession` protocol, and it imports `AgenticDeveloperHubSDK`. It imports no UI framework. A SwiftUI host constructs it with a `ChatSession` and hands it to the chat view model, which iterates `inboundEvents` and calls `send(text:attachments:)`, so SwiftUI binds to the model rather than to this type.
- **Compose**: Model `Backend` as a Kotlin interface with `val inboundEvents: Flow<InboundEvent>` and suspend functions. Hold the bookkeeping in one class that is only touched from a single-threaded dispatcher (a `CoroutineScope` with a `limitedParallelism(1)` dispatcher) in place of an actor, or guard it with a `Mutex`. Use `Channel<InboundEvent>(Channel.UNLIMITED)` exposed as `receiveAsFlow()` to keep the unbounded buffer. Use `StringBuilder` for the draft, `ArrayDeque<String>` for `unacknowledged` and an `ArrayDeque` of text and local-id pairs for `queuedSends`; use `UUID.randomUUID().toString()` for ids.
- **React/Web**: The web side keeps a twin, `ChatBackendAdapter`, next to `Backend` (named in the source comment). JavaScript is single-threaded, so the actor's serialisation needs no lock. Expose `inboundEvents` as an `AsyncIterable<InboundEvent>` fed from an unbounded array queue with a waiter list, keep `draft` as a string, `unacknowledged` and `queuedSends` as arrays (`shift()` for oldest-first) and `openInvocations` as a `Map<string, string[]>`, and use `crypto.randomUUID()` for ids.
- **AppKit / UIKit**: The component is `public actor ChatSessionBackend: Backend`. `inboundEvents`, the continuation, the session and the two participant ids are `nonisolated let`, so only the mutable bookkeeping is actor-isolated. The stream comes from `AsyncStream.makeStream(of:bufferingPolicy: .unbounded)`, and the pump is a `Task` started from `init` that awaits `pumpEvents()`. The bridged values (`BridgedMessage`, `BridgedCommandInvocation`, `BridgedCommandResult`) are private structs conforming to the toolkit's `Message`, `CommandInvocation` and `CommandResult` protocols, because the toolkit ships the protocols and no concrete conformer. The sibling `Backend` conformers named in the source comment are `PersonaChatCoordinator` and `ScriptedBackend`.
- **WinUI 3**: Implement as a C# class implementing the `Backend` interface, with one `SemaphoreSlim(1,1)` or a `Channel`-fed single reader loop in place of the actor so every bookkeeping mutation is serialised. Expose `inboundEvents` as `ChannelReader<InboundEvent>` from `Channel.CreateUnbounded<InboundEvent>()` (iterate with `ReadAllAsync()`); `ChannelWriter.TryWrite` is thread-safe and `Complete()` replaces `finish()`. Use `Task.Run` to start the pump over `IAsyncEnumerable<ChatEvent>` from the session. Use `StringBuilder` for the draft, `Queue<(string Text, string LocalId)>` for `queuedSends`, `List<string>` for `unacknowledged` and `Dictionary<string, Queue<string>>` for `openInvocations`; `Guid.NewGuid().ToString()` for ids and `DateTimeOffset.UtcNow` for timestamps. `UnsupportedOperation` becomes a custom `Exception` subclass whose `Message` is the English description. For a XAML chat view, raise `PropertyChanged` or update an `ObservableCollection<Message>` on the UI `DispatcherQueue`, not from the pump thread. The source never raises UI notifications itself, so this marshalling belongs in the view model that consumes `inboundEvents`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/Chat/ChatSessionBackend.swift` | confirmed (1.0.6) |

## Design Decisions

**Decision**: Deltas are accumulated inside the bridge, and `draftUpdated` always carries the whole draft.
**Rationale**: `InboundEvent.draftUpdated` replaces the previous draft while `ChatEvent.responseDelta` carries only the newest chunk. The source comment records that forwarding chunks verbatim leaves every reply with only its last token and no error to catch it.
**Approved**: pending

**Decision**: A `ChatEvent.userMessage` is not relayed as a `Message`; it resolves the pending `localID` with `messageAccepted` and `messageDelivered`.
**Rationale**: The view model appends the user's message optimistically on submit, so relaying the session's echo would show every typed message twice. Pending ids form a FIFO queue because a second send can arrive while the first turn is still running.
**Approved**: pending

**Decision**: Sends made while a turn is in flight are queued and released one per `.ready`, rather than forwarded or refused.
**Rationale**: `LocalChatSession.send` is a silent no-op during a turn, and the composer is not disabled, so a forwarded send would vanish. Releasing one per `.ready` lets each queued turn run to completion before the next starts. `interrupt()` clears the queue because an interrupt means the pending work no longer happens, and it fails each dropped message by its `localID`, which is why a queued send keeps its id: the user sees what was not sent, and the echo queue stays aligned with what the session actually received.
**Approved**: pending

**Decision**: A `closed` or `failed` session fails every queued send and refuses later sends with a failure, until a `.ready` reopens it.
**Rationale**: The queue waits for a `.ready` that a closed or failed session does not send, so its messages would otherwise sit at "sending" without a word, and a send after the end would be queued or forwarded to a session that cannot answer. Refusing with `messageFailed` gives the same failure line an interrupt gives. The refusal is yielded from a task on the actor so it lands after `send` returns, because the view model adds its optimistic echo only then. A `.ready` lifts the refusal because a host can reopen a session after either state.
**Approved**: pending

**Decision**: A failed turn is reported through both `messageFailed` and `transportError`, against the send that is in flight.
**Rationale**: `messageFailed` is the only failure channel `InlineChatView` draws, while `transportError` is for hosts that observe it. The session echoes a message before its turn runs, so by the time a turn fails its id has usually left `unacknowledged`, and the oldest pending id is then a queued message the session has not seen. The bridge therefore remembers which `localID` it last handed to `session.send(_:)` and fails that one.
**Approved**: pending

**Decision**: Attachments are dropped, not refused.
**Rationale**: `ChatSession.send` takes text only, and failing the send would lose the words as well as the files. The source comment says a session that grows an attachment channel is what fixes this. A caller gets no signal that attachments were discarded.
**Approved**: pending

**Decision**: Tool calls are bridged with `argumentsJSON` of `"{}"`, `ok` true and no result payload, and a `.other` invoker kind.
**Rationale**: `ChatEvent.toolCall` carries only a name and a phase, so there is nothing to put in arguments or results. A completion is therefore always reported as successful, and a failed tool call is not distinguishable on this path.
**Approved**: pending

**Decision**: `setLocalTyping(_:)` is a silent no-op and `submitWidgetResponse(_:)` always throws.
**Rationale**: Typing has no channel in a `ChatSession` and nobody watches for it, and an error there would be a failure the user caused by typing. A widget response can only exist if a widget was presented, which nothing on this side can do, so refusing is clearer than accepting and discarding.
**Approved**: pending

**Decision**: The type is an `actor`, and `inboundEvents` is unbounded.
**Rationale**: It follows the toolkit's other `Backend` conformers (`PersonaChatCoordinator`, `ScriptedBackend`). `Backend` is `Sendable` and not `@MainActor`, and an actor holds that isolation rather than asserting it. An unbounded stream is the only policy that cannot drop a token from the middle of a reply.
**Approved**: pending

**Decision**: The component sits in the Core chat framework beside `ChatSession`, not in the host that first used it.
**Rationale**: It moved here from Bitbag (adh-daemon), where it began internal. This framework already links and imports the SDK, so it is the lowest tier that can see both contracts, and the web twin `ChatBackendAdapter` sits next to `Backend` for the same reason.
**Approved**: pending

**Decision**: The bridge subscribes to the session in `init`, and ignores a `.ready` that arrives after a send and before that send's turn shows any sign of starting.
**Rationale**: `LocalChatSession` drops events emitted before it has a subscriber and yields an initial `.ready` when it gets one. Subscribing inside the pump task raced the first send on both counts: the turn's echo and early deltas could be lost, or the initial `.ready` could be folded after the send and mark the session idle mid-turn. Subscribing synchronously closes the first race; a `.ready` is only trusted once the turn it would end has begun, which closes the second without depending on task scheduling. A turn that never begins would hold that wait forever, so `interrupt()` and a `closed` or `failed` state abandon it, fail its message and clear the wait. No timeout was added: the bridge has no timer anywhere, and a turn's length is the session's business.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Notes: should-separate-ui-logic-and-data passes because the component only translates between two chat contracts; it performs no I/O, owns no transcript, and leaves rendering to the chat view and reduction to the view model. must-unit-test-business-logic is partial because `ChatSessionBackendTests` covers accumulation, echo resolution, transcript replay, tool phases, turn and session failure, queueing and draining, a `.ready` folded before the sent turn starts, subscription before `init` returns, interrupt and the failure of the sends it drops, an interrupt or terminal state abandoning a turn that never started, a `.ready` after a terminal state, queued sends failed and later sends refused at a terminal state, a failed turn marking the in-flight send, clear, close, the widget refusal and the typing no-op, but not the empty-draft finish, the dropped attachments, the `connecting` state, or repeated tool names (vectors 014 and 015 are derived from the source, not from a test). should-return-typed-errors is partial because failures reach the caller through `messageFailed`, `transportError` and `UnsupportedOperation`, yet dropped attachments and always-successful tool completions give no signal. must-make-user-facing-strings-localizable fails because the `UnsupportedOperation.widgets` description and the `interruptedReason`, `closedReason`, `closedSendReason` and `failedSendReason` failure texts are English literals with no localization lookup.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.7 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.6 | 2026-11-29 | Mike Fullerton | A closed or failed session fails every queued send and refuses later sends with messageFailed until a ready reopens it |
| 1.0.5 | 2026-11-29 | Mike Fullerton | Interrupt and a terminal state abandon a turn that never started: the in-flight send is failed and the wait for its turn cleared; a ready after a terminal state is honoured |
| 1.0.4 | 2026-11-29 | Mike Fullerton | verified against the code: state-ready and send fields, vector requirement columns, privacy, platform notes, compliance coverage |
| 1.0.3 | 2026-11-29 | Mike Fullerton | subscribe to the session in init; ignore a ready folded before the sent turn starts (review f7) |
| 1.0.2 | 2026-11-29 | Mike Fullerton | a failed turn marks the in-flight send, not a queued one; lastLocalID replaced by inFlightLocalID (review f4) |
| 1.0.1 | 2026-11-29 | Mike Fullerton | interrupt fails each dropped queued send and drops its id from unacknowledged (review f3) |
| 1.0.0 | 2026-11-29 | Mike Fullerton | Initial creation |
