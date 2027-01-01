---
id: 14ca2162-b5ec-48bb-95a0-90577e7c9810
title: "SQL Sync Store"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "SQLite-backed store implementation: JSON mirror tables, a coalescing outbox, a cursor and a conflicts audit, with optional typed mirror projections."
platforms:
  - swift
  - macos
  - ios
tags:
  - sync
  - offline
  - persistence
  - sqlite
depends-on:
  - 355a8f54-aee5-45cd-a28d-12c3b7a3085c
related:
  - 355a8f54-aee5-45cd-a28d-12c3b7a3085c
  - d3a0b65f-92c0-43c1-b04c-77638eb72044
references:
  - packages/apple/AgenticDeveloperHubSDK/SyncGRDB/GRDBSyncStore.swift
  - packages/apple/AgenticDeveloperHubSDK/SyncGRDB/SyncMirrorProjection.swift
  - packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKSyncGRDBTests/GRDBSyncStoreTests.swift
  - packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKSyncGRDBTests/SyncMirrorProjectionTests.swift
  - packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKSyncGRDBTests/ProvenanceColumnsTests.swift
approved-by: ""
approved-date: ""
---

# SQL Sync Store

## Overview

This store is a SQLite-backed implementation of the store contract driven by
the sync engine (see Sync Engine ([adhsdk.ingredient.data.sync.sync-engine](cookbook:355a8f54-aee5-45cd-a28d-12c3b7a3085c))).
It sits on a bounded, deadline-guarded write-ahead-logged connection pool and
keeps seven bookkeeping tables plus one mirror table per registered resource:

- `_sync_state` — the single-row pull cursor and the bound account.
- `_sync_resources` — the registered resource names and their schema versions.
- `_sync_outbox` — local mutations owed to the server, each `pending`, `inflight` or `quarantined`.
- `_sync_conflicts` — an append-only audit of conflicted pushes.
- `_change_log` — the local change feed, one entry per row write, capped at the newest `changeLogCapacity` entries.
- `_change_log_pruned` — how far the change feed has been pruned.
- `_sync_version_floor` — each resource's `local_version` high-water mark across resets and purges.
- one mirror table per resource — `(id, sync_version, deleted_at, data, origin, reached_accounts, local_version)` with the row's fields stored as a JSON blob in `data`.

An optional projection can claim a subset of resources and store them in typed
tables instead of the JSON mirror; every mirror-touching operation asks the
projection first and falls through to the JSON mirror for unclaimed resources.

Use it when a host needs the offline mirror and outbox to survive restarts.
Beyond the store contract it offers synchronous read helpers (`liveRows`,
`liveRow`, `registeredResources`, `status`) for a daemon or UI,
transaction-joining variants of `prepare` and `stage` for a store layered on
top of it, a local write path (`writeLocal`, `localVersion`, `localRecord`,
`acceptsLocalWrites`, `isPullOnly`), a change feed (`changes`, `changeHead`,
`changeLogFloor`, `observeCommittedChanges`), and an account guard (`signIn`,
`signOut`, `checkAccountGuard`, `discardAccountState`).

## Behavioral Requirements

### Concurrency and isolation

- **concurrency-safe-store**: The store MUST be safe to use concurrently from multiple callers; its internal state MUST NOT change after construction, and concurrent access MUST be serialized by the underlying connection pool.
- **serialized-operations**: Every store-mutating operation (`prepare`, `cursor`, `apply`, `stage`, `pendingOps`, `complete`, `resetForResync`, `registrations`, `purgeResources`, `boundAccount`, `bind(account:)`, `migrateProvenanceColumns`, `writeLocal`) MUST run through a single internal serialization point, so two such operations on the same store never execute at the same time. `signIn` and `discardAccountState` also run through it; `signOut` and `checkAccountGuard` only touch the in-memory sign-in state (the guard reads the binding on a reader connection). `writeLocal` keeps a synchronous signature: it blocks its caller until the serialization point reaches it, and MUST NOT be called from that serialization point.
- **single-transaction-operations**: Every such operation MUST perform all of its database work inside exactly one write transaction, so a failure anywhere in the operation leaves no partial effect.
- **concurrent-read-helpers**: `liveRows`, `liveRow`, `registeredResources` and `status` MUST be synchronous reads that bypass the serialization point, reading from a reader connection (or the writer connection when called during a write), so they MAY run concurrently with each other and with a mutating operation.
- **per-call-codecs**: The store MUST NOT share a JSON encoder or decoder between calls; each call that encodes or decodes builds its own, because a read may run on several pool connections at once.
- **no-cancellation**: Once an operation is queued it MUST run to completion or error; a cancellation requested after queuing MUST have no effect on it.
- **same-connection-variants**: The transaction-joining variants of `prepare` and `stage` MUST run on the caller-supplied connection without opening a transaction or going through the serialization point, so the caller's surrounding transaction commits or rolls back their effects together with its own.

### Resource names and mirror tables

- **table-name-charset**: The mirror-table-name mapping MUST raise an `unknownResource` error naming the resource when the resource is empty or contains any character outside lowercase `a`–`z`, digits `0`–`9`, underscore and period.
- **table-name-mapping**: The mirror-table-name mapping MUST return the resource with every `.` replaced by `_` (`personal.notes` → `personal_notes`).
- **table-name-chokepoint**: Every SQL statement that names a JSON mirror table MUST obtain the name through that one mapping, because SQL cannot bind identifiers and the name is interpolated into the SQL text.
- **projection-claim**: A resource MUST be routed to the projection only when a projection was supplied and its claimed-resources set contains the resource name; every other resource MUST use its JSON mirror table.

### prepare

