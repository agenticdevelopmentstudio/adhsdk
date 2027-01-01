
The design's Cases table names the tests for this contract in `AgentTriggerTests`, under `Tests/AgenticDeveloperHubSDKAgentsTests/`. The recipe is written before the code, so those tests do not exist yet; each vector below names the case it corresponds to. Vectors for the SHOULD requirements: this ingredient has none.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| trigger-001 | trigger-skip-off, trigger-mode-default | A stored enabled agent with `arrival` off; `trigger(agentId:input:mode:)` with `mode` nil | Returns `skipped`; the agent has no new session. |
| trigger-002 | trigger-skip-unknown-agent | `trigger` with an `agentId` no stored agent has, `mode` `before` | Returns `skipped`; no session exists for any agent. |
| trigger-003 | trigger-skip-disabled-agent | An agent with `enabled` false and `arrival` `before` | Returns `skipped`; no session is created. |
| trigger-004 | trigger-mode-override, trigger-skip-off | An agent with `arrival` `before`; `trigger` with `mode` `off` | Returns `skipped`. |
| trigger-005 | trigger-mode-override, after-returns-started | An agent with `arrival` off; `trigger` with `mode` `after` and a model whose turn takes 10 s | Returns `started(session)` before the turn finishes. |
| trigger-006 | trigger-own-session, trigger-session-title, trigger-message-contains-input, trigger-message-asks-reason | `trigger` with `TriggerInput(kind: "k", title: "T", payloadJSON: "{\"a\":1}")` in `after` mode | The session of the returned id is titled `Arrival: T`; its first user message contains `k` and `{"a":1}` and asks for a reason on every change. |
| trigger-007 | trigger-own-session | Two `trigger` calls for the same agent with different inputs | The two returned session ids differ. |
| trigger-008 | after-detached, after-no-deadline | `after` mode, `deadlineSeconds` 1, a turn that takes 3 s | `trigger` returns `started` at once; the turn is still running at 1 s and finishes at 3 s with its own stop reason, not `interrupted`. |
| trigger-009 | before-awaits, before-decided | `before` mode, `deadlineSeconds` 5, a turn that finishes in 0.1 s | Returns `decided` whose `sessionId` is the run's session. |
| trigger-010 | before-timeout-interrupts, before-timeout-outcome, before-late-result-never-acts (case 6.6, `testBeforeTimesOutAndInterrupts`) | `before` mode, `deadlineSeconds` 0.2, a turn that would take 5 s | Returns `timedOut(session)` after about 0.2 s; the turn ends with stop reason `interrupted`; nothing the turn would have produced later is used. |
| trigger-011 | before-failed, before-failed-message (case 6.7, `testBeforeTurnFailureReturnsFailed`) | `before` mode, a turn that fails | Returns `failed`; the string is the failure's message. |
| trigger-012 | before-failed (case 6.8, `testNoModelReturnsFailed`) | `before` mode, no enabled model in the registry | Returns `failed`. |
| trigger-013 | before-approvals-expire (case 6.15, `testAskInsideBeforeExpiresAtDeadline`) | `before` mode, `deadlineSeconds` 0.2, a tool whose permission is `ask` called in the turn, nobody answers | Returns `timedOut`; the approval request's status is `expired`. |
| trigger-014 | before-changes-before-deadline-stay | `before` mode, a turn that changes a record at 0.1 s and would continue past a 0.3 s deadline | Returns `timedOut`; the changed record keeps its change. |
| trigger-015 | arrival-agents-filter, arrival-agents-reads-stored | Stored agents: A enabled `before`, B enabled `after`, C enabled off, D disabled `before` | `arrivalAgents()` returns A and B only. |
| trigger-016 | arrival-agents-signature, arrival-agents-purpose | `arrivalAgents()` called from a synchronous function that is not on the host's actor | The call compiles and returns without `await`. |
| trigger-017 | default-deadline-two, default-deadline-applies-to-new | `AgentDefinition(id:name:prompt:model:)` with no `deadlineSeconds`; the same definition decoded from JSON without `deadlineSeconds` | Both have `deadlineSeconds` 2. |
| trigger-018 | default-deadline-stored-kept | An agent stored with `deadlineSeconds` 30 before the change, read after it | `deadlineSeconds` is still 30. |
| trigger-019 | trigger-input-fields, trigger-input-codable, trigger-input-opaque | `TriggerInput(kind: "a", title: "b", payloadJSON: "not json")` encoded and decoded | The decoded value equals the original; `payloadJSON` is the same string. |
| trigger-020 | trigger-outcome-cases, trigger-outcome-session-id, trigger-decision-fields | A switch over a `TriggerOutcome` with the five cases | The switch is exhaustive with those five cases; `started` and `timedOut` bind a `UUID`, `decided` binds a `TriggerDecision` with `sessionId`, `stopReason` and `text`. |
| trigger-021 | before-deadline-source | `deadlineSeconds` 0.2 in the stored definition, `before` mode | The timeout fires at about 0.2 s, not at 2 s or 30 s. |
| trigger-022 | trigger-message-asks-reason (case 6.17, `testTriggerMutationLoggedAsAgent`) | A trigger whose agent calls a mutating tool and passes the reason | The activity entry for the change is attributed to the agent and carries the reason. |

