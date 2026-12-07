
- **Empty log**: `entries` on a log with no rows MUST return an empty list. Level: MUST.
- **Missing id**: `entry(_:)` for an unknown id MUST return nothing, and `markUndone` for an unknown id MUST return `false`. Level: MUST.
- **Limit of zero**: the design defines only `-1` as "all"; a limit of zero follows the database query's own behavior and is not specified. Level: not specified (a fact, not a gap: no caller passes it in the design).
- **Empty or whitespace reason**: an empty string is stored as nil; the source's `reason(in:)` tests for emptiness only, so a whitespace-only reason is stored as given. Level: MUST for the empty case.
- **Missing or non-string reason**: arguments with no `reason`, or a `reason` that is not a string, MUST give a nil reason. Level: MUST.
- **Arguments not a JSON object**: `reason(in:)` returns nil, so the entry has a nil reason. Level: MUST.
- **Entry from a phase-1 database**: rows and events written before phase 2 have no `actor`; decoding MUST succeed with the fields nil. Level: MUST.
- **Undo of an undo entry**: an undo entry carries its own inverse, so undoing it follows the same rules and marks the undo entry undone. Level: MUST.
- **Inverse tool absent**: if the inverse names a tool in neither `tools` nor `undoTools`, the run fails with `AgentToolError.unknownTool`; the design maps only classified errors to `ActivityError`, so this error is not mapped. Level: MUST NOT mark the original undone.
- **Unclassified tool error during undo**: an error that does not conform to `ClassifiedToolError` is not mapped to `conflict` or `targetNotFound`; the original MUST NOT be marked undone. Level: MUST.
- **Concurrent undo of one entry**: governed by `markUndone` atomicity; the open question on `undo-failure-ordering` covers the window between running the inverse and marking.
- **Concurrent record and read**: `Sendable` and database-serialised; a reader sees an entry only once its write has committed. Level: MUST.
- **Database unavailable**: `record`, `entries`, `entry`, `markUndone` and `prune` are database calls that can throw; the design does not state whether a failed `record` fails the tool call that triggered it, and the source has no code yet. Not specified.
- **Offline or disconnected state**: not applicable, the log is local and never touches a network.
- **Pruned entry**: an entry removed by `prune` is gone for undo, so undoing it throws `ActivityError.notFound`. Level: MUST.

