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