- **prepare-bookkeeping**: `prepare` MUST create `_sync_state` (with `cursor` and `bound_account`), `_sync_resources`, `_sync_outbox`, `_sync_conflicts`, `_change_log`, `_change_log_pruned` and `_sync_version_floor` if they do not exist, and add `bound_account` to an existing `_sync_state` that lacks it.
- **prepare-projection-tables**: `prepare` MUST have the projection create its own tables on every call when a projection is supplied, even when the resource list is empty.
- **prepare-mirror-table**: For each unclaimed resource, `prepare` MUST create its mirror table if absent with columns `id TEXT PRIMARY KEY NOT NULL`, `sync_version INTEGER NOT NULL DEFAULT 0`, `deleted_at TEXT`, `data TEXT NOT NULL DEFAULT '{}'`, `origin TEXT NOT NULL DEFAULT 'local'`, `reached_accounts TEXT NOT NULL DEFAULT '[]'` and `local_version INTEGER NOT NULL DEFAULT 0`.
- **prepare-no-mirror-for-claimed**: For a resource the projection claims, `prepare` MUST NOT create a JSON mirror table.
- **prepare-register**: For each resource, `prepare` MUST insert `(resource, schemaVersion)` into `_sync_resources`, or overwrite the stored `schema_version` if the resource is already registered.
- **prepare-idempotent**: Calling `prepare` twice with the same resources MUST succeed and leave existing mirror rows intact.
- **prepare-bad-name**: `prepare` MUST raise an `unknownResource` error for an unclaimed resource whose name fails the mirror-table-name mapping, and the whole call MUST roll back.

### cursor and registrations

- **cursor-bootstrap**: `cursor` MUST create the bookkeeping tables if absent before reading, so it returns nothing on a never-prepared store instead of raising an error.
- **cursor-read**: `cursor` MUST return the `cursor` value of the `_sync_state` row with `id = 1`, or nothing when that row or value is absent.
- **registrations-bootstrap**: `registrations` MUST create the bookkeeping tables if absent, so it returns an empty map on a never-prepared store.
- **registrations-map**: `registrations` MUST return every `_sync_resources` row as `resource → schema_version`.

### apply (pulled changes)

- **apply-atomic**: `apply`, given a batch of changes and a new cursor, MUST write every change in the batch and the new cursor in one transaction; if any change fails, no change and no cursor update MUST persist.
- **apply-unknown-resource**: `apply` MUST raise an `unknownResource` error for a change whose resource is not in `_sync_resources`.
- **apply-version-strict**: `apply` MUST raise an `invalidChange` error with message "unparseable syncVersion: <value>" when a change's `syncVersion` does not parse as an integer, and MUST NOT coerce it to 0.
- **apply-upsert-mirror**: For an unclaimed resource, an upsert change MUST insert or replace the row so that `sync_version` equals the parsed version, `deleted_at` is empty, and `data` is the JSON encoding of the change's data (an empty object when the data is absent).
- **apply-delete-mirror**: For an unclaimed resource, a delete change MUST insert or update the row so that `sync_version` equals the parsed version, `deleted_at` is the current timestamp, and `data` is `'{}'`; a delete for a row never seen MUST still create the tombstone.
- **apply-upsert-projection**: For a claimed resource, an upsert change MUST call the projection's upsert operation, marking the row as a full replacement (not a partial patch), with the data (an empty object when absent).
- **apply-delete-projection**: For a claimed resource, a delete change MUST call the projection's mark-deleted operation with the parsed version.
- **apply-cursor-optional**: When a cursor is supplied, `apply` MUST store it as the `_sync_state` row `id = 1`; when no cursor is supplied, the stored cursor MUST be left unchanged.
- **apply-order**: Changes in a batch MUST be applied in array order, so a later change for the same row overwrites an earlier one.

### stage (local mutations)

- **stage-pull-only-first**: `stage` MUST raise a `pullOnlyResource` error naming the resource when the resource is in the pull-only set, before any database work and before the registration check; the same-connection variant of `stage` MUST apply the same check first.
- **stage-unknown-resource**: `stage` MUST raise an `unknownResource` error when the resource is not in `_sync_resources`.
- **stage-atomic**: The mirror write and the outbox write of one `stage` call MUST commit together or not at all.
- **stage-base-version**: `stage` MUST read the row's current `sync_version` (from the projection's stored-version lookup for a claimed resource) before writing, and use it as the base version; a row not yet stored has no base version.
- **stage-upsert-mirror**: For an unclaimed resource, an upsert MUST set `deleted_at` empty and `data` to the JSON encoding of the row's new data (see stage-mirror-patch), leaving an existing row's `sync_version` unchanged and creating a new row with `sync_version` 0.
- **stage-mirror-patch**: For an unclaimed resource, an upsert over a live row (one with `deleted_at` empty) MUST merge the patch over the stored `data`, key by key, the patch winning on a repeated key (a JSON null included), so fields absent from the patch stay in `liveRow`. Over no row or a tombstone the patch MUST be the whole `data`, a create or resurrection. This is the same merge rule as stage-coalesce-upsert, and it agrees with the projection path's partial patch.
- **stage-delete-mirror**: For an unclaimed resource, a delete MUST set `deleted_at` to the current timestamp on the existing row and MUST NOT change its `data` or `sync_version`; when the row does not exist, no mirror row MUST be created.
- **stage-upsert-projection**: For a claimed resource, an upsert MUST call the projection's upsert operation with the base version (0 when absent), the data (an empty object when absent), marking the row as a partial patch (not a full replacement).
- **stage-delete-projection**: For a claimed resource, a delete MUST call the projection's mark-deleted operation with no version.
- **stage-new-op**: When no `pending` outbox op exists for the same `(resource, rowId)`, `stage` MUST insert one with a freshly minted UUIDv7 `op_id`, the mutation's type, `base_version` equal to the base version as a decimal string (empty when absent), `payload` equal to the JSON encoding of the data (an empty object when absent), `status` `pending`, `attempts` 0, and `created_at` set to the current timestamp.
- **stage-coalesce**: When a `pending` op exists for the same `(resource, rowId)`, `stage` MUST update that op in place, keeping its `op_id` and its original `base_version`, and MUST NOT insert a second op.
- **stage-coalesce-upsert**: When coalescing an upsert, the op's type MUST become `upsert` and its `payload` MUST become the existing payload merged with the new data, the new value winning for a repeated key.
- **stage-coalesce-delete**: When coalescing a delete, the op's type MUST become `delete` and its `payload` MUST become an empty object.
- **stage-no-coalesce-inflight**: `stage` MUST NOT coalesce into an `inflight` or `quarantined` op; it MUST insert a new op with a freshly minted `op_id`.

### pendingOps

