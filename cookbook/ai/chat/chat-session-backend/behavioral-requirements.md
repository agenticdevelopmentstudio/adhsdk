
### Construction and stream lifecycle

- **actor-isolation**: The component MUST be an `actor` so that its mutable bookkeeping (`draft`, `unacknowledged`, `inFlightLocalID`, `awaitingTurnStart`, `isResponding`, `queuedSends`, `openInvocations`) is only touched serially. `inboundEvents` is `nonisolated` so a consumer can iterate it without hopping onto the actor.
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
- **state-ready**: On `ChatSessionState.ready`, unless it is ignored under stale-ready-ignored, the component MUST clear `isResponding` and `inFlightLocalID`, yield `statusChanged` with a nil status, and then attempt to drain one queued send.
- **stale-ready-ignored**: After the component hands a text to `session.send(_:)`, it MUST ignore `.ready` states, yielding nothing and changing nothing, until the session shows that turn has started: a `userMessage`, a `.responding` state, a `responseStarted` or a `turnFailed`. `LocalChatSession` yields an initial `.ready` when it is subscribed, and if the pump folds that after a send, the component would believe the session idle mid-turn and forward the next send to a session that drops it.
- **state-closed**: On `ChatSessionState.closed`, the component MUST clear `isResponding` and yield `statusChanged` with a nil status. It does not drain the queue.
- **state-failed**: On `ChatSessionState.failed(error)`, the component MUST clear `isResponding`, yield `statusChanged` with a nil status, and yield `InboundEvent.transportError` carrying `error.message`. It does not drain the queue.

### Sending and queueing

- **send-returns-local-id**: `send(text:attachments:)` MUST generate a fresh `UUID().uuidString` `localID`, append it to `unacknowledged`, and return it. It does not itself yield an `InboundEvent`.
- **send-forwards-when-idle**: When no turn is in flight (`isResponding` false), `send(text:attachments:)` MUST mark the component as responding, record the `localID` as `inFlightLocalID`, set `awaitingTurnStart`, and call `session.send(_:)` with the text.
- **in-flight-tracks-the-forwarded-send**: `inFlightLocalID` MUST name the `localID` of the text most recently handed to `session.send(_:)`, set both when a send is forwarded directly and when a queued send is released. A `.ready` state MUST clear it before the queue is drained. An echo does not clear it, because the session echoes the message before the turn runs and a turn can still fail after that.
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

- **interrupt-clears-queue**: `interrupt()` MUST remove every queued send and then call `session.interrupt()` exactly once. The source comment gives the intent: what was about to happen no longer happens.
- **interrupt-fails-dropped-sends**: For each queued send that `interrupt()` removes, the component MUST remove its `localID` from `unacknowledged` and yield `InboundEvent.messageFailed` for that `localID` with the reason "Not sent: the reply was stopped first.", oldest first, before calling `session.interrupt()`. Left in `unacknowledged`, a dropped id would be resolved by the next echo, so the thrown-away message would show as delivered and the message actually sent would stay pending forever.
- **clear-forwards**: `clear()` MUST call `session.clear()` once and MUST NOT reset the component's own bookkeeping.
- **close-forwards**: `close()` MUST call `session.close()` once. It does not finish `inboundEvents` itself; that follows when the session ends its stream.

### Concurrency

- **actor-serialised-state**: Every mutation of the bookkeeping fields MUST run on the actor, from either the pump task or a caller of the actor's methods. The compiler enforces this, so there is no unordered access to a field.
- **no-timeout-no-cancellation-of-pump**: The component MUST NOT impose a timeout on a turn, and it holds no handle to cancel the pump task. The pump ends only when the session's stream ends.

