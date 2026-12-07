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