- **pending-ops-select**: `pendingOps`, given a limit, MUST return at most that many ops whose status is `pending` or `inflight`, ordered by insertion order.
- **pending-ops-mark-inflight**: `pendingOps` MUST set every returned op's status to `inflight` in the same transaction that selects them.
- **pending-ops-replay**: An op already `inflight` MUST be returned again by later `pendingOps` calls until `complete` resolves it, with the same `op_id`.
- **pending-ops-shape**: Each returned pending op MUST carry `opId`, `resource`, `rowId`, `type`, `baseVersion` from the outbox row, and `data` set to the decoded payload, or nothing when the payload is absent or decodes to an empty object.
- **pending-ops-corrupt-type**: `pendingOps` MUST raise an `invalidChange` error with message "corrupt outbox type column: <value>" when an outbox row's `type` is not `upsert` or `delete`, and the inflight marking MUST roll back.

### complete

- **complete-applied-delete**: For an applied result, `complete` MUST delete the outbox row with that `op_id`.
- **complete-applied-adopt**: For an applied result whose new version parses as an integer, `complete` MUST write that version onto the row's mirror `sync_version` (or through the projection's version setter) before deleting the outbox row, in the same transaction.
- **complete-applied-bad-version**: For an applied result whose new version is present but does not parse as an integer, `complete` MUST skip the version adoption, MUST NOT raise an error, and MUST still delete the outbox row.
- **complete-conflict-audit**: For a conflict result, `complete` MUST insert a `_sync_conflicts` row with the `op_id`, the outbox row's `resource` and `row_id` (empty when the op is not in the outbox), the result's reason, and `resolved_at` set to the current timestamp.
- **complete-conflict-delete**: For a conflict result, `complete` MUST delete the outbox row and MUST NOT change the mirror; adopting the server's row is the caller's job through `apply`.
- **complete-rejected**: For a rejected result, `complete` MUST set the op's status to `quarantined` and increment `attempts` by 1, keeping the row.
- **complete-unknown-op**: A result whose `opId` has no outbox row MUST NOT raise an error; applied and rejected results MUST change nothing, and a conflict result MUST still write an audit row.
- **complete-atomic**: All results in one `complete` call MUST commit in one transaction.

### Recovery and purge paths

- **reset-mirrors**: `resetForResync` MUST delete every row of every registered resource's mirror (through the projection's truncate operation for claimed resources) and clear the stored cursor, keeping the `_sync_state` row and its `bound_account`.
- **reset-preserves-outbox**: `resetForResync` MUST leave `_sync_outbox`, `_sync_resources` and `_sync_conflicts` untouched.
- **purge-resources-empty**: `purgeResources` given an empty list MUST return immediately without touching the database.
- **purge-resources-effect**: For each named resource, `purgeResources` MUST empty its mirror, set its `pending` and `inflight` outbox ops to `quarantined`, and delete its `_sync_resources` row.
- **purge-resources-keeps**: `purgeResources` MUST leave the cursor, already-`quarantined` ops and other resources untouched.
- **purge-resources-unregistered**: `purgeResources` MUST skip the mirror truncation of an unregistered resource silently, without raising an error.
- **identity-change-keeps-data**: Signing in or out MUST NOT delete mirror rows, outbox ops or the cursor on its own. The only operation that drops the departing account's local state is `discardAccountState(rebindingTo:)`, which a host calls explicitly; an identity change is otherwise the host's to handle by pausing the engine.
- **account-binding**: `_sync_state.bound_account` MUST record the account the mirror belongs to; `boundAccount()` MUST return it (nothing when unbound) and `bind(account:)` MUST set it. `resetForResync` MUST clear the cursor and keep the binding.
- **provenance-columns**: `migrateProvenanceColumns()` MUST add the columns `origin TEXT NOT NULL DEFAULT 'local'`, `reached_accounts TEXT NOT NULL DEFAULT '[]'` and `local_version INTEGER NOT NULL DEFAULT 0` to every generic mirror table that lacks them, and MUST be idempotent.
- **provenance-upgrade-origin**: When it adds `origin` to a table that already holds rows, every row with no `pending` or `inflight` outbox op MUST get `origin = 'remote'` (pulled before any account was bound); a row with a queued op keeps `'local'`.
- **provenance-upgrade-version**: When it adds `local_version` to a table that already holds rows, every row MUST get `local_version = 1`, so a create (expected version 0) over an existing row is refused as stale.
- **schema-on-every-entry**: Every operation that reads or writes the bookkeeping tables or the provenance columns (`cursor`, `registrations`, `apply`, `stage`, `complete`, `resetForResync`, `purgeResources`, `bind`, `signIn`, `discardAccountState`) MUST first ensure the bookkeeping schema and run the provenance upgrade, because the engine skips `prepare` when its registrations already cover the manifest.
- **origin-values**: `origin` MUST be `'local'` for a row this device wrote, `'account:<principalId>'` for a row pulled while bound to that account, and `'remote'` for a row pulled while unbound. The first `bind` of an unbound store MUST rewrite `'remote'` rows to `'account:<bound>'` with `reached_accounts` `[<bound>]`.
- **reached-after-push**: An applied push MUST add the bound account to the row's `reached_accounts` only when no other `pending` or `inflight` op is queued for the same row.
- **version-floor**: Emptying a generic mirror (`resetForResync`, `purgeResources`) MUST log a `delete` entry at `local_version + 1` for each live row and raise the resource's `_sync_version_floor` to above every version it handed out; a row inserted afterwards MUST start at that floor plus 1, so `local_version` never decreases for an id. Both operations MUST notify the change observers after commit.

### Account guard

- **sign-in**: `signIn(account:)` MUST declare the account signed in and answer how the store's binding relates to it: `bound` when the store is (or, being empty and unbound, now becomes) bound to it, `mismatch(bound:signedIn:)` when bound to another account, and `unboundWithData(signedIn:)` when unbound but holding rows or queued ops. It MUST NOT bind a store that holds data.
- **sign-out**: `signOut()` MUST declare that nobody is signed in; it changes no stored data.
- **account-guard**: Once the host has declared a sign-in state, `cursor`, `apply` and `pendingOps` MUST raise `accountMismatch(bound:signedIn:)` when nobody is signed in, when the signed-in account differs from the bound one, or when the store is unbound and holds data. A host that never declared a state MUST be unguarded. `checkAccountGuard()` MUST expose the same check to a host draining its own queue.
- **discard-account-state**: `discardAccountState(rebindingTo:)` MUST, in one transaction, delete every `_sync_outbox` row, have each projection discard its local-only state, clear the cursor and bind the store to the given account.

