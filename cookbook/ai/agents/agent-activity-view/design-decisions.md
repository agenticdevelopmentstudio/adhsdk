**Decision**: The filter and the search run on the client over the entries held.
**Rationale**: The log is small and already loaded whole (`limit: -1`), the live feed keeps it current, and filtering locally keeps typing instant and avoids a query per keystroke.
**Approved**: pending

**Decision**: Undo entries are loaded but not listed.
**Rationale**: A change and its undo would otherwise read as two rows; hiding the undo and marking the original `Undone` says the same thing once, and the held undo entry names who undid it in the tooltip.
**Approved**: pending

**Decision**: The second line has a fixed order: approval, caller, trigger, reason.
**Rationale**: It matches the mockup rows: `approved by you · “…”`, `mcp-client · “…”`, `on arrival · “…”`.
**Approved**: pending

**Decision**: A label struct carries the caller, trigger, undo-caller and unavailable text.
**Rationale**: The view is shared with other apps, so it cannot know that `rooster-cli` reads `rooster CLI`; the host maps its own names and wording.
**Approved**: pending

**Decision**: A refusal shows in the trailing cell for 4 seconds instead of an alert.
**Rationale**: An alert for a refused undo interrupts a list that is meant to be browsed; the cell is where the reader's eyes already are, and the reload after `already_undone` or `conflict` fixes the cause.
**Approved**: pending

**Decision**: The window reloads when it becomes key, in addition to the live feed.
**Rationale**: A feed can miss items while the transport reconnects; a reload on focus bounds how stale the table can be without a reconnect hook.
**Approved**: pending
