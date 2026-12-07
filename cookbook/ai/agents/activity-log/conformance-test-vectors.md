
The source is a stub with no tests beside it; every vector below is derived from the design section 1.3, not from an existing test. Derived test names are suggestions for the port.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| activity-log-001 | record-mutating-success, record-from-agent, record-fields | An agent turn runs a mutating tool with arguments containing `"reason":"tidy"`; the tool returns `changed: true`, summary "Archived 3" and an inverse | One entry is stored with actor `agent`, agentId the agent id, reason `tidy`, summary "Archived 3", the inverse, the session id; `entries(limit: -1, agentId: nil, sessionId: nil)` returns it |
| activity-log-002 | record-from-external | The gated external path runs a mutating tool for caller "cli" with `changed: true` | One entry with actor `external` and agentId "cli" |
| activity-log-003 | record-from-user | A host's user path calls `activityLog.record` with an entry of actor `user` | `entry(id)` returns it with actor `user` |
| activity-log-004 | record-skip-read | A read tool (not mutating) runs and succeeds | `entries` is unchanged |
| activity-log-005 | record-skip-blocked | A mutating tool call is refused by `never`; another is `ask` and denied, and another `ask` and left to expire | `entries` holds no entry for the `never` call; it holds one entry each for the denied and the expired call (see activity-log-026 and activity-log-027) |
| activity-log-006 | record-skip-failed | A mutating tool throws | `entries` is unchanged |
| activity-log-007 | record-skip-unchanged, outcome-changed | A mutating tool returns `changed: false` | `entries` is unchanged |
| activity-log-008 | outcome-changed, entry-optional-decode | Decode a `ToolOutcome` JSON with no `changed` key; decode an `ActivityEntry` JSON with no `actor`, `inverse`, `undoneAt`, `undoneBy` or `undoOf` | `changed` is `true`; the entry decodes with those fields nil |
| activity-log-009 | entry-empty-reason | Arguments with `"reason":""` | The stored entry's `reason` is nil |
| activity-log-010 | log-entries | Record entries at times t1 < t2 < t3 | `entries` returns t3, t2, t1 |
| activity-log-011 | log-entries-limit | Five entries recorded | A limit of 2 returns the newest two; a limit of -1 returns all five |
| activity-log-012 | log-entries-filters | Entries for agents "a" and "b", and two sessions | `agentId: "a"` returns only a's; `sessionId` returns only that session's |
| activity-log-013 | log-mark-undone, log-mark-undone-once | A not-undone entry; call `markUndone` twice | First call returns `true` and sets `undoneAt` and `undoneBy`; second returns `false` and changes nothing |
| activity-log-014 | log-mark-undone-atomic | Two concurrent `markUndone` calls on one entry | Exactly one returns `true` |
| activity-log-015 | log-entry | An id no entry has | `entry(id)` returns nothing |
| activity-log-016 | log-prune | Entries older and newer than a cutoff | `prune` returns the count it deleted and those entries are gone from `entries` |
| activity-log-017 | undo-signature, undo-ungated, undo-tool-set, undo-entry, undo-mark-original, undo-result | An entry whose inverse names tool T, and T's permission is `never` | `undo` runs T, returns `UndoResult` with `undone` the original and `undo` an entry with `undoOf` = original id, reason `Undo: ` followed by the original summary, actor from the context; the original now has `undoneAt` and `undoneBy` = the undo entry's id |
| activity-log-018 | undo-not-found | An id no entry has | `ActivityError.notFound` |
| activity-log-019 | undo-already-undone | Undo an entry, then undo it again | Second call throws `ActivityError.alreadyUndone` |
| activity-log-020 | undo-not-invertible | An entry with a nil inverse | `ActivityError.notInvertible` |
| activity-log-021 | undo-conflict | The inverse tool throws an error whose `toolFailureKind` is `.conflict` with message "changed since" | `ActivityError.conflict("changed since")`; the original is not marked undone |
| activity-log-022 | undo-target-not-found | The inverse tool throws an error whose `toolFailureKind` is `.notFound` with message "gone" | `ActivityError.targetNotFound("gone")` |
| activity-log-023 | undo-tools-hidden | A tool supplied only as `undoTools` | It is absent from the tool list offered to a model and from `GET /agent/tools`; an entry's inverse naming it still undoes |
| activity-log-024 | log-migration, durability | A database migrated with `agents-v1` only, then opened by the host | `agent_activity` and `agent_permission_sets` exist after `agents-v2`, and `approval` and `trigger` columns exist after `agent-activity-v2` (see activity-log-034); an entry recorded before restart is returned after it |
| activity-log-025 | entry-reason-display | An entry with nil `reason` | The consumer shows "(no reason given)"; the stored value stays nil |
| activity-log-026 | record-refused-ask, record-refused-ask-summary, record-refused-ask-undo | An `ask` call to a mutating tool is denied by the user | One entry: actor of the call, approval `{requestId, denied, by: "user"}`, inverse nil, summary from `describe(arguments:)`; the call fails 403 `denied`; undoing the entry throws `notInvertible` |
| activity-log-027 | record-refused-ask | An `ask` call whose approval times out | One entry with approval outcome `expired` and `by` nil; the call fails 408 `approval_timed_out` |
| activity-log-028 | entry-approval-approved, entry-approval | An `ask` call approved, then the tool succeeds with `changed: true` | One entry with approval outcome `approved`, `by` the approver, an inverse |
| activity-log-029 | entry-approval-approved | An `auto` call that succeeds | The entry's approval is nil |
| activity-log-030 | entry-trigger | An agent run by the arrival trigger changes a notice; a chat turn does the same | The first entry has trigger `notice`; the second has nil |
| activity-log-031 | entry-optional-decode, entry-wire-keys | Decode an entry JSON with no `approval` and no `trigger`; encode one with both | The first decodes with both nil; the second encodes `approval.request_id`, `approval.outcome`, `approval.by` and `trigger` |
| activity-log-032 | feed-recorded, feed-live-only, feed-multi | Open two feeds; record an entry | Both yield one `recorded` item with the entry; a feed opened afterwards yields nothing for it |
| activity-log-033 | feed-undone, feed-order, undo-entry-approval | Undo an entry with a feed open | The feed yields `recorded` (the undo entry, nil approval and trigger), then `undone` (the original, with `undoneAt` and `undoneBy`) |
| activity-log-034 | log-migration | A database with `agents-v2` and rows written before `agent-activity-v2` | The migration adds `approval` and `trigger`; existing rows decode with both nil |
| activity-log-035 | feed-terminate | Cancel a consumer of one of two open feeds, then record | The cancelled stream ends; the other still receives the item |
| activity-log-036 | record-refused-never | A call refused by `never` | No entry and no feed item |