### Local writes, versions and the change feed

- **local-version**: Every generic mirror row MUST carry `local_version`, raised by 1 on every write to the row's data or tombstone (pulled or staged, upsert or delete); a new row starts at 1 (or one past the resource's version floor). Adopting a pushed version in `complete` and updating `reached_accounts` or `origin` MUST NOT raise it or log to `_change_log`.
- **change-log**: Every write that raises a row's `local_version` MUST append `(resource, row_id, kind, version)` to `_change_log` in the same transaction, `kind` being `upsert` or `delete` and `version` the row's new `local_version`.
- **change-log-cap**: The store MUST keep only the newest `changeLogCapacity` entries (default 100,000; positive), deleting older ones in the transaction that logs past the cap and recording the highest pruned `seq` in `_change_log_pruned`.
- **changes-read**: `changes(since:limit:)` MUST return entries with `seq > since`, oldest first, at most `limit`; empty for a non-positive limit, for `since` at or above the head and on a store that never logged. It MUST raise `changeHistoryPruned(since:floor:)` when `since` is below `changeLogFloor()`.
- **changes-resource-filter**: `changes(since:limit:resources:)` given a set of resource names MUST return only entries for those resources, filtered in the query so `limit` counts matching entries; `nil` (the default) MUST mean every resource, and an empty set MUST return nothing. The pruned-history check is unchanged by the filter.
- **change-head**: `changeHead()` MUST return the highest `seq` ever logged (at least the pruning floor), `0` when nothing was logged; `changeLogFloor()` MUST return the highest pruned `seq`, `0` before any pruning.
- **observe-committed**: `observeCommittedChanges` MUST register an observer told after every commit that may have appended to `_change_log`; the call carries no data.
- **write-local**: `writeLocal(body)` MUST run `body` in one write transaction through the serialization point and notify the observers once it commits.
- **local-queries**: `localVersion(resource:id:in:)` MUST return a row's `local_version` and whether it is a tombstone, or nothing for an id never written; `localRecord(resource:id:)` MUST return a live row's data and `local_version`. Both MUST raise `unknownResource` for an unregistered or projection-claimed resource, including on a never-prepared store.
- **write-acceptance**: `isPullOnly(resource)` MUST report membership in the pull-only set, and `acceptsLocalWrites(resource:)` MUST return true only for a registered, unclaimed, push-allowed resource, returning false (never an SQL error) on a never-prepared store.
- **truncate-batched**: Every mirror truncation MUST filter the resources against `_sync_resources` first, then hand all claimed resources to the projection's truncate operation in one call, then delete rows from each unclaimed resource's table.
- **rows-only**: Store operations MUST NOT drop a table or delete the database file; recovery only deletes rows.

### Read helpers

- **live-rows-unknown**: `liveRows` and `liveRow` MUST raise an `unknownResource` error when the resource is not in `_sync_resources`.
- **live-rows-page**: `liveRows`, given a resource, limit and offset, MUST return the non-tombstoned rows (`deleted_at` empty) ordered by `id`, skipping `offset` rows and returning at most `limit`; defaults are `limit` 100 and `offset` 0.
- **live-row-lookup**: `liveRow` MUST return the row with that `id` when it is not tombstoned, and nothing otherwise.
- **live-row-shape**: A JSON-mirror row MUST be returned as its decoded data object with an added `"id"` key set to the row's `id` column, which overrides any `"id"` key inside the data.
- **live-rows-projection**: For a claimed resource, `liveRows` and `liveRow` MUST return the projection's own row-listing and row-lookup results unchanged.
- **registered-resources**: `registeredResources` MUST return the set of resource names in `_sync_resources`.
- **status-shape**: `status` MUST return a status value with `cursor` (the stored cursor or nothing), `outboxDepth` (count of `pending` plus `inflight` ops), `quarantinedDepth` (count of `quarantined` ops) and `conflictCount` (count of all `_sync_conflicts` rows).
- **status-codable**: The status value MUST support standard structured encoding and be safe to pass across concurrent contexts, with the four fields named `cursor`, `outboxDepth`, `quarantinedDepth`, `conflictCount`.

### Persistence and durability

- **durable-state**: The cursor, registrations, mirror rows, outbox ops and conflict audit MUST persist in the database file across process restarts; the store keeps no in-memory copy of them. The declared sign-in state (`signIn`/`signOut`) is the one exception: it is held in memory only, and a new store starts undeclared.
- **crash-replay**: Ops marked `inflight` when the process dies MUST be returned again by the first `pendingOps` after restart.
- **quarantine-retained**: Quarantined ops MUST remain in `_sync_outbox`; the store offers no operation that retries or deletes one individually.
- **conflicts-retained**: `_sync_conflicts` rows MUST never be deleted by any store operation.

### Projection contract

- **projection-sendable**: A projection MUST be safe to use across concurrent contexts.
- **projection-in-caller-txn**: Every projection operation MUST work on the connection it is handed and MUST NOT open its own transaction.
- **projection-create-idempotent**: The projection's table-creation operation MUST be idempotent, because every `prepare` calls it.
- **projection-mark-deleted-nil**: The mark-deleted operation, given no version (a local delete) SHOULD leave the stored version unchanged; the contract states this as guidance, and the store relies on it so a later push can adopt the server version.
- **projection-rows-shape**: The projection's row-listing and row-lookup operations MUST return objects that include an `"id"` key, matching the JSON mirror's return shape.
- **projection-upsert-default**: A projection that does not implement the full-row/partial-patch distinction for its upsert operation MUST receive calls through a default that forwards to a simpler upsert and discards that distinction.
- **projection-purge-default**: A projection that does not implement an identity-purge operation MUST get a default that does nothing.

## Appearance

Not applicable — this is a SQL-backed sync persistence store, not a visual component.

## States

Not applicable — this is a SQL-backed sync persistence store, not a visual component.

## Accessibility

Not applicable — this is a SQL-backed sync persistence store, not a visual component.

## Conformance Test Vectors

