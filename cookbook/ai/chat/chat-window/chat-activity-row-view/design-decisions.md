**Decision**: The view never changes its own state on an Undo click; it disables the button and waits for the host.
**Rationale**: The undo can be refused (a conflict, a changed notice). Showing `Undone` before the daemon agrees would be a false claim, so the source of truth stays the activity feed.
**Approved**: pending

**Decision**: A read-only tool call produces the same row with no Undo, ending in the done state.
**Rationale**: Read-only calls leave no activity entry to undo, and the mockup shows only changes. The row stays as one quiet line so the transcript still shows what the agent looked at.
**Approved**: pending

**Decision**: The failed state puts the failure text where Undo would be.
**Rationale**: A refused call changed nothing, so there is nothing to undo, and the reason it was refused is the thing the reader needs next. The card keeps its normal border so a refusal does not read as an app error.
**Approved**: pending
