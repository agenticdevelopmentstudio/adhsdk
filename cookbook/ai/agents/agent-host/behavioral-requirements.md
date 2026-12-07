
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