All vectors use a fresh file-backed database and a `personal.notes` resource at schema version 1, prepared first, unless stated otherwise. Projection vectors use a projection test double that claims `test.people` and stores it in a `people` table.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| sync-grdb-001 | prepare-idempotent, prepare-mirror-table | `prepare` called twice with the notes resource | No error; `liveRows("personal.notes")` returns 0 rows |
| sync-grdb-002 | apply-atomic, apply-unknown-resource | `apply` with an upsert for personal.notes row a v1 and an upsert for unknown.table row x v2, advancing to cursor "c2" | Raises an error; `liveRows` returns 0 rows; `cursor` returns nothing |
| sync-grdb-003 | apply-version-strict | `apply` with an upsert for personal.notes row a whose syncVersion is "not-a-number", advancing to cursor "c1" | Raises an `invalidChange` error; 0 live rows |
| sync-grdb-004 | stage-atomic, stage-new-op, status-shape | `stage` an upsert for personal.notes row r1 with {title: "offline"} | 1 live row with title "offline"; `pendingOps(10)` returns 1 op with rowId r1; `status().outboxDepth` = 1 |
| sync-grdb-005 | complete-applied-delete, complete-rejected | Stage r1 and r2; `pendingOps(10)`; complete r1 applied, r2 rejected "invalid_data" | `pendingOps(10)` empty; `status().quarantinedDepth` = 1 |
| sync-grdb-006 | complete-applied-adopt, stage-base-version | Stage r1; `pendingOps`; complete applied with new version "77"; stage r1 again | Mirror `sync_version` of r1 = 77; the new op's `baseVersion` = "77" |
| sync-grdb-007 | complete-applied-bad-version | Stage r1; `pendingOps`; complete applied with new version "bogus" | Mirror `sync_version` of r1 stays 0; `pendingOps` empty |
| sync-grdb-008 | pending-ops-corrupt-type | Stage r1; set its outbox type to "bogus" directly; `pendingOps(10)` | Raises an `invalidChange` error |
| sync-grdb-009 | stage-coalesce, stage-coalesce-upsert | Apply r1 v3; stage r1 {title: "first"}; stage r1 {body: "second"} | 1 op, same `opId` as the first, `baseVersion` "3", data has title "first" and body "second" |
| sync-grdb-010 | stage-coalesce-delete | Stage r1 upsert {title: "first"}; stage r1 delete | 1 op, same `opId`, type delete, data nothing |
| sync-grdb-011 | stage-no-coalesce-inflight, pending-ops-mark-inflight | Stage r1; `pendingOps` (marks inflight); stage r1 {body: "second"}; `pendingOps` | 2 ops with distinct `opId`s, one equal to the first call's |
| sync-grdb-012 | pending-ops-select | Stage r1, r2, r3; `pendingOps(10)` | rowIds in order r1, r2, r3 |
| sync-grdb-013 | pending-ops-replay | Stage r1; `pendingOps(10)` twice | Both calls return the same `opId` list |
| sync-grdb-014 | stage-unknown-resource | `stage` an upsert for unknown.resource r1 | Raises an `unknownResource` error naming "unknown.resource" |
| sync-grdb-015 | live-rows-unknown | `liveRows("unknown.resource")`; `liveRow("unknown.resource", "r1")` | Each raises an `unknownResource` error naming "unknown.resource" |
| sync-grdb-016 | table-name-charset, table-name-mapping | Mirror-table-name mapping applied to "personal.notes; DROP TABLE _sync_state;--", "Personal.Notes", "", "personal.notes_v2" | First three raise an error; the fourth returns "personal_notes_v2" |
| sync-grdb-017 | apply-delete-mirror, reset-mirrors, reset-preserves-outbox | Apply s1 v3 at c3; apply s1 delete v4 at c4; stage "mine"; `resetForResync` | Live rows 0 before reset; after reset `cursor` returns nothing and `pendingOps` returns 1 op |
| sync-grdb-018 | account-binding | `bind(account: "A")`; apply s1 at c1; `resetForResync` | `boundAccount` = A before and after; `cursor` returns nothing after |
| sync-grdb-019 | stage-pull-only-first | Store with pull-only resources ["social.follows"], prepared; stage social.follows r1 | Raises a `pullOnlyResource` error naming "social.follows" |
| sync-grdb-020 | registrations-map, purge-resources-effect, purge-resources-keeps | Prepare a.x@1, b.y@2; apply a row each at c1; stage a.x row 1; `purgeResources(["a.x"])` | Before: registrations {a.x:1, b.y:2}. After: b.y has 1 live row; `liveRows("a.x")` raises an error; `pendingOps` empty; quarantinedDepth 1; registrations {b.y}; cursor "c1" |
| sync-grdb-021 | purge-resources-unregistered | Prepare a.x@1; apply a.x row at c1; `purgeResources(["never.prepared"])` | No error; a.x has 1 live row; registrations {a.x:1}; cursor "c1" |
| sync-grdb-022 | projection-claim, prepare-no-mirror-for-claimed | Projected store; prepare test.people and test.other | Table `people` exists; `test_people` does not; `test_other` does |
| sync-grdb-023 | apply-upsert-projection, live-rows-projection | Projected store; apply test.people p1 v7 {name: "Ada"} | `liveRow("test.people","p1")` = {id: "p1", name: "Ada"}; `people.sync_version` = 7 |
| sync-grdb-024 | apply-delete-projection | Projected store; apply p1 v1, then delete p1 v2 | `liveRow` nothing; `liveRows` empty |
| sync-grdb-025 | stage-base-version, stage-upsert-projection | Projected store; apply p1 v9 {name: "Ada"}; stage p1 {name: "Grace"} | 1 op with `baseVersion` "9"; `people.name` for p1 = "Grace" |
| sync-grdb-026 | same-connection-variants | In-memory database; inside one write transaction: the same-connection `prepare`, insert people p1, the same-connection `stage` | Commits; `liveRow("test.people","p1")?["name"]` = "Ada" |
| sync-grdb-027 | reset-mirrors, truncate-batched | Projected store; apply p1; `resetForResync` | `liveRows("test.people")` empty |
| sync-grdb-028 | live-row-shape | Unprojected store; apply test.people p1 v3 {name: "Ada"} | Table `test_people` exists, `people` does not; `liveRow` = {id: "p1", name: "Ada"} |
| sync-grdb-029 | complete-conflict-audit, complete-conflict-delete | Stage r1; `pendingOps`; complete conflict reason "stale" | `pendingOps` empty; `status().conflictCount` = 1; r1's mirror data unchanged |
| sync-grdb-030 | cursor-bootstrap, registrations-bootstrap | Never-prepared store; `cursor`; `registrations` | nothing; empty map; neither raises an error |
| sync-grdb-031 | purge-resources-empty | `purgeResources([])` on a never-prepared store | Returns without error |
| sync-grdb-032 | stage-mirror-patch | Apply f1 v3 {skill_id: "s1", path: "a.md", content: "old"}; stage f1 {content: "new"} | `liveRow` has skill_id "s1", path "a.md", content "new"; the op's data is only {content: "new"} |
| sync-grdb-033 | provenance-columns, provenance-upgrade-origin, provenance-upgrade-version | A mirror table created without `origin`, `reached_accounts`, `local_version`, holding row n1; `migrateProvenanceColumns` twice | Columns exist; n1 `origin` = "remote", `reached_accounts` = [], `local_version` = 1 |
| sync-grdb-034 | schema-on-every-entry | The old-schema database of 033 with no `prepare`; `apply` an upsert for n1 | No error; n1 `local_version` = 2; `changes(since: 0)` lists n1 |
| sync-grdb-035 | sign-in, origin-values | Never-bound store; apply n1 while unbound; `signIn("A")` | Answers `unboundWithData`; `boundAccount` nothing; after `bind("A")` n1 `origin` = "account:A", reached [A] |
| sync-grdb-036 | account-guard | `bind("A")`; stage r1; `signIn("B")`; `pendingOps(10)`; `cursor` | `signIn` answers `mismatch(A, B)`; both raise `accountMismatch(bound: A, signedIn: B)`; the op stays queued |
| sync-grdb-037 | discard-account-state | Bound to A with r1 queued; `discardAccountState(rebindingTo: "B")` | `pendingOps` empty; `boundAccount` = B; `cursor` nothing; each projection's discard called once |
| sync-grdb-038 | reached-after-push | Bound to A; stage r1; `pendingOps`; stage r1 again; complete the first op applied | r1 `reached_accounts` does not contain A |
| sync-grdb-039 | version-floor | Apply n1 twice (version 2); `resetForResync`; apply n1 | Last feed entry before the re-pull is a delete of n1 at version 3; n1 then has `local_version` 4; observers notified |
| sync-grdb-040 | change-log-cap, changes-read, change-head | Store with `changeLogCapacity` 3; apply n1–n5 | `changeHead` = 5; `changeLogFloor` = 2; `changes(since: 2)` = n3, n4, n5; `changes(since: 1)` raises `changeHistoryPruned(1, 2)` |
| sync-grdb-041 | write-local, serialized-operations | `writeLocal` staging w1 | Body runs on the store's serialization point; w1 `local_version` = 1 |
| sync-grdb-042 | local-queries, write-acceptance | Never-prepared store; `acceptsLocalWrites("personal.notes")`; `localRecord("personal.notes", "x")` | false; raises `unknownResource` |
| sync-grdb-043 | changes-resource-filter | Log entries notes n1, markdown m1, notes n2, markdown m2; `changes(since: 0, limit: 2, resources: [markdown])`; then with `resources: []` | m1, m2; then empty |
| sync-grdb-044 | stage-mirror-patch | Stage r1 {title: "first", body: "gone"}; stage r1 delete; stage r1 {title: "again"} | `liveRow` has title "again" and no body |
## Edge Cases

