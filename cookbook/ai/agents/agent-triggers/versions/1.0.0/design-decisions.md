
**Decision**: A `before` run interrupts the turn at the deadline and returns `timedOut`, instead of abandoning the turn and letting it finish in the background.
**Rationale**: An abandoned turn could still change a record after the host has released the arrival, so a late result would act. Interrupting it makes "a late result never acts" hold, and it bounds an approval a tool asks for, because the approval expires with the turn. A change made before the deadline stays in the store and in the activity log, where it can be undone.
**Approved**: pending

**Decision**: Each run gets its own session titled `Arrival: <title>`.
**Rationale**: One turn can run per session at a time, and several arrivals can trigger the same agent at once, so a shared session would refuse the second turn. A session per run also keeps each decision readable on its own, and the title names the arrival it was for.
**Approved**: pending

**Decision**: The user message asks for a reason on every change.
**Rationale**: The agent's changes are logged with the reason the tool was given, so a person reviewing the activity can see why an arrival was altered. The message is the only place the host can ask for it.
**Approved**: pending

**Decision**: `arrivalAgents()` is `nonisolated` and synchronous, while `trigger` is `async`.
**Rationale**: A host must decide whether to hold an arrival in the code path that receives it, which cannot await; knowing which agents are on `before` or `after` is enough for that. The awaiting happens afterwards, in a task of the host's.
**Approved**: pending

**Decision**: `AgentDefinition.defaultDeadlineSeconds` goes from 30 to 2, and a stored definition keeps its value.
**Rationale**: A `before` agent holds an arrival until it answers or the deadline passes, so a long default would delay every arrival; 2 is the default of the parent design. Rewriting stored definitions would change a choice someone may have made on purpose, so only new definitions get the new default.
**Approved**: pending

**Decision**: `trigger` returns a `TriggerOutcome` and never throws; a problem becomes `skipped` or `failed`.
**Rationale**: The caller is a host in the middle of handling an arrival, and its only question is what to do with that arrival; one value with five cases answers it without a separate error path.
**Approved**: pending

**Decision**: `skipped`, `failed` and `timedOut` all leave the arrival to the host's fallback, which this ingredient does not define.
**Rationale**: The SDK knows nothing about what arrived, so it cannot say what unchanged means; the host's design states that the fallback is the unchanged arrival.
**Approved**: pending

