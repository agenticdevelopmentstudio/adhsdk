
### Data shapes

- **trigger-input-fields**: `TriggerInput` MUST carry three string fields: `kind`, `title` and `payloadJSON`.
- **trigger-input-codable**: `TriggerInput` MUST be `Codable`, `Sendable` and `Equatable`.
- **trigger-input-opaque**: The SDK MUST NOT interpret `kind` or `payloadJSON`; `kind` names the arrival and `payloadJSON` carries it, both as the host supplied them.
- **trigger-decision-fields**: `TriggerDecision` MUST carry `sessionId` (the session of the run), `stopReason` (optional) and `text`.
- **trigger-decision-text**: `TriggerDecision.text` MUST hold the assistant text the turn produced, which is every `text_delta` of the turn joined in order (thinking is not included); it is empty when the turn produced no text.
- **trigger-outcome-cases**: `TriggerOutcome` MUST have exactly five cases: `skipped(String)`, `started(UUID)`, `decided(TriggerDecision)`, `timedOut(UUID)` and `failed(String)`.
- **trigger-outcome-session-id**: `started` and `timedOut` MUST carry the id of the session created for the run.

### trigger

- **trigger-signature**: `AgentHost.trigger(agentId:input:mode:)` MUST be an `async` method that takes an agent id, a `TriggerInput` and an optional `ArrivalMode` (default nil), and returns a `TriggerOutcome` without throwing.
- **trigger-mode-default**: When `mode` is nil, `trigger` MUST use the agent's `arrival`.
- **trigger-mode-override**: When `mode` is given, `trigger` MUST use it in place of the agent's `arrival`.
- **trigger-skip-off**: When the mode is `off`, `trigger` MUST return `skipped` and MUST NOT create a session.
- **trigger-skip-unknown-agent**: When no stored agent has `agentId`, `trigger` MUST return `skipped` and MUST NOT create a session.
- **trigger-skip-disabled-agent**: When the agent is disabled, `trigger` MUST return `skipped` and MUST NOT create a session.
- **trigger-skip-reason**: The string of a `skipped` outcome MUST say why the agent was skipped.
- **trigger-own-session**: Every run that is not skipped MUST get its own new session for the agent.
- **trigger-session-title**: The session of a run MUST be titled `Arrival: <title>`, where `<title>` is `TriggerInput.title`.
- **trigger-message-contains-input**: The user message of the run MUST give the input's `kind` and its `payloadJSON`.
- **trigger-message-asks-reason**: The user message of the run MUST ask the agent for a reason on every change it makes.

### after

- **after-detached**: In `after` mode, `trigger` MUST start the turn without waiting for it to finish.
- **after-returns-started**: In `after` mode, `trigger` MUST return `started` carrying the session id as soon as the turn is started.
- **after-no-deadline**: In `after` mode, `trigger` MUST NOT interrupt the turn at `deadlineSeconds`.

### before

- **before-awaits**: In `before` mode, `trigger` MUST wait for the turn to finish, for at most the agent's `deadlineSeconds`.
- **before-decided**: In `before` mode, when the turn finishes within the deadline, `trigger` MUST return `decided` carrying a `TriggerDecision` for the run's session.
- **before-failed**: In `before` mode, when the turn fails within the deadline, `trigger` MUST return `failed`; a turn fails, for example, when no model is available.
- **before-failed-message**: The string of a `failed` outcome MUST be the failure's message.
- **before-session-ended**: In `before` mode, when the turn's stream ends with neither `turn_finished` nor `turn_failed` (the session was deleted mid-run), `trigger` MUST return `failed("The session ended before the turn finished")` at once, never `timedOut`.
- **before-timeout-interrupts**: In `before` mode, at the deadline `trigger` MUST interrupt the run's turn.
- **before-timeout-outcome**: In `before` mode, at the deadline `trigger` MUST return `timedOut` carrying the run's session id.
- **before-late-result-never-acts**: In `before` mode, a result the turn produces after the deadline MUST NOT be used to act on the arrival.
- **before-approvals-expire**: In `before` mode, an approval requested inside a turn that is interrupted at the deadline MUST expire with the turn, so the deadline also bounds a tool that asks.
- **before-changes-before-deadline-stay**: In `before` mode, a change a tool made before the deadline MUST remain after the turn is interrupted; interrupting the turn does not undo it.
- **before-deadline-source**: The deadline for a `before` run MUST be the agent's stored `deadlineSeconds`, a number of seconds.
- **before-deadline-cap**: A stored `deadlineSeconds` above `AgentDefinition.maxDeadlineSeconds` (3600) MUST be waited as 3600, and one that is not above 0 (NaN included) MUST interrupt at once; no stored value may crash the host.

### arrivalAgents

- **arrival-agents-signature**: `arrivalAgents()` MUST be `nonisolated`, synchronous and `throws`, and return `[AgentDefinition]`.
- **arrival-agents-reads-stored**: `arrivalAgents()` MUST read the stored agent definitions.
- **arrival-agents-filter**: `arrivalAgents()` MUST return only agents that are enabled and whose `arrival` is not `off`.
- **arrival-agents-purpose**: `arrivalAgents()` MUST be callable from a synchronous caller without awaiting, so that the caller can decide whether to hold an arrival before it calls `trigger`.

### Deadline default

- **default-deadline-two**: `AgentDefinition.defaultDeadlineSeconds` MUST be 2.
- **default-deadline-applies-to-new**: A definition created without an explicit `deadlineSeconds`, or decoded without one, MUST take `AgentDefinition.defaultDeadlineSeconds`.
- **default-deadline-stored-kept**: A definition already stored MUST keep its stored `deadlineSeconds`; the new default MUST NOT rewrite it.