- **Never-prepared store**: `cursor` MUST return nothing and `registrations` MUST return an empty map (both bootstrap the schema); `status`, `registeredResources`, `liveRows` and `liveRow` MUST surface the underlying database's "no such table" error, because they read on the pool without bootstrapping.
- **Empty batch**: `apply` with an empty change list and a cursor `c` MUST store `c` with no row changes; `apply` with an empty change list and no cursor MUST change nothing.
- **Change with no data**: an upsert MUST store `'{}'` as `data`; a staged upsert with no data MUST store and enqueue an empty object.
- **Negative or oversized syncVersion**: `apply` MUST accept any string the standard integer parser accepts, including a leading `+` or `-`; a value outside the 64-bit range MUST raise an `invalidChange` error.
- **Local delete of a row never stored**: MUST create no mirror row, and MUST still enqueue a delete op with an empty `base_version`.
- **Upsert coalesced onto a pending delete**: the op MUST become an upsert with payload `{}` merged with the new data, keeping the original `op_id` and `base_version`.
- **Stage while the row's op is inflight**: a new op MUST be inserted carrying the mirror's current `sync_version`, which is still the pre-push version until `complete` adopts the server's; how the server treats that base version belongs to the server's sync backend.
- **`pendingOps` with limit 0**: MUST return no ops and mark nothing inflight.
- **Negative `pendingOps` limit**: MUST return every `pending` and `inflight` op and mark them all inflight, because a negative limit is treated as no limit; the store does not validate the limit.
- **Negative `liveRows` limit**: MUST return every live row from `offset`, for the same reason; capping the limit is documented as the caller's job (a host's listing endpoint).
- **Undecodable outbox payload or mirror data**: decoding MUST raise a decoding error out of `pendingOps`, `liveRows` or `liveRow`; `pendingOps` rolls back its inflight marking.
- **Result for an unknown opId**: applied and rejected results MUST be silent no-ops; a conflict result MUST write an audit row with an empty `resource` and `row_id`.
- **Applied result with no new version**: MUST delete the outbox row and leave `sync_version` unchanged.
- **Projected resource with an invalid name**: MUST NOT be validated by the mirror-table-name mapping, because claimed resources never name a JSON mirror table.
- **Purge of a mix of registered and unregistered resources**: MUST truncate only the registered ones, but MUST run the quarantine and deregistration statements for every named resource (no-ops for unknown ones).
- **Concurrent mutating calls**: MUST execute one at a time in submission order.
- **Concurrent read during a mutating write**: MUST see the last committed state (a consistent snapshot), never a half-applied batch.
- **Nested use from inside the caller's write**: calling the ordinary `stage` from inside the caller's own write transaction would deadlock the writer; the caller MUST use the same-connection variant there, as its documentation states.
- **Database deadline or lock timeout**: the underlying bounded database MUST eject an operation that exceeds its read or write deadline (10 s and 60 s by default) with a deadline-exceeded error, and fail a write that waits on a lock longer than its busy timeout (5 s by default); the store re-raises either error and its transaction rolls back.
- **Disk full or I/O error**: the underlying database error MUST propagate to the caller and the transaction MUST roll back.
- **`writeLocal` from the serialization point**: MUST be refused (a precondition failure), because it would wait on itself; a `writeLocal` body uses the same-connection variants instead.
- **Filtered reader**: a reader following one resource with `changes(since:limit:resources:)` still advances `since` to the last returned `seq`; entries for other resources between them are skipped, never counted against `limit`.
- **Reader behind the pruned history**: `changes(since:)` MUST raise `changeHistoryPruned`; the reader rescans the rows it follows and resumes from `changeHead()`.
- **Re-enrolling a purged resource**: its `_sync_version_floor` row MUST survive the purge, so rows written after re-enrolment start above every earlier version.
- **Cancellation**: a cancelled caller awaiting a mutating operation MUST still see the operation run to completion.
- **Offline / unreachable server**: not applicable to this component; it performs no network I/O, and offline edits accumulate in the outbox until the engine pushes them.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `database` | database handle | required | The pool (or in-memory queue) holding every table; exposed read-only |
| `pullOnlyResources` | set of strings | `[]` | Resources that `stage` refuses with a `pullOnlyResource` error |
| `projection` | optional projection | none | Typed storage for the resources it claims; absent keeps every resource in JSON mirrors |
| `projections` | list of projections | `[]` | Several projections, each claiming a disjoint set of resources |
| `changeLogCapacity` | positive integer | `100000` | Newest `_change_log` entries kept; older ones are pruned |
| `liveRows` `limit` | integer | `100` | Page size per call |
| `liveRows` `offset` | integer | `0` | Rows skipped per call |
| Database deadlines | duration | read 10 s, write 60 s | Set on the injected database, not on the store |

