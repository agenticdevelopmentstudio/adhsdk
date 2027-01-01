---
id: d711486e-1195-417b-9baf-7315354dae8d
title: "Agent Host"
type: ingredient
version: 1.7.1
status: review
language: en
created: 2026-11-25
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Actor that hosts agent definitions and sessions over one tool set, runs model turns with a bounded tool loop, and streams numbered events."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - actor
  - tool-calling
  - streaming
depends-on:
  - 4d7ed9a3-c6d8-491b-911a-cf257fde1c38
  - 5f18890e-5473-4315-9e69-dde7c64778bc
related:
  - 2067e249-4f97-4575-b8ed-8f55f6dc96df
  - 613d7a36-d0cd-4415-97be-d983b3d6c644
references: []
approved-by: ""
approved-date: ""
---

# Agent Host

## Overview

`AgentHost` is the headless engine behind agents. One host owns a set of agent definitions, their conversation sessions and one set of tools. It stores definitions, sessions and messages in a database it is handed (the daemon passes its own SQLite file), runs a turn by looping model round trips through the model registry's plugins until the model answers without asking for a tool, and streams everything that happens as numbered `AgentEnvelope` values. The same host also runs a tool outside any turn for a client of its HTTP handlers or its MCP bridge.

The host is an `actor`. It covers six concerns that this ingredient specifies together because they share one in-memory state: agent and session management, the turn loop, the event streams (a per-turn stream and a per-session live tail), direct tool runs, the permission gate that every tool call passes through, and the approvals that an `ask` permission opens. The approval broker (`ApprovalBroker`, in its own file) is part of this ingredient, not a separate one. The host also owns an activity log and exposes `trigger(agentId:input:mode:)` and `arrivalAgents()`; their details are in the separate [Activity Log](cookbook:32d23acb-d6c7-4fd6-80bd-e826c6c31f19) and [Agent Triggers](cookbook:52eb068b-e4d0-428d-89c9-57bc5bb7f3af) ingredients and are not repeated here. It reads three companion types: `AgentDefinition`, `AgentEvent`/`AgentEnvelope` and the private `AgentStore`. Their contracts are specified in full here, in Data shapes and Persistence, because the host is their only producer and consumer in the SDK; a design decision records why they are not split into their own ingredients. The `AgentTool` protocol and the HTTP handlers have their own ingredients, [Agent Tool](cookbook:86788f50-7b85-4659-b7df-8c560e082f76) and [Agent Handlers](cookbook:f9f7ae23-0da9-41fb-a065-968a028d059e), and are referenced, not specified, here.

Phase 4 adds an optional second model for arrival turns (`arrivalModel`), an inheritance rule for the thinking budget (a missing value follows the model entry, 0 turns thinking off), a lookup of an agent's shipped default (`defaultAgent(_:)`) so a settings window can reset to it, and `activityFeed()`, the host's window onto the activity log's live feed. Their consumers are [Agent Client](cookbook:2d091eee-b20e-458f-b889-ed958406a9cc) and [Agent Chat Session](cookbook:ae9812d2-a470-4d68-ae54-752277dbc05f).
## Behavioral Requirements

### Identity and isolation

- **host-is-actor**: `AgentHost` MUST be an actor, so every operation on its agents, sessions, running turns and event streams is serialised on the actor.
- **tools-exposed**: The host MUST expose the tools it was constructed with as the immutable, non-isolated array `tools`, in construction order.
- **agent-caller-constant**: `AgentHost.agentCaller` MUST equal `"agent"`; it is the caller name a tool sees when an agent's turn runs it.

### Errors

- **host-error-cases**: A refused request MUST throw an `AgentHostError` with one of the cases `agentNotFound(String)`, `agentDisabled(String)`, `sessionNotFound(UUID)`, `turnInProgress(UUID)`, `invalidAgent(String)` or `emptyMessage`; the type MUST be `Equatable`.
- **tool-error-cases**: `AgentToolError` MUST also have the cases `refused(tool:)`, `denied(tool:)` and `approvalTimedOut(tool:)`, each carrying the tool name.
- **refused-error-description**: `AgentToolError.refused(tool:)` MUST have `errorDescription` `refused: <tool> is set to never`.
- **host-error-descriptions**: `AgentHostError.errorDescription` MUST be `No agent with id '<id>'` for `agentNotFound`, `The agent '<id>' is disabled` for `agentDisabled`, `No session with id <UUID string>` for `sessionNotFound`, `Session <UUID string> already has a turn running` for `turnInProgress`, the carried reason itself for `invalidAgent`, and `The message text is empty` for `emptyMessage`.

### Construction

