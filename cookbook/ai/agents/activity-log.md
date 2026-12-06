---
id: 32d23acb-d6c7-4fd6-80bd-e826c6c31f19
title: "Activity Log"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-06
modified: 2026-12-06
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Persistent log of every state-changing tool run by an agent, external caller or user, each with reason, summary and inverse, listed newest first and undoable once."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - activity-log
  - undo
  - persistence
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Activity Log

## Overview

The Activity Log is the agent host's persistent record of every change a tool made, whether the change came from an agent turn, from an external caller, or from a host's own user path. Each entry carries the tool, its arguments, the reason given, a one-line summary, and the inverse (the tool call that undoes the change), so the entry can be listed and later undone. It is the `ActivityLog` class in `Agents/Agent/ActivityLog.swift`, backed by the database the host is handed (a `BoundedDatabase`), plus the extended `ActivityEntry` type that today is only emitted as an event and not stored.

This recipe covers the log, the entry shape, what is and is not recorded, and the undo contract (`AgentHost.undo`, `UndoResult`, `ActivityError`). The host that owns the log and runs undo is specified in `ai/agents/agent-host`; the tool contract (`AgentTool`, `ToolOutcome`, `ToolInvocation`) is specified in `ai/agents/agent-tool`. The `GET activity` and `POST activity/<id>/undo` routes are only cross-references here; their wire contract belongs to the handlers recipe.

This recipe is written before the code (recipes-first). The source file today is a stub: `ActivityLog` holds a `BoundedDatabase` and an `init(database:)` and nothing else, and its doc comment reads "Built out in phase 2". Every requirement below traces to section 1.3 of the Phase 2 design (`docs/superpowers/specs/2026-12-06-model-support-phase-2-design.md`), to the parts of sections 1.1 and 1.5 that touch the log, or to the existing types in `Agents/Agent/AgentDefinition.swift` (`ActivityEntry`), `AgentTool.swift` (`ToolOutcome`, `ToolInvocation`, `ToolCallContext`, `AgentToolError`), `AgentStore.swift` (the `agents-v1` migrator) and `AgentHost.swift` (`activity(tool:argumentsJSON:outcome:context:)`, `reason(in:)`).

## Behavioral Requirements

### The entry

- **entry-existing-fields**: An `ActivityEntry` MUST keep the fields it has today: `id` (UUID), `occurredAt` (Date, when the tool ran), `agentId` (String), `sessionId` (UUID, optional), `tool`, `argumentsJSON`, `reason` (optional) and `summary`.
- **entry-actor**: An `ActivityEntry` MUST carry an `actor` with exactly three values: `agent`, `external` and `user`.
- **entry-agent-id**: For an entry from an agent turn, `agentId` MUST be the agent's id. For an external or user entry, `agentId` MUST be the caller name from the `ToolCallContext`. This matches today's rule that `agentId` is `context.agentId` when present and `context.caller` otherwise.
- **entry-inverse**: An `ActivityEntry` MUST carry `inverse`, an optional `ToolInvocation` (tool name plus `argumentsJSON`), copied from `ToolOutcome.inverse`.
- **entry-undo-links**: An `ActivityEntry` MUST carry `undoneAt` (optional Date), `undoneBy` (optional UUID, the entry that undid this one) and `undoOf` (optional UUID, the entry this one undid). All three MUST be nil on a newly recorded entry that is not itself an undo, except `undoOf`, which MUST be set on an undo entry.
- **entry-optional-decode**: Every field added to `ActivityEntry` in phase 2 (`actor`, `inverse`, `undoneAt`, `undoneBy`, `undoOf`) MUST be optional on decode, so an entry encoded without them still decodes.
- **entry-wire-keys**: An `ActivityEntry` MUST encode with the `activity` event's keys — `id`, `at` (`occurredAt`), `actor`, `agent_id`, `session_id`, `tool`, `arguments` (`argumentsJSON`), `reason`, `summary` — plus `inverse`, `undone_at`, `undone_by` and `undo_of`, so one parser reads the event, `GET activity` and an `UndoResult`. Decoding MUST also accept the camelCase keys (`occurredAt`, `agentId`, `sessionId`, `argumentsJSON`, `undoneAt`, `undoneBy`, `undoOf`) it encoded with before.
- **entry-empty-reason**: An empty `reason` MUST be stored as nil. Today's `AgentHost.reason(in:)` already returns nil for an empty or missing `reason` string.
- **entry-reason-display**: A nil `reason` MUST be shown by consumers as "(no reason given)". The log stores nil, not that text.

### The log

