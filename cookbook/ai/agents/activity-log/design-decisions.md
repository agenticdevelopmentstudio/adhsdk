
**Decision**: `markUndone` succeeds only when `undoneAt` is null and is atomic, rather than the host checking `undoneAt` first and writing after.
**Rationale**: a check-then-write could let two concurrent undos both run the inverse's effect on one entry; the atomic conditional write gives exactly one winner. The design states "atomic; it succeeds only when `undoneAt` is null."
**Approved**: pending

**Decision**: undo runs the inverse without the permission gate.
**Rationale**: the design states "undo is the user's action"; gating it would let a `never` permission trap a user who wants to reverse a change.
**Approved**: pending

**Decision**: `undoTools` are separate from `tools` and are never offered to a model, over MCP or in `GET /agent/tools`.
**Rationale**: an inverse may need a tool (for example one that restores a deleted notice) that no model should be able to call; only undo runs it.
**Approved**: pending

**Decision**: only mutating, successful runs that reported `changed == true` are recorded.
**Rationale**: the design says this "rules out double entries and no-op entries"; a run that changed nothing has nothing to undo.
**Approved**: pending

**Decision**: an empty reason is stored as nil and the display text "(no reason given)" is a consumer concern.
**Rationale**: storing the display text would put English into the data; nil keeps the record neutral.
**Approved**: pending

**Decision**: an undo is itself an entry with its own inverse, `undoOf` and reason `Undo: <original summary>`, and the original is marked undone only after the undo entry exists.
**Rationale**: the log then explains every change including reversals, and `undoneBy` can point at a real entry; the order means a failed inverse leaves the original undoable.
**Approved**: pending

**Decision**: this is a recipes-first spec; the source is a stub and the test vectors come from the design, not from existing tests.
**Rationale**: the repository writes the recipe before the code, so the design section 1.3 is the source of truth until the code lands, after which the recipe and the code must be checked against each other.
**Approved**: pending

**Decision**: A denied or expired ask is recorded, with no inverse; a `never` refusal is not.
**Rationale**: A denial is something the user decided, and the activity view and the chat card need it to say what happened; a `never` refusal is a standing rule firing, with nothing decided, and recording each would bury the log.
**Approved**: pending

**Decision**: The approval is stored on the entry rather than as a separate table.
**Rationale**: The reader of the log wants the change and how it was authorised in one row, and an approval that has no change (a denial) still has an entry, so one record carries both.
**Approved**: pending

**Decision**: `trigger` is a plain optional string, with `notice` the only value so far.
**Rationale**: Hosts and the app turn it into display text (`on arrival`); a string lets another trigger be added without changing the entry's shape.
**Approved**: pending

**Decision**: The feed is live-only and a consumer loads history with `entries`.
**Rationale**: One path for history and one for change keeps `feed()` free of a query and a cursor; subscribe, then load, then apply what arrived, is enough for an exact view.
**Approved**: pending
