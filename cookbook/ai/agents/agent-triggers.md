---
id: 52eb068b-e4d0-428d-89c9-57bc5bb7f3af
title: "Agent Triggers"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "How a host hands something new that arrived to an agent: TriggerInput, TriggerOutcome, AgentHost.trigger with off, after and before arrival, a deadline, and arrivalAgents."
platforms:
  - swift
  - macos
tags:
  - agents
  - triggers
  - arrival
  - deadline
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Agent Triggers

## Overview

An agent trigger is the way a host puts something that has just arrived in front of an agent: the host builds a `TriggerInput`, calls `AgentHost.trigger`, and gets back a `TriggerOutcome` that says whether the agent was skipped, started, decided in time, ran out of time, or failed. This ingredient covers the contract in `AgentTriggers.swift` (`TriggerInput`, `TriggerDecision`, `TriggerOutcome`, `AgentHost.trigger(agentId:input:mode:)` and `nonisolated arrivalAgents()`) and the change to `AgentDefinition.defaultDeadlineSeconds`, which becomes 2. It builds on `ArrivalMode` (`off`, `after`, `before`), `AgentDefinition.arrival` and `AgentDefinition.deadlineSeconds`, which `AgentDefinition.swift` already defines, and on the sessions, turns and `interrupt` of `AgentHost` (described in `ai/agents/agent-host`).

The SDK knows nothing about notices. `TriggerInput.kind` names what arrived and `payloadJSON` carries it, and nothing in this contract interprets either. A host such as roosterd decides what to hold, builds the input from its own record, and acts on the outcome. This ingredient states what `trigger` does and returns; holding the arrival until the outcome is known, and releasing it afterwards, belongs to the host.

## Behavioral Requirements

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

## Appearance

Not applicable — this is a host-side contract between a host and its agents, not a visual component.

## States

Not applicable — this is a host-side contract between a host and its agents, not a visual component. The runtime outcomes (skipped, started, decided, timed out, failed) are in Behavioral Requirements.

## Accessibility

Not applicable — this is a host-side contract between a host and its agents, not a visual component.

## Conformance Test Vectors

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

## Edge Cases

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

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `agentId` | String | none | The agent to trigger; an unknown id returns `skipped`. |
| `input` | `TriggerInput` | none | The arrival, supplied by the host. |
| `mode` | `ArrivalMode?` | nil | Overrides the agent's `arrival` for one call. |
| `AgentDefinition.arrival` | `ArrivalMode` | `off` | The mode used when `mode` is nil. |
| `AgentDefinition.deadlineSeconds` | Double | `AgentDefinition.defaultDeadlineSeconds` (2) | How long a `before` run waits before it interrupts the turn. |
| `AgentDefinition.enabled` | Bool | true | A disabled agent is skipped and is not listed by `arrivalAgents()`. |

## Deep Linking

Not applicable: `AgentTriggers.swift` defines no URL or route; it is an in-process call.

## Localization

Not applicable: the contract defines no user-facing string. The session title prefix `Arrival: ` and the user message text are written in English for the model, and the `skipped` and `failed` strings are for the caller.

## Accessibility Options

Not applicable: this is not a visual component and responds to no display option.

## Feature Flags

Not applicable: the contract reads no flag; the per-agent `arrival` mode and `enabled` setting are stored definition fields, covered by Configuration.

## Analytics

Not applicable: `trigger` emits no analytics event. A host logs outcomes itself.

## Privacy

- **Data collected**: `TriggerInput.payloadJSON` is the host's arrival data and goes into the user message of the run's session and to the model.
- **Storage**: The session and its messages are stored by the host's agent store, like any session.
- **Transmission**: The message goes to the model the agent uses; the host decides what it puts in `payloadJSON`.
- **Retention**: Not set by this contract; the session lives until the host deletes it.

## Logging

Not applicable: `trigger` and `arrivalAgents()` make no log call; the outcome is returned to the caller.

## Platform Notes

- **SwiftUI**: Not a view. The Swift source uses `Foundation` only: `Codable` for `TriggerInput`, structured concurrency for the awaited turn and the deadline, and `nonisolated` to let a synchronous caller read the stored definitions from an `actor`. A SwiftUI app shows an outcome through its own model.
- **Compose**: Start from a Kotlin data class for `TriggerInput` with `kotlinx.serialization`, a sealed interface for `TriggerOutcome`, and a `suspend fun trigger`. Use `withTimeoutOrNull(deadline)` around the turn and call the host's interrupt in the timeout branch, since a coroutine timeout cancels the waiter but does not itself stop the host's turn. Kotlin has no actor, so `arrivalAgents()` needs a thread-safe read of the stored definitions.
- **React/Web**: Use a TypeScript interface for `TriggerInput` and a discriminated union for `TriggerOutcome`. Race the turn promise against `setTimeout` with `Promise.race`; the timer losing is not an interrupt, so call the host's interrupt explicitly. JavaScript is single-threaded, so `arrivalAgents()` can be a plain synchronous read of an in-memory copy.
- **AppKit / UIKit**: Not UI, so there is nothing to build in AppKit or UIKit. A macOS host that triggers on arrival from a daemon uses Swift concurrency as the source does, with the call made from the code that receives the arrival.
- **WinUI 3**: Define `record TriggerInput(string Kind, string Title, string PayloadJson)` serialised with `System.Text.Json`, and model `TriggerOutcome` as an abstract record with five sealed subrecords (`Skipped`, `Started`, `Decided`, `TimedOut`, `Failed`) matched with a `switch` expression. Write `Task<TriggerOutcome> TriggerAsync(string agentId, TriggerInput input, ArrivalMode? mode = null)`. For `before`, create a `CancellationTokenSource` with `CancelAfter(TimeSpan.FromSeconds(deadline))`, pass its token to the turn and call the host's interrupt when it fires, so the turn is stopped and not only abandoned. Run an `after` turn with `Task.Run` and return `Started` without awaiting. `arrivalAgents()` becomes a synchronous method over an `IReadOnlyList<AgentDefinition>` snapshot guarded by a lock or an `ImmutableList`. In an ASP.NET Core host such as a background service, the hold-then-release step is an `IHostedService` or a task awaited by the request pipeline; that code is the host's, not this ingredient's.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentTriggers.swift` | unverified |

## Design Decisions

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

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

The contract keeps the SDK free of any knowledge of what arrives: the types are data, the host supplies the input and acts on the outcome, so separation of concerns passes. Unit tests for every case of the contract are named in the design's Cases table but are not written yet (the source file holds only `TriggerInput`), so coverage is partial. A `before` run has a bounded wait, an interrupt at the deadline and an expiry of the approvals in the turn, so timeout handling passes. Every failure is a returned case (`skipped`, `failed`, `timedOut`) and none is swallowed, so explicit error handling passes. The one gap, what `TriggerDecision.text` holds, is the open question on `trigger-decision-text`.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
