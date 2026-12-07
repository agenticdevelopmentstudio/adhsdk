
### The entry

- **entry-existing-fields**: An `ActivityEntry` MUST keep the fields it has today: `id` (UUID), `occurredAt` (Date, when the tool ran), `agentId` (String), `sessionId` (UUID, optional), `tool`, `argumentsJSON`, `reason` (optional) and `summary`.
- **entry-actor**: An `ActivityEntry` MUST carry an `actor` with exactly three values: `agent`, `external` and `user`.
- **entry-agent-id**: For an entry from an agent turn, `agentId` MUST be the agent's id. For an external or user entry, `agentId` MUST be the caller name from the `ToolCallContext`. This matches today's rule that `agentId` is `context.agentId` when present and `context.caller` otherwise.
- **entry-inverse**: An `ActivityEntry` MUST carry `inverse`, an optional `ToolInvocation` (tool name plus `argumentsJSON`), copied from `ToolOutcome.inverse`.
- **entry-undo-links**: An `ActivityEntry` MUST carry `undoneAt` (optional Date), `undoneBy` (optional UUID, the entry that undid this one) and `undoOf` (optional UUID, the entry this one undid). All three MUST be nil on a newly recorded entry that is not itself an undo, except `undoOf`, which MUST be set on an undo entry.
- **entry-optional-decode**: Every field added to `ActivityEntry` after phase 1 (`actor`, `inverse`, `undoneAt`, `undoneBy`, `undoOf`, and from phase 4 `approval` and `trigger`) MUST be optional on decode, so an entry encoded without them still decodes.
- **entry-wire-keys**: An `ActivityEntry` MUST encode with the `activity` event's keys — `id`, `at` (`occurredAt`), `actor`, `agent_id`, `session_id`, `tool`, `arguments` (`argumentsJSON`), `reason`, `summary` — plus `inverse`, `undone_at`, `undone_by`, `undo_of`, `approval` and `trigger`, so one parser reads the event, `GET activity` and an `UndoResult`. Decoding MUST also accept the camelCase keys (`occurredAt`, `agentId`, `sessionId`, `argumentsJSON`, `undoneAt`, `undoneBy`, `undoOf`) it encoded with before.
- **entry-empty-reason**: An empty `reason` MUST be stored as nil. Today's `AgentHost.reason(in:)` already returns nil for an empty or missing `reason` string.
- **entry-reason-display**: A nil `reason` MUST be shown by consumers as "(no reason given)". The log stores nil, not that text.

### The log

- **log-type**: `ActivityLog` MUST be a `final class` and `Sendable`, constructed with `init(database: BoundedDatabase)`, using the database the host is handed.
- **log-table**: Entries MUST be persisted in the table `agent_activity`.
- **log-migration**: The table `agent_activity` MUST be created by migration `agents-v2`, which also creates `agent_permission_sets`; migration `agent-activity-v2` (phase 4) adds the nullable columns `approval TEXT` and `trigger TEXT`. The migration identifier MUST start with `agents-`, as the `agents-v1` identifiers do, so it sits beside the owner's own migrator without colliding.
- **log-record**: `record(_:)` MUST persist the given `ActivityEntry`.
- **log-entries**: `entries(limit:agentId:sessionId:)` MUST return entries newest first.
- **log-entries-limit**: A `limit` of `-1` MUST return all matching entries.
- **log-entries-filters**: `entries` MUST narrow the result by `agentId` and by `sessionId` when they are given.
- **log-entry**: `entry(_ id:)` MUST return the entry with that id, or nothing when no entry has it.
- **log-mark-undone**: `markUndone(_ id:, by:, at:)` MUST set `undoneAt` to `at` and `undoneBy` to `by` on the entry, and MUST return `true` only when it did so.
- **log-mark-undone-once**: `markUndone` MUST succeed only when the entry's `undoneAt` is null, and MUST return `false` otherwise, leaving the entry unchanged.
- **log-mark-undone-atomic**: `markUndone` MUST be atomic, so of two concurrent calls on the same entry exactly one returns `true`.
- **log-prune**: `prune(before:keepingAtMost:) -> Int` MUST delete entries and return how many it deleted.
- **log-prune-schedule**: `prune(before:keepingAtMost:)` MUST delete every entry whose `occurredAt` is earlier than `before`, then every entry beyond the `keepingAtMost` newest, and return the number deleted. The log never prunes itself: the host calls it from its own retention sweep (roosterd calls it with the same days and count it applies to its events, at startup and daily).

