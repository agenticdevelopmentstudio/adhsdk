
- **Empty title**: `TriggerInput.title` empty. The source does not reject it; `trigger` MUST still run and title the session `Arrival: ` followed by the empty title.
- **Empty or non-JSON payload**: `payloadJSON` empty or not valid JSON. The SDK MUST NOT validate it (`trigger-input-opaque`) and MUST still put the string in the user message.
- **Deadline of zero or less**: `deadlineSeconds` of 0 or below on a `before` agent is a deadline that has already passed: `trigger` interrupts the turn at once and returns `timedOut`. Hosts that accept a deadline from a user (an HTTP route or a CLI flag) refuse values outside 1 to 3600 seconds before saving the definition.
- **No model available**: a `before` turn fails because no model is available. `trigger` MUST return `failed` (`before-failed`); the caller's fallback is the host's decision.
- **Turn fails in `after` mode**: the turn is detached, so a failure is not returned to the caller. The caller already holds `started(session)` and MAY read the session's events to learn of the failure.
- **Agent changed after `arrivalAgents()`**: an agent that `arrivalAgents()` listed is disabled or set to `off` before `trigger` runs. `trigger` MUST read the stored definition again and return `skipped` (`trigger-skip-disabled-agent`, `trigger-skip-off`).
- **Concurrent triggers**: several arrivals trigger the same agent at once, or several agents run in parallel under their own deadlines. Each run MUST get its own session (`trigger-own-session`), so no run shares a turn or a deadline with another and the single-turn-per-session rule is never hit.
- **Late result**: the turn finishes just after the deadline. `trigger` MUST have returned `timedOut` and the result MUST NOT act (`before-late-result-never-acts`).
- **Tool asks for approval**: a tool in the turn waits for a person. At the deadline the approval expires and the turn is interrupted (`before-approvals-expire`); a person who answers afterwards changes nothing.
- **Error states of a dependency**: a failure of the model or of its plugin is a turn failure (`failed`); the source defines no retry.
- **Offline or disconnected state**: not applicable as a contract of this ingredient; the model's availability is covered by the no-model edge case.