No environment variables or settings keys are read.

## Deep Linking

Not applicable: this store exposes no URL or route; it is called only through its host-language API.

## Localization

Not applicable to users: the store has no localized strings. Its only text is developer-facing and hardcoded English, carried in `invalidChange` error payloads ("unparseable syncVersion: <value>", "corrupt outbox type column: <value>"); a host that shows these to users must map them itself.

## Accessibility Options

Not applicable: the store has no visual surface, so no display accessibility option affects it.

## Feature Flags

Not applicable: no flag lookup appears in the sources; the nearest controls, `pullOnlyResources` and `projection`, are init parameters.

## Analytics

Not applicable: the store emits no analytics; `status` is a local snapshot for the host.

## Privacy

- **Data collected**: The store persists whatever row data the host syncs (JSON object payloads), the pull cursor, and conflict reasons; it adds nothing of its own.
- **Storage**: Everything lives unencrypted in the SQLite file at its configured path; the store applies no encryption and relies on the file's location and OS file protection.
- **Transmission**: The store performs no network I/O; outbox ops leave the device only when the caller pushes them.
- **Retention**: Mirror rows stay until a newer pull, `resetForResync` or `purgeResources` removes them, and survive an identity change (the host pauses sync instead); tombstones and quarantined ops stay indefinitely; `_sync_conflicts` rows (op id, resource, row id, reason) are never deleted. `_change_log` keeps resource names, row ids, kinds and versions (no row data) for the newest `changeLogCapacity` entries. `discardAccountState` deletes the outbox and each projection's local-only state when a host explicitly drops a departing account's data.

## Logging

Not applicable: the sources make no log call; every failure is raised to the caller, and bookkeeping is observable through `status`.

## Platform Notes