### What is recorded

- **record-mutating-success**: The host MUST record an entry for every mutating tool run that succeeded and reported `ToolOutcome.changed == true`.
- **record-from-agent**: A qualifying run from an agent turn MUST be recorded with actor `agent`.
- **record-from-external**: A qualifying run from the gated external path MUST be recorded with actor `external`.
- **record-from-user**: A qualifying change on a host's user path MUST be recorded with actor `user`, written by the host through `activityLog.record`.
- **record-skip-read**: A read tool's run MUST NOT be recorded.
- **record-skip-blocked**: A call refused by a `never` permission MUST NOT be recorded. A call that was asked about and then denied or left to expire IS recorded, under `record-refused-ask`.
- **record-skip-failed**: A failed call MUST NOT be recorded.
- **record-skip-unchanged**: A run that reports `changed: false` MUST NOT be recorded.
- **outcome-changed**: `ToolOutcome` MUST carry `changed: Bool`, defaulting to `true`, and optional on decode.
- **record-fields**: A recorded entry MUST take its `tool` and `argumentsJSON` from the call, its `reason` from the call's `reason` argument, its `summary` from `ToolOutcome.summary`, its `inverse` from `ToolOutcome.inverse`, and its `sessionId` from the `ToolCallContext`.

### Undo

- **undo-signature**: The host MUST expose `undo(_ entryId: UUID, by context: ToolCallContext) async throws -> UndoResult`, where `UndoResult` is `{undone: ActivityEntry, undo: ActivityEntry}`.
- **undo-not-found**: Undoing an id no entry has MUST throw `ActivityError.notFound`.
- **undo-already-undone**: Undoing an entry that is already undone, or whose undo is already running, MUST throw `ActivityError.alreadyUndone`.
- **undo-not-invertible**: Undoing an entry with no `inverse` MUST throw `ActivityError.notInvertible`.
- **undo-ungated**: The host MUST run the inverse without the permission gate, because undo is the user's action, so a `never` or `ask` permission on the inverse's tool MUST NOT block it.
- **undo-tool-set**: The inverse MUST be resolved among `tools + undoTools`.
- **undo-tools-hidden**: A tool passed as `undoTools` MUST NOT be offered to a model, MUST NOT be offered over MCP and MUST NOT be listed by `GET /agent/tools`; only undo runs it.
- **undo-conflict**: A tool error that classifies itself (`ClassifiedToolError.toolFailureKind`) as `.conflict` MUST map to `ActivityError.conflict(message)`.
- **undo-target-not-found**: A tool error that classifies itself as `.notFound` MUST map to `ActivityError.targetNotFound(message)`.
- **undo-entry**: On success the host MUST record the undo as an entry of its own, with its own inverse (the inverse of the inverse run), the actor taken from the context, `undoOf` set to the original entry's id, and reason `Undo: <original summary>`.
- **undo-mark-original**: After recording the undo entry the host MUST mark the original undone through `markUndone`, with `by` set to the undo entry's id.
- **undo-result**: The returned `UndoResult.undone` MUST be the original entry and `UndoResult.undo` the new undo entry.
- **undo-recorded-like-any**: The undo entry is recorded whenever the inverse run succeeds, even if it reports no change (the target already stood where the inverse puts it): `UndoResult` always carries the undo entry, and the original is marked undone either way. A failed inverse records nothing.
- **undo-failure-ordering**: `undo` MUST claim the entry before running its inverse: the host keeps the ids of undos in flight, and a second `undo` of an entry that is in flight or already has `undoneAt` set throws `ActivityError.alreadyUndone` without running anything. The order is: run the inverse, then record the undo entry and mark the original undone in one transaction (`recordUndo(_:of:at:)`: both or neither), then release the claim. When the inverse fails, nothing is recorded or marked and the claim is released, so the undo can be retried. When that transaction fails after the inverse ran, the error propagates to the caller unchanged and the claim is kept for the host's life, so a retry throws `alreadyUndone` instead of running the inverse a second time.
- **error-classes**: `AgentToolError` gains `refused(tool:)`, `denied(tool:)` and `approvalTimedOut(tool:)`; `ToolFailureKind` has the cases `notFound` and `conflict`; `ClassifiedToolError` is a protocol refining `Error` with `var toolFailureKind: ToolFailureKind { get }`. These are cross-references to the gate and tool recipes; the log recipe uses only `ToolFailureKind` and `ClassifiedToolError`, for undo.

