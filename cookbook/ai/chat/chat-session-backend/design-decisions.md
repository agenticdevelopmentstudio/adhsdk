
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