- **SwiftUI**: Source platform (`SyncGRDB/GRDBSyncStore.swift`, `SyncGRDB/SyncMirrorProjection.swift`). The store uses GRDB (`Database`, `Row`, `StatementArguments`) through `BoundedDatabase`, a private serial `DispatchQueue` bridged to async with `withCheckedThrowingContinuation`, `JSONEncoder`/`JSONDecoder` built per call, and `SyncID.uuidV7()` for op ids. A SwiftUI host reads `liveRows` or `status()` from a model refreshed on `SyncEngine` events; GRDB's `ValueObservation` on the mirror table is the natural live-update source.
- **Compose**: Start from Room or SQLDelight on the Android SQLite driver with WAL enabled (`enableWriteAheadLogging`). Run async operations on `Dispatchers.IO.limitedParallelism(1)` inside `withTransaction`/`transaction {}`; keep the table-name allow-list check because Room's `@RawQuery` and SQLDelight dynamic SQL also cannot bind identifiers. Store `data` as a `kotlinx.serialization` `JsonObject` string; port `SyncMirrorProjection` as an interface taking a `SupportSQLiteDatabase`.
- **React/Web**: Start from IndexedDB (via `idb`) or SQLite-WASM (`@sqlite.org/sqlite-wasm` with OPFS). IndexedDB replaces tables with object stores — one per resource plus `outbox`, `state`, `resources`, `conflicts` — and a single `readwrite` transaction over all touched stores gives the same atomicity; `rowid` order becomes an auto-increment key. JS is single-threaded, so the serial queue becomes a promise chain; there are no identifiers to inject with IndexedDB, but a SQLite-WASM port keeps the allow-list.
- **AppKit / UIKit**: The same Swift sources apply unchanged; the target depends only on Foundation, GRDB and the toolkit's `Database` and `Sync` modules. Place the database file under Application Support and, on iOS, set `FileProtectionType.completeUntilFirstUserAuthentication` so a background sync can open it.
- **WinUI 3**: Start from `Microsoft.Data.Sqlite` with `PRAGMA journal_mode=WAL`, one writer `SqliteConnection` plus pooled readers, and the file under `Windows.Storage.ApplicationData.Current.LocalFolder`. Serialise async operations with a `SemaphoreSlim(1, 1)` and run each inside `connection.BeginTransaction()`, exposing `Task`-returning `async` methods; the synchronous read helpers use their own reader connection. `System.Text.Json` `JsonObject`/`JsonNode` replaces `[String: JSONValue]` for `data` and payloads; `JsonSerializer.Serialize` replaces the per-call encoder (`JsonSerializerOptions` is thread-safe once frozen, so sharing one is fine in .NET). `SqliteCommand` parameters cannot bind table names either, so keep the lowercase/digit/underscore/period allow-list before interpolating. Op ids need a monotonic UUIDv7 port (`Guid.CreateVersion7()` lacks same-millisecond ordering). Cancellation differs: .NET APIs take a `CancellationToken`, and passing one would let a queued operation abort, which the source never does. A UI observing `status()` marshals updates through `DispatcherQueue.TryEnqueue` into an `INotifyPropertyChanged` view model; mirror rows for a list bind through `ObservableCollection<T>`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/SyncGRDB/` | confirmed (2.0.0) |

## Design Decisions

### Coalesce into a pending op, never an inflight one

**Decision**: A second local edit to a row with a `pending` op updates that op in place, keeping its `op_id` and original `base_version`; an `inflight` op is never modified.

**Rationale**: The `stage` doc comment (sync fix-wave item p2a) records that two ops with the same base version make the server apply the first and stale-conflict the second, silently dropping the newer edit. An inflight op may already be at the server, and its replay under the same `op_id` must carry the same content.

**Approved**: pending

### Strict parsing on pull, lenient on completion

**Decision**: An unparseable `syncVersion` in `apply` throws `invalidChange`, but an unparseable `newVersion` in `complete` is skipped silently while the outbox row is still deleted.

**Rationale**: The source comments explain that coercing to 0 would corrupt version ordering, so `apply` fails loudly; but throwing inside `complete` would roll back the outbox deletion and wedge the op on replay even though the server already applied it.

**Approved**: pending

### Inflight ops are replayed until completed

**Decision**: `pendingOps` returns `inflight` ops again on every call.

**Rationale**: The `pendingOps` doc comment states that replaying the same opIds after a crash or an unfinished round-trip is covered by the server contract's idempotency guarantee, so re-sending is safe and nothing is stranded.

**Approved**: pending

### An identity change keeps the data; the store is bound to one account

**Decision**: The store has no identity-change purge. It records the account it belongs to (`_sync_state.bound_account`), and `resetForResync` keeps both the outbox and the binding.

**Rationale**: Signing out used to destroy un-pushed work. The apps-suite design keeps it: the host pauses sync while nobody, or a different account, is signed in, and resumes from the kept cursor when the bound account returns, so no op is ever pushed under the wrong credentials and nothing is lost.

**Approved**: pending

### Registrations and the conflict audit survive every purge

**Decision**: No purge path deletes `_sync_conflicts`, and only `purgeResources` deletes registrations.

**Rationale**: The doc comments call registrations app-level rather than per-identity state (so the next identity need not re-`prepare`), and call the conflict audit a historical record never read back into a sync decision.

**Approved**: pending

### Offset pagination on the mirror

**Decision**: `liveRows` pages with `LIMIT`/`OFFSET` ordered by `id`.

**Rationale**: The `liveRows` doc comment says the mirror shadows the backend's own offset/limit REST contract because the daemon is a transparent proxy; the `O(offset)` cost is bounded by callers capping `limit` (`MirrorServer`'s `listLimit`, 200).

**Approved**: pending

### Projections see a whole purge batch at once

**Decision**: Every truncation hands all claimed resources to `truncate(resources:in:)` in one call.

**Rationale**: The `deleteMirrorRows` comment explains that a projection with foreign keys between its own tables can only tell a legal whole-family purge from an orphaning partial one by seeing the whole batch.

**Approved**: pending

### SyncMirrorProjection

**Decision**: Typed storage is opt-in per resource through a projection, and the `isFullRow:` requirement has a default.

**Rationale**: The protocol doc says the JSON mirror survives schema evolution without migrations and is the right default, while indexed or foreign-keyed local storage needs real columns; the defaults keep projections written before those requirements existed source-compatible.

**Approved**: pending

**Decision**: The JSON mirror merges a staged patch over a live row's data; over no row or a tombstone the patch is the whole row.
**Rationale**: The mirror used to replace the row wholesale, so a partial patch hid the fields it omitted until the next pull, while the outbox merged patches and the projection path treated a staged mutation as a partial patch. adh-daemon's offline write validators read identity columns (a skill file's `skill_id` and `path`) from the stored row after a content-only update, and lost them (adh-daemon review f1). Merging makes the three agree. A tombstone is not merged into, so a resurrected row does not bring back the deleted row's fields.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Reliability |
| should-emit-health-metrics ([adc.guideline.implementing.observability.logging](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0f0c1da3-1c53-417b-890d-0259d7513c65)) | passed | Reliability |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-not-store-secrets-in-plaintext ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | failed | Privacy And Data |
| must-define-retention-period ([adc.guideline.implementing.data.data-retention-and-deletion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6d8ae093-8610-468b-932a-be2fb19eb260)) | partial | Privacy And Data |

Storage is behind the `SyncStore` and `SyncMirrorProjection` protocols, and `GRDBSyncStoreTests` plus `SyncMirrorProjectionTests` cover atomicity, coalescing, replay, every purge path and projection routing. Every operation is a single transaction, inflight ops replay after a crash, `prepare` is idempotent, `BoundedDatabase` deadlines bound every call, and `status()` exposes outbox, quarantine and conflict depth. Resource names are allow-listed before they reach SQL, and every value is a bound parameter. Explicit error handling is partial because a completion for an unknown op id is silently ignored and an unparseable `newVersion` is skipped without a signal. Data integrity passes: a staged upsert merges over the JSON mirror's live row by the same rule the outbox uses (stage-mirror-patch). Encryption at rest fails because the SQLite file is written unencrypted. Data retention is partial because the conflict audit and tombstones are never pruned, even across an identity change.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-11-29 | Mike Fullerton | Staging an update merges its patch over the live mirror row instead of replacing it; a create or a write over a tombstone still replaces (review f1) |
| 1.4.0 | 2026-11-21 | Mike Fullerton | changes(since:limit:resources:) filters the feed by resource in SQL (changes-resource-filter, sync-grdb-043) |
| 1.3.0 | 2026-11-18 | Mike Fullerton | Identity change keeps data; account binding and provenance columns replace purgeForIdentityChange |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Restate stage-mirror-patch as current behavior with a test vector and pending decision. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to data/sync/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation from the Apple `SyncGRDB` sources, `GRDBSyncStoreTests` and `SyncMirrorProjectionTests` |