### Concurrency and durability

- **concurrency-sendable**: `ActivityLog` MUST be safe to call from any thread or task, because it is `Sendable` and every call reaches the database through the `BoundedDatabase`.
- **durability**: Recorded entries MUST survive a restart of the host, because they live in the table `agent_activity` of the host's database. An entry is ephemeral only if `prune` deletes it.

### Approval and trigger (phase 4)

- **entry-approval**: An `ActivityEntry` MUST carry `approval`, an optional `ActivityApproval` of `{requestId: String, outcome: approved|denied|expired, by: String?}`, where `by` is the caller name of whoever answered (`user` for the person, an XPC or CLI caller's name otherwise) and nil for `expired`. Encoded keys: `approval.request_id`, `approval.outcome`, `approval.by`.
- **entry-approval-approved**: A recorded entry for a call whose gate was `ask` and which was approved MUST carry `approval` with outcome `approved`; a call whose gate was `auto` MUST carry nil.
- **entry-trigger**: An `ActivityEntry` MUST carry `trigger`, an optional String naming what started the turn that made the call: `notice` for an agent run by the arrival trigger, nil for a chat turn, an external call and a user change.
- **record-refused-ask**: When a call's gate is `ask` and the approval is denied or times out, the host MUST record an entry for the call with approval outcome `denied` or `expired`, `inverse` nil and the actor of the call, and MUST then fail the call as before (403 `denied`, 408 `approval_timed_out`).
- **record-refused-ask-summary**: That entry's `summary` MUST come from `AgentTool.describe(arguments:)`, since the tool did not run and has no `ToolOutcome.summary`; `reason` MUST come from the call's `reason` argument as for any entry.
- **record-refused-ask-undo**: Undoing such an entry MUST throw `ActivityError.notInvertible`, because it has no inverse.
- **record-refused-never**: A call refused by `never` MUST NOT be recorded, because the user was never asked and nothing was decided.
- **record-approved-once**: An approved call that then fails, or reports `changed: false`, MUST NOT be recorded, as in phase 2.
- **undo-entry-approval**: An undo entry MUST carry nil `approval` and nil `trigger`, because undo is ungated and is the user's action.

### The feed (phase 4)

- **feed-signature**: `ActivityLog.feed() -> AsyncStream<ActivityFeedItem>` MUST return a new stream per call, where `ActivityFeedItem` is `{kind: recorded|undone, entry: ActivityEntry}`.
- **feed-recorded**: Every `record(_:)` and the undo entry written by `recordUndo(_:of:at:)` MUST yield a `recorded` item carrying the entry as stored, after its write has committed.
- **feed-undone**: A successful `markUndone` and the original entry marked in `recordUndo` MUST yield an `undone` item whose entry carries `undoneAt` and `undoneBy`.
- **feed-order**: For `recordUndo`, the `recorded` item for the undo entry MUST precede the `undone` item for the original.
- **feed-live-only**: The stream MUST yield only what happens after it was created and MUST NOT replay history; a consumer loads history with `entries`.
- **feed-multi**: Any number of streams MAY be open at once, each receiving every item.
- **feed-terminate**: Cancelling the consuming task MUST end that stream and release its continuation, with no effect on the others.
- **feed-no-throw**: A failed write MUST yield nothing.
- **feed-unbounded**: A slow consumer MUST NOT block `record`; the stream buffers without a limit.
- **event-call-id**: The `activity` event a turn emits (specified in the host recipe) MUST carry `call_id`, the id of the tool call that made the change, so a chat session matches the activity to its tool row; `actor`; and `undoable`, true when the entry has an inverse and approval is not `denied` or `expired`. A consumer MUST NOT rely on `undoable` alone to know the entry is not yet undone: `undone_at` says that.