- **init-migrates-store**: The initializer MUST create the host's three original tables (`agent_definitions`, `agent_sessions`, `agent_messages`) on the given database by running a migrator whose identifiers all start `agents-` (`agents-v1`), so it can sit beside the owner's own migrator. The migrator MUST also hold `agents-v2`, which creates `agent_permission_sets` (`id` text primary key, `permissions` JSON text) and `agent_activity` (the activity log's table, specified in the activity-log ingredient), so a store created by `agents-v1` alone gains both on the next start and keeps its existing rows.
- **init-inserts-defaults**: The initializer MUST insert each `defaults` definition whose `id` is absent and MUST NOT overwrite a stored definition with the same `id`, so a user's edit to a default survives the next launch.
- **init-throws**: The initializer MUST throw when migration or the default insert fails, and the host is then not created.
- **max-tool-rounds-default**: `maxToolRounds` MUST default to 16 and `runtime` MUST default to `DaemonAIChat.PluginRuntime.live`.
- **approval-timeout-option**: The initializer MUST take `approvalTimeout` and use it as the deadline of every approval the host opens; it MUST default to `AgentHost.defaultApprovalTimeout`, which MUST be 120 seconds.
- **undo-tools-option**: The initializer MUST take `undoTools`, an array of `AgentTool` that defaults to empty.
- **host-owns-broker**: The host MUST own one `ApprovalBroker` and one `ActivityLog` for its lifetime, and MUST expose the broker so a presenter can be attached and an approval resolved.

### Agents

- **agents-listing**: `agents()` MUST return every stored definition ordered by `id`.
- **agent-lookup**: `agent(_:)` MUST return the stored definition for an id, or nil when none is stored.
- **save-requires-id**: `save(_:)` MUST throw `invalidAgent("An agent needs an id")` when the agent's `id` is empty after trimming `.whitespacesAndNewlines` characters.
- **save-requires-name**: `save(_:)` MUST throw `invalidAgent("An agent needs a name")` when the agent's `name` is empty after trimming `.whitespacesAndNewlines` characters.
- **save-upserts**: `save(_:)` MUST insert the definition, or replace the stored one with the same `id`, and record its update time.
- **save-validates-nothing-else**: `save(_:)` MUST NOT validate any field other than `id` and `name`; `prompt`, `model`, `deadlineSeconds` and the rest are stored as given.

### Sessions

- **create-session-requires-agent**: `createSession(agentId:title:)` MUST throw `agentNotFound(agentId)` when no definition has that id.
- **create-session-fields**: `createSession` MUST return an `AgentSessionInfo` with a new random UUID, the given `agentId`, the given `title` (nil allowed) and equal `createdAt` and `updatedAt`.
- **create-session-ignores-enabled**: `createSession` MUST NOT check `enabled`; a disabled agent can have a session, and `send` is where a disabled agent is refused.
- **sessions-listing**: `sessions(agentId:)` MUST return the sessions most recently updated first, only those of `agentId` when it is non-nil and every agent's when it is nil.
- **session-detail**: `session(_:)` MUST return nil when the session does not exist, otherwise an `AgentSessionDetail` of its `AgentSessionInfo` and every stored `AgentMessage`, oldest first.
- **delete-session-effects**: `deleteSession(_:)` MUST cancel the session's running turn and finish its `send` stream, delete the session's messages and then the session row, finish every live tail on the session, and discard the session's event counter. Deleting a session that does not exist is not an error.
- **delete-session-running-turn**: A turn running when its session is deleted MUST be cancelled, its `send` stream MUST be finished at once with no final event, and the cancelled turn MUST emit no further event and store no further message (a tool mid-run when the session is deleted has its result dropped), so the session's event counter is not recreated.

### Turns: starting

- **send-refusal-order**: `send(_:to:)` MUST check, in this order, that the session exists (`sessionNotFound`), that its agent exists (`agentNotFound` with the session's `agentId`), that the agent is `enabled` (`agentDisabled`) and that the session has no running turn (`turnInProgress`), throwing the first failure.
- **send-refusal-stores-nothing**: A refused `send` MUST NOT store a message or start a turn.
- **send-stores-user-message**: `send` MUST append `text` verbatim as a `user` message before the turn starts.
- **send-rejects-empty**: `send` MUST throw `emptyMessage`, storing nothing and starting no turn, when `text` is empty or only whitespace and newlines, because providers refuse an empty text block and a stored one would fail every later turn of the session.
- **send-turn-stream**: `send` MUST return an `AsyncStream<AgentEnvelope>` carrying this turn's events, and the stream MUST end after the turn's `turn_finished` or `turn_failed`.
- **send-stream-detach**: Ending the returned stream early (the consumer stops iterating) MUST NOT stop the turn; only `interrupt` stops it.
- **one-turn-per-session**: A session MUST run at most one turn at a time; turns of different sessions MAY run concurrently, interleaving at their suspension points on the actor.
- **turn-agent-snapshot**: A turn MUST run with the agent definition read when `send` was called; a `save` during the turn does not change the running turn.

### Turns: events and streams

- **events-tail**: `events(_:)` MUST return a stream of every event on the session from the moment of the call, across turns, including the activity events of direct tool runs, until the session is deleted or the consumer stops listening.
- **events-tail-no-replay**: `events(_:)` MUST NOT replay events emitted before the call.
- **events-tail-unchecked-session**: `events(_:)` MUST accept a session id it has no record of and MUST NOT throw; it simply never receives events until something emits on that id.
- **events-tail-removal**: When a tail's consumer stops listening, the host MUST remove that tail, and MUST drop the session's tail table when no tail remains.
- **envelope-numbering**: Every emitted event MUST be wrapped in an `AgentEnvelope` carrying the session id and a `seq` that starts at 0 and increases by one per event across the session's turns, and the per-turn stream and every tail MUST receive the same envelope for an event.
- **envelope-seq-memory-only**: The `seq` counter MUST be held in memory only; it starts again at 0 for a session after the host is recreated, and it is distinct from the stored `AgentMessage.seq`. The envelope carries no host-instance epoch, so a client MUST treat a `seq` that goes back to 0 after its connection to the host drops or the host restarts as a new numbering and MUST reset its gap and repeat tracking on every reconnect.

### Turns: interrupting

- **interrupt-cancels-turn**: `interrupt(_:)` MUST cancel the session's running turn.
- **interrupt-idle-noop**: `interrupt(_:)` on a session with no running turn MUST do nothing and MUST NOT throw; it is synchronous and does not wait for the turn to end.
- **interrupt-stop-reason**: A turn ended by `interrupt` MUST end with `turn_finished` whose stop reason is `"interrupted"`, not with `turn_failed`.
- **interrupt-drops-round-text**: A round cancelled before its stream ends MUST NOT store the assistant text it had accumulated; the `text_delta` events already emitted are not retracted.
- **interrupt-then-send**: A new `send` MUST succeed once the interrupted turn has ended, and MUST throw `turnInProgress` while it has not.

### Turns: the model loop

- **model-resolution**: A turn MUST resolve the agent's `ModelSelector` through the model registry; a selector that resolves to an enabled entry runs that entry's plugin and model.
- **model-role-fallback**: When the selector is a `role` that no enabled entry holds, the turn MUST fall back to the first enabled entry in the registry's list order, with no model override.
- **model-config-no-fallback**: A `config` selector that does not resolve (absent or disabled entry) MUST NOT fall back to another entry.
- **model-none-available**: When no model resolves, the turn MUST end with `turn_failed("No model is available: add and enable one in the model registry")` without starting a model round.
- **plugin-load-per-turn**: A turn MUST load the entry's plugin once through `runtime.load(pluginIdentifier, searchPaths)`, and MUST end with `turn_failed` carrying the error's description when loading throws.
- **context-contents**: Each round MUST build an `AIChatContext` from the session's stored messages (those whose role this build knows, oldest first), the resolved model name, the system prompt, the max tokens, the tool specs, the thinking budget resolved by `thinking-inheritance` and the resolved plugin config.
- **context-tools**: The tool specs MUST list every host tool in order as its `name`, `description` and `inputSchemaJSON` encoded as UTF-8 data.
- **system-prompt-omitted-when-empty**: The context's system prompt MUST be nil when the agent's `prompt` is empty, otherwise the prompt itself.
- **max-tokens-formula**: `AgentHost.maxTokens(thinking:)` MUST return 4096 plus the thinking budget, with a nil budget counting as 0, and the context's `maxTokens` MUST be that value for the thinking budget resolved by `thinking-inheritance` (so a budget of 0 or nil adds nothing).
- **plugin-choice**: With no tools the loaded plugin MUST be used as is. With tools, the loaded plugin MUST be used as is only when its descriptor declares native tool support for the model and template and its built request is HTTP; otherwise it MUST be wrapped in `PromptedToolCallingPlugin`, so a subprocess provider never receives native tool definitions.
- **plugin-choice-once**: A turn MUST choose its plugin on the first round and reuse that choice for every later round.
- **round-stream-handling**: For each event of the round's stream the turn MUST emit `text_delta` and `thinking_delta` as they arrive, collect `toolUse` events in order, keep only the latest `usage`, and keep the `end` stop reason.
- **assistant-text-stored**: When a round completes, the turn MUST append the concatenated text as one `assistant` message if it is non-empty, and MUST NOT append one when it is empty; thinking text is never stored.
- **usage-emitted**: When a round completes and reported usage, the turn MUST emit one `usage` event (the latest reported) before running any of the round's tools.
- **turn-completes-without-tools**: A round that asks for no tool MUST end the turn with `turn_finished` carrying that round's stop reason, which can be nil.
- **round-limit**: When `maxToolRounds` rounds have all asked for tools, the turn MUST end with `turn_failed("The agent used tools for <maxToolRounds> rounds without answering")`; the tools of the last round have by then run.
- **max-tool-rounds-bounds**: A `maxToolRounds` below 1 MUST be taken as 1, so every turn makes at least one model round trip.

### Turns: tool calls

- **tool-calls-sequential**: A round's tool uses MUST run one at a time, in the order the model produced them, each finishing before the next starts.
- **tool-call-recorded**: Before running a tool use the turn MUST append a `tool_use` message holding the call id, tool name and arguments, and emit `tool_started` with the call id, tool name and arguments as a JSON string; arguments that are not valid UTF-8 MUST be given as the empty string in the event.
- **tool-gated**: Before a turn runs a tool the call MUST pass the permission gate (see Permissions and the gate); no tool the model names runs without passing it, reads included.
- **tool-gate-after-lookup**: The turn MUST look the tool up first, so an unknown tool fails with `unknownTool` without opening an approval, and the gate runs after the `tool_use` message is stored and `tool_started` is emitted and before the tool starts.
- **tool-context**: A tool run by a turn MUST receive a `ToolCallContext` with caller `"agent"`, the agent's id and the session id.
- **tool-success**: When a tool returns an outcome, the turn MUST emit `tool_finished` with the outcome's summary and no error, and append a `tool_result` message with the outcome's `resultJSON` and `toolIsError` false.
- **tool-activity**: After a successful run of a tool whose `isMutating` is true and whose outcome reports `changed`, the turn MUST emit an `activity` event after its `tool_finished`; a non-mutating tool, and a run that changed nothing, MUST NOT produce one.
- **turn-records-activity**: After such a run the turn MUST also record the entry in the host's activity log with actor `agent`; a read tool, a call refused by `never`, a failed call, and a run that changed nothing MUST NOT be recorded, while a call that was asked about and then denied or timed out MUST be recorded with no inverse (the log's own rules are in the activity-log ingredient).
- **tool-failure-to-model**: When the gate refuses the call (`refused`, `denied` or `approvalTimedOut`), or a tool throws any error other than cancellation while its task is not cancelled (an error a tool throws because it was cancelled, such as `URLError.cancelled`, MUST be treated as cancellation and store and emit nothing), or the named tool does not exist (`AgentToolError.unknownTool`), the turn MUST emit `tool_finished` with summary `<name> failed` and the error's localized description, append a `tool_result` with `{"error":"<description>"}` (sorted keys) and `toolIsError` true, and continue the turn.
- **tool-cancel-ends-turn**: When cancellation reaches a tool call, the turn MUST rethrow it so the turn ends as interrupted; the stored `tool_use` is then left with no matching `tool_result`.
- **context-answers-unanswered-calls**: When building a round's context, every `tool_use` message with no `tool_result` of the same call id anywhere in the history MUST be followed, in the context only, by a `tool_result` for that id with content `{"error":"The tool call was interrupted before it finished."}` and `toolIsError` true, because providers reject a tool call left unanswered; the stored history MUST NOT be changed.

### Turns: ending

- **turn-failure-mapping**: An error thrown anywhere in a turn other than cancellation MUST end it with `turn_failed` carrying the error's localized description, unless the task has been cancelled, in which case it ends as `turn_finished("interrupted")`.
- **turn-cancellation-mapping**: A `CancellationError` MUST end the turn with `turn_finished("interrupted")`.
- **turn-completion-order**: When a turn ends the host MUST emit the final event, finish the per-turn stream, and only then mark the session as having no running turn.
- **turn-one-terminal-event**: A turn MUST emit exactly one terminal event (`turn_finished` or `turn_failed`) and it MUST be the last event of the turn.

### Direct tool runs

- **run-tool-lookup**: `runTool(_:argumentsJSON:context:)` MUST run the first host tool with that name and return its `ToolOutcome`, and MUST throw `AgentToolError.unknownTool(name)` when there is none.
- **run-tool-errors**: `runTool` MUST propagate an error the tool throws, and an error the gate throws, unchanged, without emitting a `tool_started` or `tool_finished` event.
- **run-tool-activity**: After a mutating tool returns an outcome that reports `changed`, `runTool` MUST record the entry in the host's activity log with actor `external`, whether or not the context has a session, and MUST emit an `activity` event carrying that entry on `context.sessionId` when the context has one. It MUST emit and record nothing when the outcome does not report `changed` or the tool is not mutating, as a turn does, so every `activity` event names an entry the log holds.
- **run-tool-no-record**: `runTool` MUST NOT store a message, emit `tool_started`/`tool_finished`, check that the session exists, or consult the agent's `enabled` flag or the agent's `toolPermissions`; it is gated by the `external` permission set instead (see `run-tool-gated`).
- **run-tool-gated**: `runTool` MUST pass every call, reads included, through the permission gate against the `external` set, after the tool is found, and MUST run the tool only when the gate lets it through.
- **activity-entry-fields**: An activity entry MUST carry `actor`, `agentId` (the context's `agentId`, else its `caller`), the context's `sessionId`, the tool name, the arguments JSON, the `reason` found in the arguments and the outcome's summary; its `id` is a new UUID and `occurredAt` the time it was made. The remaining fields (`inverse`, `undoneAt`, `undoneBy`, `undoOf`) are specified in the activity-log ingredient.
- **reason-extraction**: `AgentHost.reason(in:)` MUST return the `reason` string of a JSON-object argument string, and nil when the text is not JSON, is not an object, has no `reason`, has a non-string `reason` or has an empty one.

### Permissions and the gate

- **permission-sets**: A permission set MUST be a map from tool name to `ToolPermission` (`auto`, `ask` or `never`) holding overrides only. An agent's set is its `AgentDefinition.toolPermissions`; the only other set is `external` (`AgentHost.externalPermissionSet`, equal to `"external"`), stored as JSON in `agent_permission_sets`.
- **external-not-an-agent**: `external` MUST NOT be listed by `agents()`, MUST NOT be accepted by `createSession`, and so MUST NOT own a session; it exists only as a permission set. `init` MUST throw `invalidAgent` when a default agent has the id `external`. An agent stored with that id before it was reserved MUST be ignored: hidden from `agents()` and `agent(_:)`, never triggered, and `send` on one of its sessions MUST throw `agentNotFound`, so it never runs under permissions `setPermission(in: "external")` cannot reach; the host logs one warning at start when such an agent is stored.
- **effective-permission**: A tool's effective permission in a set MUST be the set's value for it, or the tool's own default permission when the set has none.
- **permissions-listing**: `permissions(in:)` MUST return one `ToolPermissionInfo` per host tool, in tool order, each carrying `tool`, `permission` (effective), `defaultPermission`, `overridden` (true when the set holds a value for it) and `mutating`. It MUST encode `defaultPermission` under the key `default`, the key `GET tools` uses for a tool's default.
- **permission-set-unknown**: `permissions(in:)` and `setPermission(_:tool:in:)` MUST throw `agentNotFound(<set>)` when the set is neither `external` nor a stored agent's id.
- **permission-set-update**: `setPermission(_:tool:in:)` MUST store the given permission as the set's override for the tool and return the tool's updated `ToolPermissionInfo`; it MUST throw `AgentToolError.unknownTool` when no host tool has that name, storing nothing.
- **permission-clear**: `setPermission(nil, tool:, in:)` MUST remove the override, so the effective permission returns to the tool's default.
- **permission-values-decoded**: A permission value outside `auto`, `ask` and `never` MUST be refused when it is decoded, before any host call.
- **permission-read-per-call**: The host MUST read the effective permission on every call, so a change made with `setPermission` takes effect on the next call, including in a session that is already running, with no restart.
- **gate-single**: One gate MUST decide every tool call a model makes in a turn and every external call through `runTool`, read tools included; no tool call reaches a tool without it.
- **gate-auto**: An effective permission of `auto` MUST let the tool run.
- **gate-never**: An effective permission of `never` MUST NOT run the tool and MUST throw `AgentToolError.refused(tool:)`; in a turn the model MUST receive the error result `{"error":"refused: <tool> is set to never"}` and the turn MUST continue.
- **gate-ask**: An effective permission of `ask` MUST open an approval through the broker and suspend the call until it resolves; `approved` MUST run the tool, `denied` MUST throw `AgentToolError.denied(tool:)` and `expired` MUST throw `AgentToolError.approvalTimedOut(tool:)`.
- **gate-ask-turn-outcomes**: In a turn the model MUST receive a denied or expired approval as an error result and the turn MUST continue; a tool that throws after approval MUST be reported as an error in the same way as any tool failure.
- **gate-approval-draft**: The approval the gate opens MUST carry the call's actor (`agent` for a turn, `external` for `runTool`), `agentId`, `caller`, `sessionId` (nil for an external call), tool name, arguments JSON and `reason` (from `reason(in:)`), and MUST use the host's approval timeout.
- **gate-ask-events**: When the approval comes from a turn the host MUST emit `approval_requested` on the session when it opens and `approval_resolved` when it resolves, between `tool_started` and `tool_finished`; an external call MUST emit neither.
- **gate-wait-cancel**: When the call's task is cancelled while it waits (an interrupt, a trigger deadline or a session delete), the approval MUST expire, the tool MUST NOT run and the cancellation MUST reach the turn as cancellation, not as `approvalTimedOut`. `approval_resolved` MUST still be emitted with the expired request on every path that resolves it (a cancelled wait, a request gone from the broker), unless the session was deleted.

### Approvals

- **approval-request-fields**: An `ApprovalRequest` MUST be `Codable` and carry `id` (UUID), `createdAt`, `expiresAt`, `actor` (`agent` or `external`), `agentId` (optional), `caller`, `sessionId` (optional), `tool`, `argumentsJSON`, `reason` (optional), `status`, `resolvedAt` (optional) and `resolvedBy` (optional).
- **approval-status-values**: `ApprovalStatus` MUST have exactly `pending`, `approved`, `denied` and `expired`; a request is `pending` until it resolves and never leaves a resolved status.
- **approval-presenter**: `ApprovalPresenter` MUST be a `Sendable` protocol with `present(_:)` and `withdraw(_:)`, both async; the broker MUST call `present` when a request opens and `withdraw` when it resolves by any route (the request's status says how).
- **approval-broker-actor**: `ApprovalBroker` MUST be an actor, constructed with a clock, with the presenter attached afterwards by `setPresenter(_:)` because a host's presenter can need objects that are built after the broker. `setPresenter(_:)` MUST present every request already pending to the new presenter, oldest first, so a request opened before a presenter was attached is shown and its later `withdraw` follows a `present`.
- **approval-open**: `open(_:timeout:)` MUST create a `pending` request with a new id, `createdAt` now and `expiresAt` now plus the timeout, present it, and return it.
- **approval-wait**: `wait(_:)` MUST return the request at its resolution, or as `expired` at its deadline.
- **approval-wait-cancel**: When the task waiting in `wait(_:)` is cancelled, the request MUST expire.
- **approval-resolve**: `resolve(_:approve:by:)` MUST move a `pending` request to `approved` or `denied`, set `resolvedAt` and `resolvedBy`, withdraw it from the presenter and return it.
- **approval-resolve-idempotent**: Resolving a request again with the decision it already holds MUST return it unchanged and MUST NOT withdraw or resolve it a second time.
- **approval-resolve-conflict**: Resolving a request that holds the other decision MUST throw `ApprovalError.conflict` carrying the request, leaving it unchanged.
- **approval-resolve-expired**: Resolving an expired request MUST throw `ApprovalError.expired` carrying the request.
- **approval-resolve-not-found**: Resolving an id the broker does not hold MUST throw `ApprovalError.notFound` carrying the id.
- **approval-pending-list**: `pending()` MUST return the requests still `pending`, oldest first.
- **approval-resolved-retention**: The broker MUST keep the last 256 resolved requests so a late or repeated answer gets its precise reply (`approval-resolve-idempotent`, `approval-resolve-conflict`, `approval-resolve-expired`); an older one answers `notFound`.
- **approval-memory-only**: Approvals MUST be held in memory only; a host restart MUST lose every request, ending each suspended call without running its tool.
- **approval-events**: `AgentEvent` MUST have the cases `approvalRequested` and `approvalResolved`, each carrying an `ApprovalRequest`.

### Activity log and undo (host hooks)

- **host-activity-log**: The host MUST own an `ActivityLog` over its database and record into it each successful mutating tool run that reports `changed`, from a turn with actor `agent` (`turn-records-activity`) and from `runTool` with actor `external` (`run-tool-activity`). The log's fields, queries, pruning and rules are in the activity-log ingredient.
- **host-undo**: `undo(_:by:)` MUST exist on the host and take an activity entry id and a `ToolCallContext`; its behavior, results and errors are in the activity-log ingredient.
- **undo-tools-hidden**: Tools passed as `undoTools` MUST NOT be offered to a model (not in `tools`, nor in any context's tool specs), MUST NOT be reachable by `runTool`, and MUST NOT appear in the host's tool list or over MCP; only `undo` runs them.

### Triggers (host hooks)

- **host-trigger**: The host MUST expose `trigger(agentId:input:mode:)` and `arrivalAgents()`; their behavior is in the agent-triggers ingredient.

### Policy fields (arrival and deadline)

- **tool-permissions-enforced**: The host MUST enforce `AgentDefinition.toolPermissions` through the gate on every tool call a turn makes, so a tool the model asks for runs only when its effective permission lets it.
- **arrival-deadline-not-in-turns**: A turn MUST NOT consult `arrival` or `deadlineSeconds`; they are read only by `trigger` and `arrivalAgents` (see the agent-triggers ingredient).

### Data shapes

- **definition-decoding**: `AgentDefinition` MUST decode from `id`, `name`, `prompt` and `model` alone, defaulting `toolPermissions` to empty, `arrival` to `off`, `deadlineSeconds` to 2, `thinkingBudgetTokens` to nil, `arrivalModel` to nil and `enabled` to true, and MUST fail to decode when one of the four required fields is missing.
- **event-cases**: `AgentEvent` MUST have the cases `textDelta`, `thinkingDelta`, `toolStarted`, `toolFinished`, `activity`, `usage`, `approvalRequested`, `approvalResolved`, `turnFinished` and `turnFailed`; `isTerminal` MUST be true only for `turnFinished` and `turnFailed`.
- **event-wire-format**: An event MUST encode as flat JSON with snake_case keys and its case in `type` (`text_delta`, `thinking_delta`, `tool_started`, `tool_finished`, `activity`, `usage`, `approval_requested`, `approval_resolved`, `turn_finished`, `turn_failed`): `text` for both delta cases, `call_id`/`tool`/`arguments` for `tool_started`, `call_id`/`tool`/`summary`/`error` for `tool_finished`, `id`/`at`/`agent_id`/`session_id`/`tool`/`arguments`/`reason`/`summary` plus `call_id`, `actor` and `undoable` for `activity`, the four `*_tokens` counts for `usage`, the request's fields in snake_case for both approval types, `stop_reason` for `turn_finished` and `message` for `turn_failed`; nil optional values MUST be omitted.
- **event-unknown-type**: Decoding an event whose `type` is not one of the ten MUST throw a `DecodingError`; a missing `usage` count decodes as 0.
- **envelope-wire-format**: An `AgentEnvelope` MUST encode as `session_id`, `seq` and `event`, plus `first_seq` only when it is set (a merged envelope); an envelope without it MUST NOT carry the key.
- **message-storage**: A stored `AgentMessage` MUST carry its position `seq` from 0, the role's raw value, content, optional tool id, name, arguments (as a UTF-8 string, empty when not UTF-8) and error flag, and creation time; `chatMessage` MUST be nil for a role this build does not know, so history building skips it.

### Persistence

- **message-sequence**: `AgentStore.append` MUST give a message the next consecutive `seq` for its session (0 for the first) and update the session's `updatedAt` in the same database write.
- **store-json-form**: Definitions and messages MUST be stored as JSON text encoded with ISO 8601 dates and sorted keys; sessions MUST be stored in columns with times as seconds since 1970.
- **store-session-skip**: A stored session row whose id is not a UUID MUST be skipped by session reads.
- **store-delete-order**: `AgentStore.deleteSession` MUST delete the session's messages and then the session row; the tables declare no foreign key.
- **store-append-needs-session**: `AgentStore.append` MUST throw `sessionNotFound` and store nothing when the session row does not exist, checked in the same write transaction, so no message outlives its session.
- **persistence-durability**: Definitions, sessions and messages MUST survive a host restart because they live in the handed database; permission sets and activity entries MUST survive it too; the running-turn map, the per-turn streams, the tails, the `seq` counters and the approvals MUST NOT survive it.
- **envelope-merge**: `AgentEnvelope.merging(_:_:)` MUST return one envelope when both are `text_delta`, or both `thinking_delta`, of the same session: the texts joined in order, with the later envelope's `seq` and, as `firstSeq`, the earlier envelope's `firstSeq` or else its `seq`, so a merged envelope stands for the range `firstSeq...seq` and a client that checks `firstSeq ?? seq` against its last `seq` sees no false gap. It MUST return nil for any other pair, including a text and a thinking delta, a delta and any other event, and two envelopes of different sessions.

### Phase 4: arrival model, thinking, default agent, activity feed

- **arrival-model-field**: `AgentDefinition` MUST carry `arrivalModel: ModelSelector?`, encoded as `arrival_model` when set and omitted when nil, with the same selector encoding as `model`.
- **arrival-model-decode**: A definition stored without `arrivalModel` MUST decode with it nil, so every stored definition from before phase 4 keeps working.
- **arrival-model-use**: A turn started by `trigger` MUST resolve `arrivalModel` when it is set and `model` otherwise; every other turn (a chat, an external send) MUST resolve `model`.
- **arrival-model-resolved-per-turn**: The selector MUST be resolved when the turn starts, so an edit to the model registry or to the definition applies to the next arrival.
- **arrival-model-unresolvable**: When the arrival selector cannot be resolved, the turn MUST fail with `turn_failed` and the notice MUST fan out unchanged, as for any failed arrival turn; the host MUST NOT fall back to `model`, because the user chose a different model on purpose.
- **thinking-inheritance**: A turn MUST resolve its thinking budget as follows: when the definition's `thinkingBudgetTokens` is nil, the budget is the resolved model entry's `thinkingBudgetTokens` (nil when the entry has none); when it is 0, thinking is off and the context's budget is nil; when it is N above 0, the budget is N.
- **thinking-inheritance-negative**: A negative `thinkingBudgetTokens` MUST be treated as 0.
- **thinking-inheritance-arrival**: The rule MUST apply to the entry the turn resolved, so an arrival turn on `arrivalModel` inherits from that entry.
- **default-agent-lookup**: `defaultAgent(_ id: String) -> AgentDefinition?` MUST return the definition among the `defaults` the host was built with that has that id, exactly as given, and nil when there is none, whether or not the user has edited the stored one.
- **default-agent-no-side-effect**: `defaultAgent(_:)` MUST NOT read or write the database.
- **default-agent-arrival-model**: The default `notifications` agent MUST carry `arrivalModel` `.role("fast")`.
- **default-insert-only-absent**: A default MUST be inserted only when its id is absent, so an installation that already has `notifications` keeps its definition without `arrivalModel` until the user sets one, and a default added by a later version arrives with its own `arrivalModel`.
- **activity-feed**: `activityFeed() -> AsyncStream<ActivityFeedItem>` MUST return the activity log's `feed()`; it is `nonisolated` so a consumer subscribes without waiting for the actor.
- **activity-event-call-id**: The `activity` event a turn emits MUST carry the `call_id` of the tool call that made the change, `actor` and `undoable` as the activity-log ingredient specifies.
- **refused-ask-recorded**: A turn's call that was asked about and then denied or timed out MUST be recorded in the activity log before the turn emits its `tool_finished` for that call.
## Appearance

Not applicable — this is a headless agent host, not a visual component.

## States

Not applicable — this is a headless agent host, not a visual component.

## Accessibility

Not applicable — this is a headless agent host, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-host-001 | send-turn-stream, round-stream-handling, usage-emitted, envelope-numbering, assistant-text-stored, turn-completion-order (`AgentHostTests.plainTurn`) | A scripted round of `thinkingDelta("hmm")`, `textDelta("Hel")`, `textDelta("lo")`, `usage(inputTokens 10)`, `usage(inputTokens 10, outputTokens 2)`, `end("end_turn")`; `send("Hi")` | The stream's events are `thinking_delta("hmm")`, `text_delta("Hel")`, `text_delta("lo")`, `usage(10, 2)`, `turn_finished("end_turn")` with `seq` 0 through 4 and the session id on each; the session holds messages `user`, `assistant` with the assistant content `"Hello"` |
| agent-host-002 | context-contents, context-tools, system-prompt-omitted-when-empty, max-tokens-formula, plugin-load-per-turn (`AgentHostTests.buildsContext`) | An agent with prompt `"You help."` and thinking budget 1024, tools `echo`, `bump`, `broken`; `send("Hi")` | The built context has system prompt `"You help."`, messages `["Hi"]`, tools `["echo","bump","broken"]`, thinking budget 1024, `maxTokens == 5120`, model `fake-native` and `config.apiKey == "test-key"` |
| agent-host-003 | tool-calls-sequential, tool-call-recorded, tool-context, tool-success (`AgentHostTests.toolRound`) | Round 1 `toolUse("c1","echo",{"text":"x"})` then `end("tool_use")`; round 2 `textDelta("Done.")`, `end("end_turn")`; `send("Echo x")` | Events `tool_started(c1, echo, {"text":"x"})`, `tool_finished(c1, echo, "Echoed", nil)`, `text_delta("Done.")`, `turn_finished("end_turn")`; two rounds started; messages `user`, `tool_use`, `tool_result`, `assistant`; the result's content contains `"caller":"agent"` and `toolIsError == false` |
| agent-host-004 | tool-activity, activity-entry-fields, reason-extraction (`AgentHostTests.mutatingToolActivity`) | The mutating tool `bump` called with `{"reason":"testing"}` | An `activity` event with tool `bump`, agent id `helper`, the session id, reason `"testing"` and summary `"Bumped the counter"` |
| agent-host-005 | tool-failure-to-model, turn-completes-without-tools (`AgentHostTests.toolErrors`) | One round calling `broken` (throws "The tool broke") and `missing` (no such tool) | `tool_finished(c1, broken, "broken failed", "The tool broke")` and `tool_finished(c2, missing, "missing failed", "Unknown tool 'missing'")`; the last event is `turn_finished("end_turn")`; both `tool_result` messages have `toolIsError == true` and the first contains `"The tool broke"` |
| agent-host-006 | round-limit (`AgentHostTests.roundLimit`) | `maxToolRounds` 2 and three scripted rounds that each call `echo` | The last event is `turn_failed`; exactly 2 rounds started |
| agent-host-007 | model-role-fallback (`AgentHostTests.roleFallback`) | The agent's selector is `role("nobody-has-this")`; one enabled entry holds `smart` | The turn runs and ends `turn_finished("end_turn")` |
| agent-host-008 | model-none-available, model-config-no-fallback (`AgentHostTests.noModel`) | The agent's selector is `config(id: <random UUID>)` | The last event is `turn_failed`, and 0 model rounds started |
| agent-host-009 | send-refusal-order, host-error-cases, one-turn-per-session, interrupt-stop-reason (`AgentHostTests.sendRefusals`) | `send` to an unknown session, to a session of a disabled agent, and a second `send` to a session whose first turn hangs | `sessionNotFound(<id>)`, `agentDisabled("off")` and `turnInProgress(<id>)`; after `interrupt` the first stream ends with `turn_finished("interrupted")` |
| agent-host-010 | interrupt-cancels-turn, interrupt-stop-reason, interrupt-then-send, turn-one-terminal-event (`AgentHostTests.interrupts`) | A hanging turn, then `interrupt`, collect, then `send` and `interrupt` again | The first stream's events are exactly `[turn_finished("interrupted")]`; the second turn also ends `turn_finished("interrupted")` |
| agent-host-011 | events-tail, envelope-numbering, delete-session-effects (`AgentHostTests.liveTail`) | A tail opened before two turns of `"one"` and `"two"`; then `deleteSession` | The second turn's envelopes have `seq` `[2, 3]`; the tail, which ends at the delete, saw `text_delta("one")`, `turn_finished`, `text_delta("two")`, `turn_finished` |
| agent-host-012 | run-tool-lookup, run-tool-errors, run-tool-activity, run-tool-no-record (`AgentHostTests.runToolDirectly`) | `runTool("echo")` with caller `external` and no session; `runTool("nope")`; `runTool("bump")` with a session id, a tail open | The echo result contains `"caller":"external"`; the second throws `unknownTool("nope")`; the tail receives exactly one `activity` with reason `"cli"` |
| agent-host-013 | save-requires-id, save-requires-name, create-session-requires-agent, save-upserts, agents-listing (`AgentHostTests.agentManagement`) | `save` with id `""`, `save` with name `" "`, `createSession("ghost")`, `save(id: "new")` | `invalidAgent` twice; `agentNotFound("ghost")`; `agents()` ids sorted are `["helper","new"]` |
| agent-host-014 | plugin-choice (`AgentHostTests.choosesPlugin`) | The native model with tools and an HTTP plugin; the prompted model with tools; no tools; a command-transport plugin with the native model | The plugin itself; a `PromptedToolCallingPlugin`; the plugin itself; a `PromptedToolCallingPlugin` |
| agent-host-015 | max-tokens-formula (`AgentHostTests.maxTokens`) | `maxTokens(thinking: nil)` and `maxTokens(thinking: 2048)` | 4096 and 6144 |
| agent-host-016 | init-inserts-defaults, agent-lookup, agents-listing (`AgentStoreTests.defaultsKeepEdits`) | Defaults `a`, `b`; `save` an edited `a`; insert defaults `a`, `c` again | Ids `["a","b","c"]`; `a`'s prompt is still `"Edited."` |
| agent-host-017 | save-upserts, definition-decoding, agent-lookup (`AgentStoreTests.saveRoundTrips`) | Save a definition with every field set, including `.ask` permission and `enabled: false`; read it back; read `"absent"` | The read equals the saved value; `"absent"` is nil |
| agent-host-018 | sessions-listing, create-session-fields (`AgentStoreTests.sessionsOrder`) | Sessions `first` (title `"one"`) and `second` for agent `a`, one for `b`; a message appended to `first` | `sessions("a")` is `[first, second]`; `sessions(nil)` has 3; `b`'s session reports agent `b` |
| agent-host-019 | message-sequence, message-storage (`AgentStoreTests.appendSequences`) | Append a user, a tool-use (arguments `{"text":"x"}`) and a tool-result (error) message | `seq` 0, 1, 2; roles `["user","tool_use","tool_result"]`; the stored arguments string is `{"text":"x"}`; `chatMessage.toolName == "echo"`; `toolIsError == true` |
| agent-host-020 | store-delete-order, session-detail (`AgentStoreTests.deleteSession`) | Delete a session that has a message | `session(id)` is nil and `messages(id)` is empty |
| agent-host-021 | definition-decoding (`AgentStoreTests.minimalAgentDecodes`) | JSON with only `id`, `name`, `prompt` and `model` as role `fast` | `enabled` true, `arrival == off`, `deadlineSeconds == 2`, empty `toolPermissions` |
| agent-host-022 | event-wire-format, event-cases (`AgentEventTests.roundTrips`, `AgentEventTests.wireKeys`) | Each of ten sample events, including `turn_finished` with a nil stop reason | Each decodes equal to itself and its `type` equals `event.type`; `tool_started` has exactly the keys `type`, `call_id`, `tool`, `arguments`; usage has `input_tokens` 5 and `cache_write_tokens` 0 |
| agent-host-023 | event-cases (`AgentEventTests.terminal`) | `turn_finished`, `turn_failed`, `text_delta` | `isTerminal` is true, true, false |
| agent-host-024 | event-unknown-type (`AgentEventTests.unknownType`) | JSON `{"type":"mystery"}` | Decoding throws a `DecodingError` |
| agent-host-025 | envelope-wire-format (`AgentEventTests.envelope`) | An envelope with `seq` 7 | Its keys are `session_id`, `seq`, `event`, and it decodes equal |
| agent-host-026 | host-error-descriptions (derived from `errorDescription`; `AgentHostTests.sendRefusals` compares only the error cases) | `AgentHostError.turnInProgress(<id>)` | `errorDescription` is `Session <id> already has a turn running` |
| agent-host-027 | tool-cancel-ends-turn, turn-cancellation-mapping, interrupt-drops-round-text (`AgentHostTests.interrupts` asserts only the stop reason; the rest is derived from `loop`) | A round that has emitted `text_delta` events, then `interrupt` | The turn ends `turn_finished("interrupted")`; no `assistant` message is stored |
| agent-host-028 | send-stores-user-message, send-refusal-stores-nothing (derived from `send`; no test asserts it) | `send("")` to a valid session; `send` to a disabled agent's session | The empty text is stored as a `user` message; the refused send stores nothing |
| agent-host-029 | tool-activity (`AgentHostTests.toolRound`) | A non-mutating tool (`echo`) run in a turn | No `activity` event follows its `tool_finished` |
| agent-host-030 | reason-extraction (`AgentHostTests.mutatingToolActivity` asserts only `"testing"`; the other rows are derived from `reason(in:)`) | Arguments `not json`, `[]`, `{}`, `{"reason":3}`, `{"reason":""}`, `{"reason":"why"}` | nil, nil, nil, nil, nil, `"why"` |
| agent-host-031 | init-throws, init-migrates-store (derived from the initializer; no test asserts it) | A database whose migration throws | The initializer throws and no host exists |

| agent-host-032 | delete-session-running-turn, delete-session-effects (`AgentHostTests.deleteRunningSession`) | A turn hanging in a model round; `deleteSession` on its session | The `send` stream finishes with no final event; the cancelled turn emits no further event and stores no further message; the session's event counter is not recreated |
| agent-host-033 | max-tool-rounds-bounds (`AgentHostTests.roundLimitFloor`) | `maxToolRounds` 0, then -1, with a scripted round that calls `echo` | Each turn starts exactly 1 round and ends `turn_failed("The agent used tools for 1 rounds without answering")` |
| agent-host-034 | events-tail-no-replay (derived from `events(_:)`; no test asserts it) | A turn completes; then `events(session)` opens | The tail receives none of the finished turn's events; a later turn's events arrive |
| agent-host-035 | events-tail-unchecked-session (derived from `events(_:)`; no test asserts it) | `events(<random UUID>)` for a session that does not exist | It does not throw and yields nothing |
| agent-host-036 | events-tail-removal (derived from the tail's termination handler; no test asserts it) | Two tails on a session; stop the first, then the second | An event emitted after the first stops reaches only the second; after both stop the session's tail table is gone and a later event is dropped without error |
| agent-host-037 | send-stream-detach (derived from `send`; no test asserts it) | `send`, then stop iterating the returned stream before the turn ends | The turn keeps running, finishes, and stores its assistant message; a tail on the session sees its `turn_finished` |
| agent-host-038 | turn-agent-snapshot (derived from `send`; no test asserts it) | `send`, then `save` the agent with a different prompt while the turn is hanging | The running turn's context keeps the prompt read when `send` was called |
| agent-host-039 | plugin-choice-once (derived from the loop; no test asserts it) | A two-round tool turn with a native-tool HTTP plugin | The plugin is chosen on round 1 and the same choice is used for round 2 |
| agent-host-040 | turn-failure-mapping, plugin-load-per-turn (derived from the loop; no test asserts it) | A `runtime` whose `load` throws "no plugin" | The last event is `turn_failed("no plugin")` and no model round starts |
| agent-host-041 | store-session-skip (derived from `AgentStore`; no test asserts it) | A row in `agent_sessions` whose id is `"not-a-uuid"` | `sessions(nil)` omits it and does not throw |
| agent-host-042 | persistence-durability (derived from the initializer; no test asserts it) | Save an agent, create a session and send a turn; recreate the host on the same database | `agents()`, `sessions(nil)` and `session(_:)` return the stored rows; the new host has no running turn and `seq` starts at 0 |
| agent-host-043 | create-session-ignores-enabled (derived from `createSession`; no test asserts it) | `createSession` for an agent saved with `enabled` false; then `send` to it | The session is created; `send` throws `agentDisabled` |
| agent-host-044 | save-requires-id, save-requires-name (`AgentHostTests.agentManagement`) | `save` with id `"\n\t"`; `save` with name `"\n"` | `invalidAgent("An agent needs an id")`; `invalidAgent("An agent needs a name")` |
| agent-host-045 | envelope-merge (`AgentEventTests.mergesDeltas`) | Merge `text_delta("Hel")` seq 1 with `text_delta("lo")` seq 2 of one session; merge `thinking_delta("a")` with `thinking_delta("b")` | `text_delta("Hello")` with seq 2 and `firstSeq` 1; merging that with `text_delta("!")` seq 3 gives `text_delta("Hello!")` with seq 3 and `firstSeq` 1; `thinking_delta("ab")` |
| agent-host-046 | envelope-merge (`AgentEventTests.refusesOtherMerges`) | Merge a text delta with a thinking delta; with `turn_finished`; with a text delta of another session | nil each time |
| agent-host-047 | context-answers-unanswered-calls (derived from `AgentHost.answeringUnansweredCalls`; no test asserts it) | Stored history: user `go`, `tool_use` c1 `echo` with no result (the turn was interrupted mid-tool), user `again`; `send` runs the next round | The round's context is user, `tool_use` c1, `tool_result` c1 with `{"error":"The tool call was interrupted before it finished."}` and `toolIsError` true, user; the store still holds no `tool_result` for c1 |
| agent-host-048 | store-append-needs-session (`AgentStoreTests.appendToDeletedSession`) | Create a session, delete it, append a `tool_result` to it | Throws `sessionNotFound`; the session has no messages |
| agent-host-049 | tool-failure-to-model, delete-session-running-turn (derived from `AgentHost.call`; no test asserts it) | A tool that, once cancelled, throws `URLError(.cancelled)`; delete the session while it runs | No `tool_finished`, no `tool_result` stored, no further event |
| agent-host-050 | send-rejects-empty (derived from `AgentHost.send`; no test asserts it) | `send("  \n", to: s)` on an existing session of an enabled agent | Throws `emptyMessage`; the session has no new message and no turn runs |
| agent-host-051 | gate-never, refused-error-description, tool-failure-to-model, gate-single | A turn whose agent has `echo` set to `never`; the model calls `echo` | `tool_finished(c1, echo, "echo failed", "refused: echo is set to never")`; the `tool_result` is `{"error":"refused: echo is set to never"}` with `toolIsError` true; the tool never ran and the turn continues to `turn_finished` |
| agent-host-052 | gate-ask, gate-ask-events, approval-resolve (derived from the gate; no test asserts it) | `echo` set to `ask`; the model calls it; a client resolves the pending approval with approve | `approval_requested`, then `approval_resolved` (status `approved`), appear between `tool_started` and `tool_finished`; `echo` runs and `tool_finished` has no error |
| agent-host-053 | gate-ask, gate-ask-turn-outcomes (derived from the gate; no test asserts it) | As 052, resolved with deny | The tool does not run; `tool_finished` carries the `denied` error and the `tool_result` has `toolIsError` true; the turn continues |
| agent-host-054 | gate-ask, approval-wait, approval-open (derived from the gate; no test asserts it) | As 052 with `approvalTimeout` of 1 s and nobody resolving | After the deadline the request is `expired`; the tool does not run; `tool_finished` carries the `approvalTimedOut` error |
| agent-host-055 | permission-clear, effective-permission, permissions-listing (derived from `setPermission`; no test asserts it) | `setPermission(.never, tool: "echo", in: "helper")`, then `setPermission(nil, tool: "echo", in: "helper")` | The first returns `ToolPermissionInfo` with `permission` `never` and `overridden` true; the second returns `permission` equal to `defaultPermission` and `overridden` false |
| agent-host-056 | approval-resolve-idempotent (derived from the broker; no test asserts it) | `resolve(id, approve: true, by: "a")` twice on one request | Both return the request with status `approved`; `withdraw` was called once |
| agent-host-057 | approval-resolve-conflict (derived from the broker; no test asserts it) | `resolve(id, approve: true)`, then `resolve(id, approve: false)` | The second throws `ApprovalError.conflict` carrying the request, still `approved` |
| agent-host-058 | permission-set-unknown (derived from `permissions(in:)`; no test asserts it) | `permissions(in: "nobody")` and `setPermission(.auto, tool: "echo", in: "nobody")` | Each throws `agentNotFound("nobody")` |
| agent-host-059 | run-tool-gated, gate-never, gate-single (derived from `runTool`; no test asserts it) | `runTool("echo")` with the `external` set holding `never` for `echo`; then `runTool("echo")` with `external` unset | The first throws `refused(tool: "echo")` and the tool does not run; the second runs, because `echo` is auto by default |
| agent-host-060 | approval-resolve-expired, approval-resolve-not-found (derived from the broker; no test asserts it) | `resolve` on an expired request; `resolve` on a random UUID | `ApprovalError.expired` carrying the request; `ApprovalError.notFound` carrying the id |
| agent-host-061 | approval-resolved-retention, approval-pending-list (derived from the broker; no test asserts it) | Open and resolve 257 requests; list `pending()` | `pending()` is empty; the oldest resolved id answers `notFound`; the last 256 answer idempotently |
| agent-host-062 | external-not-an-agent (derived from the host; no test asserts it) | `agents()` after init; `createSession(agentId: "external")` | `external` is not listed; `createSession` throws `agentNotFound("external")` |
| agent-host-063 | undo-tools-hidden, tools-exposed (derived from the initializer; no test asserts it) | A host built with `undoTools` holding `revert`; a turn's context; `runTool("revert")` | `tools` and the context's tool specs omit `revert`; `runTool` throws `unknownTool("revert")` |
| agent-host-064 | init-migrates-store (derived from the migrator; no test asserts it) | A database holding only the `agents-v1` tables and rows; create the host | `agent_permission_sets` and `agent_activity` exist; the earlier rows are intact |
| agent-host-065 | turn-records-activity, run-tool-activity, host-activity-log (derived from the host; no test asserts it) | A mutating tool that changed something, run once in a turn and once through `runTool`; a read tool run in each | The log holds one entry with actor `agent` and one with actor `external`; the read runs add none |
| agent-host-066 | arrival-model-field, arrival-model-decode | Encode a definition with `arrivalModel` `.role("fast")`; decode a stored definition with no `arrival_model` | The first has `arrival_model` in its JSON; the second decodes with nil |
| agent-host-067 | arrival-model-use, arrival-model-resolved-per-turn | A definition with model `.role("smart")` and arrival model `.role("fast")`; run `trigger`, then a chat turn | The trigger turn's context names the `fast` entry; the chat turn's names the `smart` entry |
| agent-host-068 | arrival-model-unresolvable | An arrival selector no entry satisfies | The turn fails with `turn_failed` and no fallback model is called |
| agent-host-069 | thinking-inheritance | Definition thinking nil, model entry budget 2000 | The context's budget is 2000 and `maxTokens` is 6096 |
| agent-host-070 | thinking-inheritance | Definition thinking 0, entry budget 2000 | The context's budget is nil and `maxTokens` is 4096 |
| agent-host-071 | thinking-inheritance, thinking-inheritance-negative | Definition thinking 1500; then -5 | 1500 with `maxTokens` 5596; then nil with 4096 |
| agent-host-072 | thinking-inheritance-arrival | Arrival model entry has budget 800 and the main model's has 3000; definition thinking nil | An arrival turn's budget is 800 |
| agent-host-073 | default-agent-lookup, default-agent-no-side-effect | A host built with `notifications` among its defaults whose stored definition the user edited | `defaultAgent("notifications")` returns the built-in definition, not the edited one; `defaultAgent("nope")` is nil |
| agent-host-074 | default-agent-arrival-model, default-insert-only-absent | An empty store, and a store that already has `notifications` with no `arrival_model` | The first has arrival model `.role("fast")`; the second keeps its stored definition with nil |
| agent-host-075 | activity-feed | Open `activityFeed()`, run a mutating tool in a turn | One `recorded` item whose entry is the one the turn emitted in its `activity` event |
| agent-host-076 | activity-event-call-id, event-wire-format | A turn's tool call `call-7` changes a notice | The `activity` event carries `call_id` `call-7`, `actor` `agent` and `undoable` true |
| agent-host-077 | refused-ask-recorded, tool-failure-to-model | An `ask` call denied | The log holds a denied entry before the turn's `tool_finished`; the model receives the error result as before |
## Edge Cases

- **Null and empty input**: `send` with empty or whitespace-only text MUST throw `emptyMessage` and store nothing (`send-rejects-empty`). A nil `title` MUST be stored as no title. An empty agent `prompt` MUST give a nil system prompt. A tool-argument string that is not a JSON object MUST give a nil `reason` and MUST NOT fail the run. A round with no text MUST store no assistant message.
- **Boundary values**: `maxToolRounds` of 2 MUST stop after exactly 2 rounds; 0 or a negative value MUST behave as 1 (`max-tool-rounds-bounds`). A nil thinking budget MUST give `maxTokens` 4096.
- **Unknown identifiers**: `send` to an unknown session MUST throw `sessionNotFound`; `createSession` for an unknown agent MUST throw `agentNotFound`; `runTool` with an unknown name MUST throw `unknownTool`; a model that calls an unknown tool MUST receive an error result and the turn MUST continue.
- **Disabled agent**: A disabled agent MUST keep its sessions and refuse new turns with `agentDisabled`; a turn already running when the agent is saved as disabled keeps running (`turn-agent-snapshot`).
- **Concurrent access**: The actor MUST serialise every state change; a second `send` on a session with a running turn MUST throw `turnInProgress`; turns of different sessions MAY interleave at their awaits. Two emits cannot interleave, so `seq` values are gapless per session; a relay that merges deltas keeps them gapless through `first_seq` (`envelope-merge`).
- **Error states**: A throwing plugin load, request build, stream or store write inside a turn MUST end the turn with `turn_failed` and the error's description (`turn-failure-mapping`); a throwing tool MUST NOT end the turn (`tool-failure-to-model`); a failed store write inside `send` before the turn starts MUST propagate to the caller as a thrown error.
- **Cancellation**: `interrupt` during a model round MUST end the turn as `interrupted` and drop the round's unsaved text; during a tool run it MUST leave a `tool_use` with no `tool_result` in the stored history, and the next turn's context then answers it with an interrupted error result (`context-answers-unanswered-calls`), so the session keeps working.
- **Offline or unreachable provider**: The host has no timeout, retry or offline handling of its own; a provider that cannot be reached surfaces as the plugin stream's thrown error and becomes `turn_failed`, and a provider that never answers leaves the turn running until `interrupt`.
- **Wrong or stale data**: A stored message with a role this build does not know MUST be skipped when building the context; a stored session row whose id is not a UUID MUST be skipped in listings.
- **Events with no listener**: Events emitted with no stream and no tail MUST be dropped without error, so a `runTool` activity on a session nobody is watching is not retained.
- **Host restart**: After a restart a session's events restart at `seq` 0 and a turn that was running is gone; its stored messages remain and the session accepts a new `send`.
- **Deleting a running session**: The turn's stream MUST end with no final event, and the cancelled turn MUST emit and store nothing more (`delete-session-running-turn`).

- **Whitespace-only id or name**: `save` trims `.whitespacesAndNewlines`, so an id or name made only of spaces, tabs or newlines is refused with `invalidAgent`, the same as an empty one.
- **Client reconnect**: A client that reconnects to a host sees `seq` restart at 0 when the host was recreated and continue otherwise; it cannot tell which from the envelope, so it resets its tracking on every reconnect (`envelope-seq-memory-only`).

- **Restart with approvals pending**: Approvals are memory only, so after a restart every suspended call is gone without its tool having run, and the broker holds no request; an answer to an old approval id gets `notFound` (`approval-memory-only`).
- **Cancelled waiter**: When the task waiting on an approval is cancelled (an interrupt, a trigger deadline or a session delete), the request MUST expire, withdraw from the presenter, and the tool MUST NOT run; the turn ends as interrupted, not as an approval timeout (`gate-wait-cancel`, `approval-wait-cancel`).
- **Permission changed mid-session**: A change made with `setPermission` while a session is running takes effect on the next call, including a later call in the same turn; a call already waiting on an approval keeps the decision it opened with (`permission-read-per-call`).
- **The external set is not an agent**: `external` is never listed among the agents and can never own a session, so `createSession` for it throws `agentNotFound` (`external-not-an-agent`).
- **Late or repeated approval answers**: Answering with the same decision twice is safe and changes nothing; the opposite decision conflicts and an answer after the deadline reports `expired` (`approval-resolve-idempotent`, `approval-resolve-conflict`, `approval-resolve-expired`).
- **Arrival model removed from the registry**: the next arrival turn fails with `turn_failed` and the notice fans out unchanged; chat turns still work. Level: MUST.
- **Arrival turn that interrupts**: the arrival model applies only to the turn `trigger` starts; a user message sent into the same session afterwards resolves `model`. Level: MUST.
- **Model entry with no thinking budget and a definition budget of nil**: no thinking, `maxTokens` 4096. Level: MUST.
- **`defaultAgent` for an agent added by the user**: nil, because the defaults hold only the built-ins. Level: MUST.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `database` | `BoundedDatabase` | required | Where the host keeps its tables; the daemon passes `events.sqlite`. |
| `registry` | `ModelRegistry` | required | Resolves model selectors and supplies the plugin search paths. |
| `tools` | array of `AgentTool` | required | The one tool set shared by every agent; exposed as `tools`. |
| `defaults` | array of `AgentDefinition` | required | Agents inserted when their id is absent; an edited one is kept. |
| `runtime` | `DaemonAIChat.PluginRuntime` | `.live` | Loads a plugin and runs a built request; tests inject a scripted one. |
| `maxToolRounds` | `Int` | 16 | Model round trips a turn may make before it fails; a value below 1 is taken as 1. |
| `approvalTimeout` | `Duration` | 120 s (`AgentHost.defaultApprovalTimeout`) | How long an `ask` approval stays pending before it expires. |
| `undoTools` | array of `AgentTool` | empty | Tools that only `undo` runs; never offered to a model, over MCP or in the tool list. |
| `AgentDefinition.defaultDeadlineSeconds` | `Double` | 2 | Default `deadlineSeconds` of a definition; the host does not use it. |

Three values are constants, not options: `AgentHost.agentCaller` (`"agent"`, the caller name tools see on a turn's tool runs), `AgentHost.externalPermissionSet` (`"external"`) and `AgentHost.defaultApprovalTimeout` (120 s) and the answer room (4096 tokens added to the thinking budget to make `maxTokens`).

The host reads no environment variable and no settings key.

## Deep Linking

Not applicable: the host has no URL, scheme or route of its own; its HTTP handlers ([Agent Handlers](cookbook:f9f7ae23-0da9-41fb-a065-968a028d059e)) and the MCP bridge have their own ingredients.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none | `No agent with id '<id>'` | `AgentHostError.agentNotFound` description |
| none | `The agent '<id>' is disabled` | `AgentHostError.agentDisabled` description |
| none | `No session with id <UUID>` | `AgentHostError.sessionNotFound` description |
| none | `Session <UUID> already has a turn running` | `AgentHostError.turnInProgress` description |
| none | `An agent needs an id`, `An agent needs a name` | `invalidAgent` reasons from `save` |
| none | `No model is available: add and enable one in the model registry` | `turn_failed` message |
| none | `The agent used tools for <N> rounds without answering` | `turn_failed` message |
| none | `<tool> failed` | `tool_finished` summary on a tool error |

Every string is a hardcoded English literal; none goes through a localization table. Error descriptions of other types and the `{"error":...}` result are passed on as they arrive.

## Accessibility Options

Not applicable: the host has no visual or motion output, so Reduce Motion, Increase Contrast and Differentiate Without Color do not apply.

## Feature Flags

Not applicable: the source reads no flag; the agent's `enabled` field is stored data that gates `send`, not a feature flag.

## Analytics

Not applicable: the source emits no analytics event. The `activity` event describes a mutating tool run for the host's feed and is not persisted by the host.

## Privacy

- **Data collected**: The host stores each session's user text, assistant text, tool-call arguments and tool results, and the agent definitions (prompts included), all as plaintext JSON.
- **Storage**: In the handed database's `agent_definitions`, `agent_sessions` and `agent_messages` tables; nothing is encrypted by the host. Thinking text and usage are streamed but not stored.
- **Transmission**: Each round sends the session's whole stored history, the system prompt and the tool specs to the provider through the chosen plugin; the host adds no redaction. Events leave the process only through whatever consumes the returned streams.
- **Retention**: A session and its messages are kept until `deleteSession`; the host defines no expiry or size limit.

- **Permissions and approvals**: Permission sets are stored as plaintext JSON in `agent_permission_sets` (and an agent's in its definition). An approval request holds the tool name and arguments, so they can contain the user's data, but it is kept in memory only and lost at restart; the presenter that shows it is the owner's.
- **Activity**: Successful changing tool runs are stored with their arguments and summary in `agent_activity` (see the activity-log ingredient).
## Logging

Not applicable: the source contains no logging call; failures are reported through thrown errors, `turn_failed` events and tool error results.

## Platform Notes
- **SwiftUI**: The host has no view dependency. Keep the host out of views: hold it in an app-level model, call `agents()` and `session(_:)` from a `Task` and iterate the `AsyncStream` from `send` or `events` there, and publish the rendered transcript through an `@Observable` model that views read. Apply envelopes on the main actor in `seq` order, and reset the tracked `seq` whenever the stream is reopened, since it restarts after a host restart.
- **AppKit / UIKit**: The host has no AppKit or UIKit dependency. A controller starts one `Task` per open session that iterates `events(_:)` and updates its view state on the main actor; cancelling that task stops the tail and the host removes it. A host on another platform injects its own `PluginRuntime` through the initializer in place of `.live`; the host is an `actor` and its public types are `Sendable`, so the compiler keeps the isolation.
- **Compose**: Model the host as a class that owns a single-threaded `CoroutineDispatcher` (or a `Mutex`) for the actor guarantee, with the per-turn stream and each tail as a `MutableSharedFlow` or `Channel` of envelopes, `send` returning a `Flow`, and `interrupt` cancelling the turn's `Job` (`CancellationException` maps to the `"interrupted"` stop reason). Persist with Room or SQLite using the same tables (including `agent_permission_sets` and `agent_activity`); JSON columns map to `kotlinx.serialization` with snake_case names.
- **React/Web**: Model it as an async class in a service worker or backend, with the turn as an async function that cancels through `AbortController`, streams as `AsyncIterable<Envelope>`, and events delivered as server-sent events named by `type`. JavaScript's single thread gives the serialisation the actor gives here, but a turn's awaits still interleave, so the one-turn-per-session map is still required. A browser has no subprocess provider, so only the HTTP plugin path applies.
- **WinUI 3**: Model the host as a .NET class guarded by a `SemaphoreSlim(1,1)` in place of the actor, with `interrupt` calling `CancellationTokenSource.Cancel()` on the turn's token; `OperationCanceledException` maps to the `"interrupted"` stop reason. Run a turn as a `Task` started with `Task.Run` and track it in a `Dictionary<Guid, Task>` for one-turn-per-session. Use `System.Threading.Channels.Channel<AgentEnvelope>` per consumer, exposed as `IAsyncEnumerable<AgentEnvelope>`, in place of `AsyncStream`; a tail's removal on termination maps to disposing the enumerator. Persist with `Microsoft.Data.Sqlite` in the same tables, with `System.Text.Json` using `JsonNamingPolicy.SnakeCaseLower` and a `JsonConverter` for the flat, `type`-discriminated `AgentEvent`. Dates are ISO 8601 (`DateTimeOffset`); `INotifyPropertyChanged` and `ObservableCollection<T>` belong in a view model that consumes the stream, not in the host. `HttpClient` replaces the plugin transport in a Windows App SDK app.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentHost.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentDefinition.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentEvent.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentStore.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/ApprovalBroker.swift` | planned |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentHost+Gate.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentHost+Undo.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentHost+Triggers.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/AgentHost+Activity.swift` | unverified |

## Design Decisions

**Decision**: The host keeps two kinds of stream: a per-turn stream returned by `send`, and a per-session tail from `events(_:)` that spans turns, and both receive the same numbered envelope.
**Rationale**: Ending the per-turn stream does not stop the turn and the tail lasts until the session is deleted or the caller stops listening, so the requesting client can follow one turn while a second client watches the session; the shared `seq` lets a client detect a gap or a repeat.
**Approved**: pending

**Decision**: `seq` lives in memory and restarts at 0 for a session after the host is recreated, separate from the stored message `seq`.
**Rationale**: Events are a live feed, not a log, and the host persists only the messages.
**Approved**: pending

**Decision**: A tool that throws, or a tool that does not exist, is returned to the model as an error result and the turn continues; only cancellation and host-level failures end the turn.
**Rationale**: This lets the model correct a bad call itself instead of failing the whole turn.
**Approved**: pending

**Decision**: A `role` selector that no enabled entry holds falls back to the first enabled entry, but a `config` selector never falls back.
**Rationale**: The fallback makes an agent work as soon as any model is set up; a `config` selector names one entry on purpose, and the registry treats a disabled entry as out of service everywhere.
**Approved**: pending

**Decision**: The plugin is chosen on the first round and reused, and a provider that is not an HTTP provider with native tool support gets `PromptedToolCallingPlugin`.
**Rationale**: A subprocess provider never receives native tool definitions, and choosing once keeps a turn's rounds on one request shape.
**Approved**: pending

**Decision**: `toolPermissions` is enforced by the gate on every call; `arrival` and `deadlineSeconds` are read only by `trigger` and `arrivalAgents`, never by a turn.
**Rationale**: Permissions were stored in phase 1 and are enforced from phase 2 (`tool-permissions-enforced`); arrival and deadline describe when a run starts and how long a caller waits, which only a trigger decides (`arrival-deadline-not-in-turns`).
**Approved**: pending

**Decision**: `runTool` reports activity only for mutating tools run in a session, and records nothing else.
**Rationale**: It serves a client of the host's handlers or its MCP bridge; the model's own view of a conversation is made only by turns, so a direct run must not add `tool_use` messages to it.
**Approved**: pending

**Decision**: A turn emits its terminal event before finishing the per-turn stream and clearing its running marker.
**Rationale**: Every consumer then sees the terminal event as the last one before the stream ends, and a `send` made after the stream ends does not meet a stale `turnInProgress`.
**Approved**: pending

**Decision**: The envelope carries no host-instance epoch; a client resets its `seq` tracking when it reconnects.
**Rationale**: Adding an epoch changes the wire format that clients already read; until that change is approved, the reset rule in `envelope-seq-memory-only` is how a client tells a restart from a repeat.
**Approved**: pending

**Decision**: This ingredient specifies the `AgentDefinition`, `AgentEvent`/`AgentEnvelope` and `AgentStore` contracts together with the host and does not split them into ingredients of their own.
**Rationale**: The host is the only producer of events and the only user of the store and definition in the SDK, the four types change together, and a split would put one behaviour across several ingredients with no second consumer to justify it; a split stays possible if another host appears.
**Approved**: pending

**Decision**: One gate decides every tool call, a model's and an external one, and read tools pass it as well as mutating ones.
**Rationale**: A read can leak data as well as a write can change it, and a single gate means no path (turn, external, MCP) can reach a tool around the permission; the tool's default permission keeps reads `auto` unless a user chooses otherwise.
**Approved**: pending

**Decision**: Approvals live in memory only, and a restart ends every suspended call without running its tool.
**Rationale**: An approval is a short-lived decision about a call that no longer exists after a restart, so persisting it would only let a stale answer run a call nobody is waiting on; the retained resolved requests exist only to answer a late or repeated reply precisely.
**Approved**: pending

**Decision**: Thinking follows the model entry unless the definition says otherwise, and 0 turns it off.
**Rationale**: The model entry already knows whether its model can think and how much; a per-agent nil that inherits keeps one place to set it, and an explicit 0 gives the user a way to switch it off for an agent without editing the entry.
**Approved**: pending

**Decision**: An arrival turn may use a different model, and a bad arrival model fails the turn instead of falling back.
**Rationale**: An arrival turn blocks fan-out against a deadline, so a fast small model suits it; falling back to the slower model would silently break the deadline the user chose the fast model to meet.
**Approved**: pending

**Decision**: The host answers `defaultAgent(_:)` from the defaults it was given, not from the database.
**Rationale**: Reset to default must give the shipped definition even after edits, and the host already holds it; no new storage and no second source for what "default" means.
**Approved**: pending

**Decision**: The host exposes the log's feed as `activityFeed()` rather than handing out the log.
**Rationale**: Callers need to watch, not to write; handing out the stream keeps `record` and `markUndone` reachable only from the host.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | partial | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

should-separate-ui-logic-and-data passes: the host owns turn orchestration and event fan-out, persistence sits behind `AgentStore`, model resolution behind `ModelRegistry`, request building and transport behind the injected `PluginRuntime`, and tool behavior behind `AgentTool`. must-unit-test-business-logic is partial: `AgentHostTests.swift` drives the loop through a scripted runtime and fake tools (including `deleteRunningSession` and `roundLimitFloor`), `AgentStoreTests.swift` covers defaults, round trips, ordering, sequencing and deletion, and `AgentEventTests.swift` covers the wire; but these requirements have no test and their vectors are derived: `host-error-descriptions`, `send-stores-user-message`, `send-refusal-stores-nothing`, `reason-extraction` (all but the `"testing"` case), `init-throws`, `init-migrates-store`, `events-tail-no-replay`, `events-tail-unchecked-session`, `events-tail-removal`, `send-stream-detach`, `turn-agent-snapshot`, `plugin-choice-once`, `turn-failure-mapping`, `store-session-skip`, `persistence-durability` and `create-session-ignores-enabled`. should-return-typed-errors is partial: every failure either throws a typed `AgentHostError` or becomes a `turn_failed` or an error result, `maxToolRounds` is clamped to at least 1 (`max-tool-rounds-bounds`), and the deletion race is specified (`delete-session-running-turn`); it stays partial because a tool call cut short by an interrupt leaves a `tool_use` with no result. must-make-user-facing-strings-localizable fails because every message the host authors is an English literal. must-leave-consistent-state-on-timeout fails because no model round or tool run has a time limit; `interrupt` is the only way to stop a stalled one. must-restore-state-after-interruption is partial: sessions and messages survive a restart, but the running turn, its streams and the event counters do not, and a tool call cut short leaves a `tool_use` with no result. must-detect-corrupt-data is partial: a message's sequence number and its session's update time are written in one database write, but session deletion is two separate deletes with no foreign key; a turn running when its session is deleted is cancelled and stores nothing more, so it leaves no orphan rows.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.7.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.7.0 | 2026-12-06 | Claude Sonnet 5.5 | Phase 4: arrivalModel, thinking inheritance (nil, 0, N), defaultAgent(_:), activityFeed(), activity event call_id/actor/undoable, refused asks recorded (agent-host-066 to 077) |
| 1.6.0 | 2026-12-06 | Mike Fullerton | Phase 2: per-tool permission gate (auto/ask/never, the external set), approvals broker and events, activity log and undo hooks, triggers hooks, agents-v2 migration |
| 1.5.0 | 2026-12-06 | Mike Fullerton | A merged envelope carries first_seq, so seq stays gapless for gap-checking clients |
| 1.4.0 | 2026-12-06 | Mike Fullerton | send refuses empty or whitespace-only text with emptyMessage |
| 1.3.0 | 2026-12-06 | Mike Fullerton | A tool error thrown because of cancellation counts as cancellation; AgentStore.append refuses a deleted session |
| 1.2.0 | 2026-12-06 | Mike Fullerton | Add context-answers-unanswered-calls: a tool call left unanswered by an interrupt is answered with an interrupted error result in the next context (agent-host-047) |
| 1.1.0 | 2026-11-25 | Mike Fullerton | Add envelope-merge: AgentEnvelope.merging folds a session's consecutive text or thinking deltas (agent-host-045, 046) |
| 1.0.0 | 2026-11-25 | Mike Fullerton | Initial creation |