- **log-type**: `ActivityLog` MUST be a `final class` and `Sendable`, constructed with `init(database: BoundedDatabase)`, using the database the host is handed.
- **log-table**: Entries MUST be persisted in the table `agent_activity`.
- **log-migration**: The table `agent_activity` MUST be created by migration `agents-v2`, which also creates `agent_permission_sets`. The migration identifier MUST start with `agents-`, as the `agents-v1` identifiers do, so it sits beside the owner's own migrator without colliding.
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
- **record-skip-blocked**: A refused or denied call MUST NOT be recorded.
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

## Appearance

Not applicable — this is a persistent log and its undo operation, not a visual component.

## States

Not applicable — this is a persistent log and its undo operation, not a visual component. The only runtime state is per entry: not undone (`undoneAt` nil) and undone (`undoneAt` and `undoneBy` set). It moves one way, through `markUndone`, and never back.

## Accessibility

Not applicable — this is a persistent log and its undo operation, not a visual component.

## Conformance Test Vectors

The source is a stub with no tests beside it; every vector below is derived from the design section 1.3, not from an existing test. Derived test names are suggestions for the port.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| activity-log-001 | record-mutating-success, record-from-agent, record-fields | An agent turn runs a mutating tool with arguments containing `"reason":"tidy"`; the tool returns `changed: true`, summary "Archived 3" and an inverse | One entry is stored with actor `agent`, agentId the agent id, reason `tidy`, summary "Archived 3", the inverse, the session id; `entries(limit: -1, agentId: nil, sessionId: nil)` returns it |
| activity-log-002 | record-from-external | The gated external path runs a mutating tool for caller "cli" with `changed: true` | One entry with actor `external` and agentId "cli" |
| activity-log-003 | record-from-user | A host's user path calls `activityLog.record` with an entry of actor `user` | `entry(id)` returns it with actor `user` |
| activity-log-004 | record-skip-read | A read tool (not mutating) runs and succeeds | `entries` is unchanged |
| activity-log-005 | record-skip-blocked | A mutating tool call is refused by `never`, and another is denied | `entries` is unchanged after both |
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
| activity-log-024 | log-migration, durability | A database migrated with `agents-v1` only, then opened by the host | `agent_activity` and `agent_permission_sets` exist after `agents-v2`; an entry recorded before restart is returned after it |
| activity-log-025 | entry-reason-display | An entry with nil `reason` | The consumer shows "(no reason given)"; the stored value stays nil |

## Edge Cases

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

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| database | `BoundedDatabase` | none, required | The host's database, passed to `ActivityLog.init(database:)`; roosterd passes its `events.sqlite` |
| undoTools | `[any AgentTool]` | none | `AgentHost` `init` parameter: tools only undo may run, never offered to a model or over MCP |
| limit | Int | caller's | `entries(limit:)`; `-1` returns all |
| agentId | String? | nil | `entries` filter |
| sessionId | UUID? | nil | `entries` filter |
| before, keepingAtMost | Date, Int | none | `prune` arguments; see the open question on `log-prune-schedule` |

## Deep Linking

Not applicable: the log has no URL surface; the routes that expose it are specified in the handlers recipe.

## Localization

The reason shown for a nil `reason` ("(no reason given)") and the undo reason prefix `Undo: ` are hardcoded English strings. The source has no localization layer; consumers own display.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (hardcoded) | (no reason given) | Shown by consumers for a nil `reason` |
| none (hardcoded) | Undo: <original summary> | The reason stored on an undo entry |

## Accessibility Options

Not applicable — this is a persistent log and its undo operation, not a visual component, so it responds to no display options.

## Feature Flags

Not applicable: the design defines no flag that enables or disables the log or undo.

## Analytics

Not applicable: the design records no analytics events; the log is the audit record, not telemetry.

## Privacy

- **Data collected**: each entry stores `argumentsJSON` verbatim (which may contain user content such as notice text), the `reason`, the `summary` and the inverse's arguments.
- **Storage**: the table `agent_activity` in the host's database (roosterd: `events.sqlite`), unencrypted by the log.
- **Transmission**: the log itself transmits nothing; entries leave the process only through the `GET activity` route and `agent.event` push, specified elsewhere.
- **Retention**: until `prune` deletes them; see the open question on `log-prune-schedule`.

## Logging

Not applicable: neither the design nor the stub makes a logging call; the log is a persisted record, not a diagnostic log.

## Platform Notes

- **SwiftUI**: Swift is the source platform. The log is in `Agents/Agent/ActivityLog.swift`; `ActivityEntry` stays in `Agents/Agent/AgentDefinition.swift`; the `agents-v2` migration belongs in the migrator of `Agents/Agent/AgentStore.swift`, beside `agents-v1`. A SwiftUI list over `entries` would show the "(no reason given)" text and an Undo button per not-undone entry with an inverse.
- **Compose**: a Kotlin port uses a Room entity and DAO for `agent_activity`, a `Flow` or suspend query for `entries`, and a single `UPDATE ... WHERE undone_at IS NULL` returning the affected-row count for `markUndone`. Undo is a suspend function; the entry list is a `LazyColumn`. Differs from the source: Room has no `BoundedDatabase`.
- **React/Web**: a TypeScript port uses IndexedDB or SQLite (better-sqlite3 on a server) with a transaction around the null-check-and-set in `markUndone`; entries are plain JSON objects with optional fields. Single-threaded JavaScript removes the concurrency concern, but not the need for the conditional write when the store is shared.
- **AppKit / UIKit**: the source runs on macOS. An AppKit view would use an `NSTableView` or SwiftUI `List` hosted in AppKit over `entries`; UIKit would use `UITableView` with the same data. Neither changes the log contract.
- **WinUI 3**: implement the log as a class over `Microsoft.Data.Sqlite` with an `UPDATE ... WHERE undone_at IS NULL` and `ExecuteNonQueryAsync` returning the affected row count for `markUndone` (a `bool` of count > 0), store the record as columns plus JSON text via `System.Text.Json`, `Guid` for ids, `DateTimeOffset` for times, and expose `entries` as `Task<IReadOnlyList<ActivityEntry>>`. Undo is an `async Task<UndoResult>` that throws a typed `ActivityException` hierarchy for `notFound`, `alreadyUndone`, `notInvertible`, `conflict` and `targetNotFound`, mapping tool exceptions through an `IClassifiedToolError` interface. A `ListView` bound to an `ObservableCollection<ActivityEntry>` with `INotifyPropertyChanged` on `UndoneAt` shows the entries; the log class is thread-safe through SQLite's serialised writes rather than Swift's `Sendable`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Agent/ActivityLog.swift` | unverified |

## Design Decisions

**Decision**: `markUndone` succeeds only when `undoneAt` is null and is atomic, rather than the host checking `undoneAt` first and writing after.
**Rationale**: a check-then-write could let two concurrent undos both run the inverse's effect on one entry; the atomic conditional write gives exactly one winner. The design states "atomic; it succeeds only when `undoneAt` is null."
**Approved**: pending

**Decision**: undo runs the inverse without the permission gate.
**Rationale**: the design states "undo is the user's action"; gating it would let a `never` permission trap a user who wants to reverse a change.
**Approved**: pending

**Decision**: `undoTools` are separate from `tools` and are never offered to a model, over MCP or in `GET /agent/tools`.
**Rationale**: an inverse may need a tool (for example one that restores a deleted notice) that no model should be able to call; only undo runs it.
**Approved**: pending

**Decision**: only mutating, successful runs that reported `changed == true` are recorded.
**Rationale**: the design says this "rules out double entries and no-op entries"; a run that changed nothing has nothing to undo.
**Approved**: pending

**Decision**: an empty reason is stored as nil and the display text "(no reason given)" is a consumer concern.
**Rationale**: storing the display text would put English into the data; nil keeps the record neutral.
**Approved**: pending

**Decision**: an undo is itself an entry with its own inverse, `undoOf` and reason `Undo: <original summary>`, and the original is marked undone only after the undo entry exists.
**Rationale**: the log then explains every change including reversals, and `undoneBy` can point at a real entry; the order means a failed inverse leaves the original undoable.
**Approved**: pending

**Decision**: this is a recipes-first spec; the source is a stub and the test vectors come from the design, not from existing tests.
**Rationale**: the repository writes the recipe before the code, so the design section 1.3 is the source of truth until the code lands, after which the recipe and the code must be checked against each other.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | best-practices |
| [adc.check.reliability.data-integrity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/d773e5db-bb22-5da8-a6f1-953c35a3798d) | partial | reliability |
| [adc.check.privacy-and-data.data-retention-policy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0c9cc813-244a-5dc1-8914-fd4710bb4943) | partial | privacy-and-data |

The log keeps persistence, entry shape and undo bookkeeping in one class and leaves gating, tool execution and routes to the host, tool and handler recipes, so separation of concerns passes. Unit-test coverage is partial because the source is a stub with no tests; the vectors above are the tests a port and the first implementation are expected to write. Data integrity is partial: the atomic `markUndone` is specified, but the ordering after a failed record is the open question on `undo-failure-ordering`. Data retention is partial: `prune` exists in the design, but its policy is the open question on `log-prune-schedule`.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2026-12-06 | Mike Fullerton | an undo whose inverse changed nothing is still recorded |
