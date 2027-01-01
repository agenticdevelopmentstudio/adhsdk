---
id: 11f7a665-60e9-42df-853c-fe4de3af0fd8
title: "Markdown Store"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The local relational-database mirror and outbox for the content.markdown resource family — schema, sync projection, document lifecycle, local versions and change-feed logging, taxonomy, and timestamp normalization."
platforms:
  - swift
  - macos
  - ios
tags:
  - markdown
  - sqlite
  - sync
  - offline
  - taxonomy
  - persistence
depends-on:
  - d3a0b65f-92c0-43c1-b04c-77638eb72044
related: []
references:
  - packages/apple/AgenticDeveloperHubSDK/Markdown/MarkdownSchema.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Markdown/MarkdownProjection.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Markdown/MarkdownStore.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Markdown/MarkdownTaxonomy.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Markdown/MarkdownTimestamp.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Markdown/MarkdownRemoteWriter.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Markdown/MarkdownDocument.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/SyncGRDB/GRDBSyncStore.swift (adhsdk)
approved-by: ""
approved-date: ""
---

# Markdown Store

## Overview

This is the local persistence and outbound-sync layer for the `content.markdown`
resource family. Six responsibilities divide the work: a schema definition owns the
database's structure and migrations; a projection translates pulled rows into and out
of that schema as a sync-mirror projection; a store owns document creation, update,
lifecycle (publish/unpublish/finalize/definalize/delete), and a dedicated outbox
queue; a taxonomy extension adds categories, category edges, and keywords on top of
the store, and the store conforms to the note-taxonomy interface — the synchronous
category calls a notes window makes, declared beside it so a storage that keeps its
categories elsewhere can answer them too; a timestamp component is the one place a column becomes a date and back;
and a remote-writer contract declares — without yet implementing — the interface a
host uses to actually send a queued operation to adh.

The store owns one local database holding `markdown` rows plus three marker tables
(`notes`, `docs`, `papers`) and a taxonomy of
`categories`/`category_edges`/`category_items`/`keywords`/`keyword_items`. Local
writes land synchronously in the database and enqueue a row in the local-only
`_markdown_outbox` table; the queue drain later sends each queued operation through a
caller-supplied remote-writer contract in strict `seq` order. Remote pulls arrive
through a generic sync-mirror-projection engine via the projection component, the
only place adh's rows are translated into this schema's columns; `content.markdown`,
`content.notes`, `content.docs`, and `content.papers` are pull-only, while taxonomy
resources ride the same generic push path documents deliberately do not.

Each document row also carries a local-only `local_version`, bumped by every local
write and every applied pull and logged to the sync store's change feed, which a
writer may quote as an expected version to have a stale write refused. The store can
open its own database or share one a host already owns.

## Behavioral Requirements

### Schema & Migration

- **table-set**: The schema MUST define exactly the named tables (`markdown`,
  `notes`, `docs`, `papers`, `categories`, `category_edges`, `category_items`,
  `keywords`, `keyword_items`), and the projection's resource list MUST derive from
  that same table list rather than a hand-copied one, so the sync engine's resource
  set cannot drift from the schema.
- **marker-table-shape**: `notes`, `docs`, and `papers` MUST share one generated
  shape: a `UNIQUE(ecosystem_id, id)` constraint plus a partial unique index scoped
  to `markdown_id` where `deleted_at IS NULL`, so a document may hold at most one
  live marker row of each kind.
- **document-column-checks**: The `markdown` table MUST enforce `visibility IN
  ('private','public')`, `stage IN ('draft','final')`, `owner_kind IN
  ('customer','organization')`, and `is_deleted IN (0,1)` as CHECK constraints, so an
  invalid enum value is a write-time SQL failure rather than a value the reader must
  tolerate.
- **author-route-uniqueness**: The `markdown` table MUST enforce a partial unique
  index over customer and `public_route` scoped to non-null, non-deleted rows, so two
  live documents from the same customer can never publish the same route.
- **adh-source-uniqueness**: The `markdown` table MUST enforce a partial unique
  expression index on the `adh_source` key extracted from `frontmatter`, so a
  document already linked to one adh id cannot be duplicated under a second local
  row.
- **self-edge-refusal**: `category_edges` MUST enforce a CHECK constraint refusing
  `parent_id` to equal `child_id`, so a category cannot become its own parent
  independent of any application-level cycle check.
- **keyword-label-uniqueness**: `keywords` MUST enforce a unique constraint over
  customer, ecosystem, and label together, so a label is unique per author within one
  ecosystem.
- **migration-sequence**: The schema's migrator MUST apply its eight migrations,
  `markdown-v1` through `markdown-v8-outbox-parked`, in order, and the migration step
  MUST turn on foreign-key enforcement before migrating, so enforcement is active
  before any migrated row is written.
- **frontmatter-owner-backfill**: The `markdown-v3-frontmatter-owner` migration MUST
  claim the `pinned` frontmatter key for every document that already carries it on
  disk, so a database upgraded from an earlier version does not silently show
  `pinned` as unowned.
- **title-claim-release**: The `markdown-v4-release-title-claims` migration MUST
  delete every stale `title` claim, leaving an upgraded database with no `title`
  claim outstanding.
- **local-version-column**: The `markdown-v7-local-version` migration MUST add a
  local-only integer `local_version` column to `markdown`, setting every existing
  row to 1 (a row at 0 would look like one never written); a host that only
  prepares the schema without the migrator MUST get the same column, because the
  document table's definition is frozen at its first shape.
- **outbox-shape-frozen**: The `_markdown_outbox` table's original shape MUST stay
  frozen; ordering was added by a separate `seq` column in
  `markdown-v2-outbox-order` and in-flight tracking by a separate `claimed_at` column
  in `markdown-v5-outbox-claim`, and parking by separate nullable `parked_at` and
  `park_reason` columns in `markdown-v8-outbox-parked` (every existing row migrates
  unparked), rather than by altering the original columns.

### Timestamp Normalization

- **single-formatter-pair**: Every column-to-date conversion in this component MUST
  go through one shared writer/reader pair rather than an ad hoc formatter, because
  two formatters that disagree by a fractional second or a `Z` produce rows that
  sort against each other in the wrong order under an `updated_at` ordering.
- **millisecond-write-precision**: The timestamp writer MUST write with millisecond
  precision and an explicit `Z`, so two edits inside the same second still order
  correctly against each other.
- **postgres-form-repair**: The timestamp reader MUST fall back to a repair pass
  when the strict ISO-8601 formatters fail, turning a Postgres wire form — a space
  separator, a two-digit offset, a fraction of any length — into the shape the
  writer itself produces.
- **missing-offset-is-utc**: The repair pass MUST read a timestamp with no zone as
  UTC rather than the local time zone, matching every other value already in these
  columns.
- **formatter-thread-safety**: Access to the shared timestamp writer/reader's
  underlying formatting state MUST be serialized through one exclusive lock (or
  equivalent), since the platform's date-formatter type publishes no thread-safety
  guarantee and the store's read path runs against a pool of concurrent readers.

### Sync Projection

- **pull-only-family**: `content.markdown`, `content.notes`, `content.docs`, and
  `content.papers` MUST be registered as pull-only resources, so a local edit to a
  document or its marker reaches adh only through the store's own outbox, never
  through the generic sync-push path.
- **remote-id-remapping**: Upsert MUST resolve an incoming row's id, and, for marker
  rows, its `markdown_id` foreign key, through the local remote-id table before
  writing, so a row adh identifies by its own minted id lands on the local row
  created before that id was known.
- **partial-patch-delete-guard**: Upsert MUST reject a partial patch whose delete
  columns disagree with the row already on disk; a patch naming only one of the two
  delete columns leaves the other alone rather than being treated as a disagreement.
- **delete-state-normalization**: On a full-row `content.markdown` pull, upsert MUST
  derive one delete fact from both delete columns — a non-null tombstone timestamp
  wins over a falsy boolean flag — and the row is hidden under either signal.
- **truthy-parsing**: The truthy-parsing step MUST treat the database's own truthy
  text spellings, case-insensitively, as true in addition to numeric ones, so a
  text-typed delete flag is recognized the same as a numeric one.
- **frontmatter-claim-release**: Upsert MUST release only the frontmatter claims
  whose incoming value actually differs from what is stored, never a blanket
  release, so a pull that merely echoes back the app's own last write does not
  disown a key the app still owns.
- **number-range-clamping**: The column-encoding step MUST clamp an incoming JSON
  number to a 64-bit signed integer range and store an out-of-range number as a
  lossy floating-point value rather than trapping, since every JSON number decodes
  as a floating-point value.
- **frontmatter-json-guard**: The column-encoding step MUST store a non-JSON
  `frontmatter` value by wrapping it as a JSON string literal rather than dropping
  it or erroring, because the JSON-extract expression index on that column would
  raise a malformed-JSON error on read and wedge the sync cursor permanently if the
  column ever held non-JSON text.
- **unencodable-value-throws**: The column-encoding step MUST throw for an array or
  object value it cannot encode to JSON text rather than binding a null value.
- **orphan-purge-refusal**: The truncate operation MUST refuse to purge
  `content.markdown`, `content.categories`, or `content.keywords` while a dependent
  resource still holds rows and is not itself included in the same purge.
- **required-column-defaults**: Every required-with-no-default column MUST always be
  bound on upsert — a throwaway value on a partial patch that never lands on an
  existing row, or the real value on a full-row pull — so a column with no schema
  default can never be omitted from the write.
- **local-version-never-travels**: `local_version` MUST be a known column of
  `content.markdown` yet MUST never be read from or written to the wire; a pulled
  upsert or tombstone of a `content.markdown` row that changed it MUST instead bump
  its `local_version` by one and append the change (upsert or delete, with the new
  version) to the sync store's change log inside the pull's transaction, so a pull
  reaches every app watching the feed.
- **unchanged-pull-is-silent**: A pulled upsert counts as a change only when it
  inserts the row or alters one of the columns that are what the document says —
  `content`, `is_deleted`, `visibility`, `stage`, `public_route` — named as a list of
  what counts, so a column added later is bookkeeping until someone decides
  otherwise. A pull that differs only in other columns — sync bookkeeping and
  stamps, `current_version`, `created_at`, `frontmatter` (adh's serialization of
  what the content already carries), `content_hash`, `size_bytes`, the author pair:
  the echo of this store's own push, or a re-sync of an unchanged row — MUST neither
  bump `local_version` nor append to the change log, so a writer holding the version is not made stale by
  its own write coming back. A pulled tombstone counts only when the row was not
  already deleted.
- **schema-drift-guard**: The projection's hand-maintained per-resource column lists
  MUST match the live schema's column info at runtime, so the two cannot silently
  drift apart.

### Document Lifecycle & Outbox

- **tenancy-ids-required**: The store's initializer MUST take a customer id and an
  ecosystem id with no defaults, since an empty string is a value the schema can
  store, not an absence the store should silently substitute.
- **shared-database-init**: The store MUST offer a second initializer over a
  database and sync store the host already owns and shares with other stores,
  taking the same required tenancy ids; it MUST run the markdown migrations on that
  database and MUST NOT prepare the sync store, which the host prepared for every
  family at once. A sync store built on a different database instance MUST be
  refused with a sync-store-database-mismatch error before any migration runs,
  since every document write logs to the sync store's change feed on the markdown
  connection.
- **local-version-bumped-by-every-write**: Every local document write — create,
  update, mutate, publish/unpublish/finalize/definalize, and delete of a live
  document — MUST, in the same transaction, set or bump the row's `local_version`
  (a create starts it at 1) and log the change to the sync store's change log
  under `content.markdown` with that version; the log is pruned and change
  observers fire only once the transaction commits, never on a rollback.
- **writes-return-version**: Creating a document MUST return the document with its
  new version, and updating and mutating a document MUST return the new
  `local_version`, so a writer can quote it as the expected version of its next
  write without reading the row again.
- **expected-version-check**: Updating, mutating, and deleting a document MUST
  accept an optional expected version; when given, a stored `local_version` that
  differs MUST refuse the write with a stale-version error carrying the current
  version, and nothing is written. When omitted, the write is unconditional.
  Deleting a document already gone MUST still succeed whatever version is quoted.
- **document-carries-version**: Every document read MUST carry the row's
  `local_version` as the document's version, distinct from the server's own
  current version.
- **document-by-marker**: The store MUST offer a single-document read scoped to a
  marker, answering a live document by id only when it carries a live marker row of
  that kind, so a caller that lists documents by marker (a notes list) never gets a
  document of another kind back from a fetch by id.
- **db-path-shared-token**: The default database path MUST resolve under one
  token-named directory rather than a name derived from the token's display form, so
  this store and any other consumer of the same token agree on one database file and
  its write-ahead-log state.
- **create-enqueues-payload**: Creating a document MUST, in one write transaction,
  insert the row, add each requested marker row, and enqueue a create operation
  whose payload carries content and marker flags only — category, tags, and title
  are never included, since taxonomy rides its own outbox mutations and title is
  server-derived.
- **list-skips-unreadable-rows**: The document-list read path MUST skip and log a
  row whose timestamp cannot be parsed rather than throwing, on the stated reasoning
  that throwing on a list would remove every other row from the screen; the
  single-document read path MUST throw for the same condition when fetching one row
  by id.
- **update-refuses-authored-drift**: Updating a document MUST throw, naming the
  field and the correct method, if the row being written disagrees with the stored
  visibility, stage, or public route.
- **update-payload-is-content-only**: The shared update path MUST enqueue an update
  operation whose payload carries only content — the server-derived title is never
  part of an outgoing payload.
- **publish-invariant**: Publishing a document MUST refuse an empty route and
  otherwise set visibility and route together in the same update — both halves of
  the invariant move together.
- **delete-is-idempotent**: Deleting a document MUST treat a missing id as success
  rather than throwing not-found — the one lifecycle method where idempotency
  outranks fail-fast, since a retried drain or pull can legitimately call delete on
  a document already gone.
- **delete-tombstones-both-flags**: Deleting a document MUST set both delete columns
  together on the document and on every one of its marker rows.
- **delete-drops-undelivered-create**: Deleting a document MUST drop a still-
  unclaimed or parked pending create/delete pair entirely rather than enqueuing a
  delete, since adh never learned of a document whose create has not yet drained,
  and a parked create is one adh refused for good and minted nothing for.
- **delete-keeps-claimed-create**: Deleting a document whose pending create is
  claimed and not parked MUST keep that create and queue a delete behind it, since a claimed create
  may have reached adh; its resend is the only way the remote id comes back, and the
  delete needs that id to address the document.
- **outbox-order-is-sequence**: The pending-operations read MUST order by the
  dedicated sequence column rather than a creation timestamp, which ties within a
  millisecond, or the operation id, whose sort order is effectively random.
- **outbox-column-corruption-signal**: The pending-operations read MUST throw a
  typed error rather than defaulting a value for an unreadable intent, payload, or
  timestamp column, since the store is the sole writer of these columns and an
  unreadable value can only mean on-disk corruption.
- **opposing-intents-cancel**: The enqueue path MUST cancel a still-pending opposing
  operation outright rather than merging it in place — exactly one operation per
  pair survives — correct only because sends are idempotent and the newest
  instruction always drains last.
- **update-folds-into-pending-create**: The enqueue path MUST fold a queued update
  into a still-unclaimed pending create for the same document rather than adding a
  second operation.
- **drain-reads-remote-id-live**: The queue drain MUST re-read a document's remote
  id immediately before sending each operation rather than trusting a batch
  snapshot, since an update queued behind its own create may only acquire that id
  partway through the drain.
- **drain-preserves-order-on-failure**: The queue drain MUST stop rather than skip
  ahead when the writer throws any error other than a permanent refusal, leaving the
  failing operation queued, so strict sequence order is preserved across retries.
- **drain-skips-removed-op**: The queue drain MUST NOT send an operation that was
  removed from the queue after its batch snapshot was read (a create/delete pair a
  delete dropped); claiming it reports that the row is gone and the drain moves on,
  since sending it would mint a document upstream that nothing will ever delete.
- **refused-op-is-parked**: When the writer reports a permanent refusal (adh
  answered a 4xx other than 408 or 429), the queue drain MUST park that operation —
  stamping when and keeping the writer's reason, its body and its claim — hold back
  every later operation for the same document, and go on with other documents. The
  document row is never touched, so nothing the user wrote is lost.
- **parked-op-holds-its-document**: The pending-operations read MUST leave out a
  parked operation and every operation for its document with a later sequence, so a
  later drain neither resends a refused operation nor sends past it.
- **parked-op-leaves-explicitly**: The store MUST list parked operations, oldest
  first, with their reason and park time, and a parked operation MUST leave the
  park only by being retried (unparked; the next drain resends the same body under
  the same operation id, then what waited behind it), discarded (the row is
  dropped — with every other operation for the document when it is a create, since
  each would address an id adh never minted — and the document is left alone), or
  cleared by deleting its document. Retry and discard MUST leave an operation that
  is not parked alone.
- **claim-is-never-released**: The queue drain MUST claim an operation immediately
  before first handing it to the writer and MUST NOT release that claim, not when the
  send throws and not when a later drain begins; only the acknowledgment that deletes
  the row ends it. A send that threw, or a pass killed mid-send, may still have
  reached adh, and the resend carries the same Idempotency-Key (the operation id),
  which adh refuses for 24 hours if the body differs. A released claim would let the
  next edit fold a new body into the operation and wedge the queue behind it.
- **sent-operation-is-frozen**: The enqueue path MUST NOT merge into or fold into a
  claimed operation; a new edit for the same document is queued behind it as an
  operation of its own, so a resend is byte-for-byte the operation first sent.
  Cancelling a claimed operation by its opposing intent stays allowed: the cancel
  changes no body, and the opposing operation drains after it.
- **drain-mutual-exclusion**: one drain at a time is a caller precondition; the
  store does not enforce it (no lock or other exclusion mechanism). Two concurrent
  calls on one store would each read their own snapshot of pending operations and
  send the same operation to adh twice (harmless under its Idempotency-Key, but the
  second acknowledgment races the first).

### Taxonomy

- **cycle-refusal**: Adding a category edge MUST refuse an edge that would close a
  cycle, walking downward from the child through a recursive descendant query
  scoped to the ecosystem before inserting.
- **revive-on-conflict**: Adding a category edge, the shared item-assignment path
  backing both category and keyword assignment, and creating a keyword MUST revive a
  tombstoned row on conflict rather than leaving a second, permanently hidden
  duplicate.
- **no-phantom-mutation-on-existing-live-row**: The same revive-on-conflict update
  MUST be a no-op against a row that is already live, so re-adding an edge,
  assignment, or keyword that already exists stages no mutation into the taxonomy's
  own outbox.
- **duplicate-label-refusal**: Creating a keyword MUST throw a duplicate error only
  when the label is held by a still-live keyword — a tombstoned duplicate is revived
  instead of refused.
- **assignment-requires-live-document-and-owner**: The item-assignment path MUST
  throw not-found for a missing or already-deleted document, or a missing category
  or keyword owner, before staging an assignment.
- **category-delete-cascades-edges-and-items-not-documents**: Deleting a category
  MUST tombstone the category row itself plus every edge naming it and every item
  filing a document under it, while leaving the documents themselves untouched.
- **unassign-and-remove-edge-are-idempotent**: Unassigning a category and removing a
  category edge MUST be no-ops — stage nothing, throw nothing — when the assignment
  or edge is already gone.
- **note-count-is-direct-not-transitive**: Category note counts MUST count only
  direct membership, never transitively through child categories, matching a
  folder-badge count's own direct-membership semantics.
- **create-category-with-chosen-id**: Creating a category MUST accept an id the
  caller chose, store and stage the category under that id lowercased, and return it
  under that id; the form that takes no id MUST mint a lowercased unique id and go
  through the same path, so both forms insert the row and stage its outbox upsert
  the same way. A client that shows a new category before the daemon answers mints
  the id itself, so both sides name the category the same way.
- **note-taxonomy-conformance**: The store MUST conform to the note-taxonomy
  interface — listing categories, category edges, per-category note counts, the
  "All Notes" count for a marker, the documents in a category and the categories of
  a document; creating, renaming and deleting a category; adding a category edge;
  and assigning and unassigning a category — with its existing taxonomy methods and
  no adapter. Every call in that interface MUST be synchronous, because a notes
  window calls it on the main thread while it builds menus and rows; a storage that
  keeps its categories remotely conforms by answering from a local copy it keeps
  current. The interface MUST name every parameter the store's methods take, and
  supply the shorter forms a notes window calls (create by name, and the rest
  without a sort order or timestamp) as defaults built on them.
- **taxonomy-rides-generic-outbox**: Category and keyword mutations MUST stage their
  pushable fields onto the generic sync outbox in the same transaction as the local
  write, unlike document mutations, which use the dedicated markdown outbox instead
  — taxonomy and documents push through two different queues by design.

## Appearance

Not applicable — this is a local relational-database persistence and sync-outbox
layer, not a visual component.

## States

Not applicable — this is a local relational-database persistence and sync-outbox
layer, not a visual component.

## Accessibility

Not applicable — this is a local relational-database persistence and sync-outbox
layer, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| markdown-core-001 | delete-tombstones-both-flags | The delete operation invoked on a live document | Both delete columns set on the document row and every marker row |
| markdown-core-002 | update-refuses-authored-drift | The update operation called with visibility changed from the stored row | Throws the dedicated-intent error naming the visibility field |
| markdown-core-003 | publish-invariant | The publish operation called with an empty route | Throws the inconsistent-publication error |
| markdown-core-004 | outbox-order-is-sequence | Operations enqueued out of creation order but in sequence order | The pending-operations read returns them in sequence order |
| markdown-core-005 | opposing-intents-cancel | The publish operation followed by the unpublish operation before the queue drains | Exactly one operation remains queued |
| markdown-core-006 | cycle-refusal | Adding a category edge where the proposed parent is already a descendant of the proposed child | Throws the category-cycle error; a diamond shape is still allowed |
| markdown-core-007 | revive-on-conflict | Creating a keyword for a label whose only holder is tombstoned | The tombstoned row is revived, not duplicated |
| markdown-core-008 | number-range-clamping | A pulled JSON number outside the 64-bit signed integer range | The value is stored as a lossy floating-point value rather than trapping |
| markdown-core-009 | unencodable-value-throws | A pulled array or object value bound for a scalar column | Throws rather than binding a null value |
| markdown-core-010 | postgres-form-repair | The timestamp reader given a database wire-form timestamp with a space separator and a two-digit offset | Parses to the same instant the writer would produce for the ISO-8601 spelling |
| markdown-core-011 | local-version-column | Migrate a database holding `markdown` rows written before `markdown-v7-local-version` | Every existing row reads back with `local_version` 1 |
| markdown-core-012 | local-version-bumped-by-every-write, document-carries-version | Create a document, then update it once | The created document has version 1; after the update it reads back with version 2, and the change log holds two `content.markdown` upsert entries with versions 1 and 2 |
| markdown-core-013 | expected-version-check | Update a document at version 2 quoting expected version 1 | Throws the stale-version error carrying current version 2; the stored content is unchanged |
| markdown-core-014 | expected-version-check, delete-is-idempotent | Delete a document that is already gone, quoting any expected version | Succeeds without throwing |
| markdown-core-015 | shared-database-init | Construct the store over a host-owned database and an already-prepared sync store | The markdown tables exist and the sync store is not prepared again |
| markdown-core-016 | unchanged-pull-is-silent | Pull a row, then pull it again with the same content and only a newer sync version and `updated_at` | The document stays at version 1 and the change log holds one entry for it |
| markdown-core-017 | local-version-never-travels, unchanged-pull-is-silent | Pull a row, then pull it again with different content | The document reads back at version 2 and the change log holds entries with versions 1 and 2 |
| markdown-core-018 | writes-return-version | Create a document, update it quoting version 1, then mutate it quoting version 2 | The update returns 2, the mutate returns 3, and the document reads back at version 3 |
| markdown-core-019 | claim-is-never-released, sent-operation-is-frozen | Create a document, drain it into a writer that throws, then update the document | Two operations queued, create then update; the create keeps its operation id and its original body |
| markdown-core-020 | claim-is-never-released | Create a document, drain into a writer that throws, then drain into a writer that accepts | The accepting writer receives the same operation id and body the failing one did; the queue is empty |
| markdown-core-021 | delete-keeps-claimed-create | Create a document, drain into a writer that throws, delete the document, then drain into a writer that mints remote id R | The writer receives create (no remote id) then delete addressed to R |
| markdown-core-022 | delete-drops-undelivered-create | Create a document and delete it before any drain | Nothing is queued |
| markdown-core-023 | create-category-with-chosen-id, taxonomy-rides-generic-outbox | Create a category under the caller's id `ABC-123` | The returned category's id is `abc-123`, the category list holds exactly `abc-123`, and the generic outbox holds one `content.categories` op for row `abc-123` |
| markdown-core-024 | note-taxonomy-conformance | Hand the store to a consumer typed as the note-taxonomy interface, then create a category by name and assign it to a live document through that interface | The category is listed by the store and the document's categories include it |
| markdown-core-025 | refused-op-is-parked | Create documents A and B, drain into a writer that refuses A permanently | The writer receives A then B; A's create is listed as parked with the writer's reason and body; nothing is pending; A's content still reads back |
| markdown-core-026 | parked-op-holds-its-document | Park A's create, update A, drain again | Nothing is sent; nothing is pending; one op is parked |
| markdown-core-027 | delete-drops-undelivered-create, parked-op-leaves-explicitly | Park A's create, then delete A | No parked op and nothing pending |
| markdown-core-028 | parked-op-leaves-explicitly | Park A's create, update A, retry the parked op, drain into a writer that mints R | The writer receives the create with its original op id and body, then the update addressed to R |
| markdown-core-029 | parked-op-leaves-explicitly | Park A's create and discard it | Nothing parked or pending; A's content still reads back |
| markdown-core-030 | drain-skips-removed-op | Drain two documents; while the first is in flight, delete the second (never sent) | The second is never sent and nothing is pending |
| markdown-core-031 | shared-database-init | Construct the store over a database and a sync store built on another database | Throws the sync-store-database-mismatch error and creates no markdown table |
| markdown-core-032 | unchanged-pull-is-silent | Pull a row, then pull it again with the same content but a new `current_version`, `created_at`, `frontmatter`, `content_hash` and author | The document stays at version 1 and the change log holds one entry for it |
| markdown-core-033 | document-by-marker | Create a document with only the doc marker, then read it by id scoped to the note marker | Nothing is returned |
## Edge Cases

- The document-list read path and the single-document read path deliberately
  disagree on how an unreadable timestamp is handled — the list skips and logs the
  row, the single fetch throws — so a caller reading the same corrupt row through
  the two paths sees different behavior by design.
- Reading a document from a raw row reads the tombstone-timestamp column through a
  lenient conversion that becomes empty on an unparseable value, unlike the required
  `created_at`/`updated_at` columns, which throw; every code path that reaches this
  conversion already filters to rows the write-time dual-flag invariant keeps
  non-tombstoned, so the lenient path has no reachable corrupt input in this
  component as given.
- The merge-then-write update path's merge closure may call back into the store
  without deadlocking, because the underlying database is reentrant, but a nested
  write's changes are silently overwritten by the enclosing whole-row write that
  follows it — this is documented as a hazard for the caller to avoid, not a defect
  in the method.
- The remote-writer contract has no implementation among these six responsibilities;
  nothing implements it yet, since this component holds no adh credentials to send
  with.
- Calling the delete operation twice for the same id, or once after the row has
  already been purged by the truncate operation, succeeds both times rather than
  throwing on the second call.
- Purging `notes`, `docs`, or `papers` alone succeeds when each has no rows; purging
  `content.markdown` alone while any marker table still has rows is refused
  regardless of whether that table is empty of *unrelated* rows.
- A delete of a document that is already tombstoned neither checks the expected
  version nor bumps `local_version` nor logs a change: only a live document's delete
  is versioned and logged.
- A pulled row whose `local_version` update touches no row (the row did not land)
  appends nothing to the change log.
- A pull that moves only `updated_at` or the server's version id (another device
  touched the row without changing its text, or this store's own push echoed back)
  is silent: the document keeps its `local_version`, and no feed entry appears.
- A send that throws (a timeout or dropped connection) may still have reached adh.
  The operation stays queued and claimed, and the next drain resends it unchanged
  under the same Idempotency-Key, so adh replays its first answer instead of
  refusing a different body.
- The process dies between the send and the acknowledgment. The claim survives the
  restart, so an edit made afterwards queues behind the sent operation rather than
  folding into it.
- adh refuses an operation for good (for example a 422). The operation is parked,
  not resent, and every later operation for that document waits behind it while
  other documents keep draining; an edit made meanwhile queues behind the parked
  operation rather than folding into it, because the parked operation stays claimed.
- A document whose create was parked is deleted. adh never minted it, so the create
  and everything queued behind it drop and no delete is queued.
- A document is deleted while its create is claimed but unacknowledged. The create
  stays queued ahead of the delete, so the delete addresses the id adh minted rather
  than leaving the document upstream.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `customerID` | string | none — required | Tenant-scoping value bound into every row; the store never substitutes a default, since an empty string is a value, not an absence. |
| `ecosystemID` | string | none — required | Same as `customerID`, scoping every row within one ecosystem. |
| `path` | file path (string) | resolves under one token-named directory by default | Overridable per store initialization; the default keeps this store and any other consumer of the same token on one database file and its write-ahead-log state. |
| `token` | string | caller-supplied | Selects the token-named directory the default path resolves under. |

## Deep Linking

Not applicable: this component defines no URL scheme of its own; the `public_route`
value on a document names a path on adh's public web surface once published, not a
path this app opens.

## Localization

Not applicable: no user-facing string originates in this component — every error
surface is a typed error case for the caller to interpret and present, not display
text, and none carries a localizable description.

## Accessibility Options

Not applicable: Reduce Motion, Increase Contrast, and Differentiate Without Color are
rendering-time display options; this component has no rendering path for them to
affect.

## Feature Flags

Not applicable: no flag lookup appears anywhere in this component's implementation.

## Analytics

Not applicable: no analytics or event-tracking call appears anywhere in this
component's implementation; the only instrumentation present is the log call
documented under Logging.

## Privacy

- **Data collected**: Every row is scoped by a required customer id and ecosystem
  id, plus the document's own content and frontmatter text, which is arbitrary
  user-authored Markdown, not just metadata.
- **Storage**: Local only, in one database file under a per-token home directory;
  nothing in this component encrypts the file at rest.
- **Transmission**: None from within this component today — the remote-writer
  contract has no concrete implementation here, per its own documentation stating
  nothing implements it yet because this component holds no adh credentials;
  outbound activity is limited to maintaining the local outbox queue, never a
  network call this component makes itself.
- **Retention**: A deleted document is retained as a tombstoned row, not physically
  removed; only the truncate operation and the identity-state purge physically
  delete rows, and the latter is scoped to identity-tracking tables, never document
  content.

## Logging

Subsystem: the app's bundle identifier, or an empty/unset value when none is
configured | Category: the store's logging category name

| Event | Level | Message |
|-------|-------|---------|
| A listed document row has an unreadable timestamp | error | Names the marker table and the underlying parse error, both marked public for the system log |

The store's logger is spelled out directly through the platform's own logging type
rather than a shared logging protocol, because this target does not link the
framework that protocol lives in.

## Platform Notes

- **SwiftUI**: Not a view; a SwiftUI screen observes this store through an
  observable wrapper around it, never by subclassing it or reaching into the
  underlying database directly.
- **Compose**: The Kotlin equivalent would pair a Room- or SQLDelight-backed store
  with the same schema shape, exposed to Compose through a view-model and observable
  state, not observed directly.
- **React/Web**: The web equivalent has no local SQL database; the nearest analog is
  an IndexedDB-backed store with the same pull-only/outbox split, exposed to React
  through a hook, not a component prop.
- **AppKit / UIKit**: this is the source, though neither framework is actually
  linked — the implementation is seven plain Foundation files (`MarkdownSchema.swift`,
  `MarkdownProjection.swift`, `MarkdownStore.swift`, `MarkdownTaxonomy.swift`,
  `NoteTaxonomy.swift`, `MarkdownTimestamp.swift`, `MarkdownRemoteWriter.swift`) backed by a local SQLite
  database accessed through GRDB (`BoundedDatabase`), so an AppKit or UIKit
  controller holds a reference and observes it through the same wrapper any other
  consumer uses, never a delegate protocol specific to this component.

  `MarkdownSchema.tables` is the single array `MarkdownProjection.resources`/
  `syncResources` derive from (**table-set**); `markerTable(_:)` generates the
  shared shape for `notes`/`docs`/`papers` (**marker-table-shape**);
  `MarkdownSchema.migrator()` builds the `DatabaseMigrator` and `migrate(_:)` turns
  on foreign-key enforcement before running it (**migration-sequence**); the SQLite
  `PRAGMA table_info` statement is the live-schema introspection the projection's
  hand-maintained column lists are cross-checked against at runtime
  (**schema-drift-guard**).

  `MarkdownTimestamp.string`/`.date` are the one writer/reader pair every
  column-to-date conversion goes through (**single-formatter-pair**,
  **millisecond-write-precision**, **postgres-form-repair**); the pair is backed by
  two `nonisolated(unsafe)` `ISO8601DateFormatter` statics whose thread-safety is
  serialized through one lock, because `ISO8601DateFormatter` itself publishes no
  thread-safety guarantee and `MarkdownStore`'s read path runs on a pool of
  concurrent readers (**formatter-thread-safety**).

  `MarkdownProjection.upsert` implements remote-id remapping, the partial-patch
  delete guard, delete-state normalization, and every column-encoding rule above;
  `isTruthy` implements the truthy-parsing rule; `truncate` implements the
  orphan-purge refusal.

  `MarkdownStore.init` takes the required tenancy ids, and
  `init(database:syncStore:customerID:ecosystemID:)` opens a host-owned database
  (**shared-database-init**); `updateDocument`, `mutateDocument` and
  `deleteDocument` take `expectedVersion` and throw
  `MarkdownStoreError.staleVersion(current:)` (**expected-version-check**), and every
  write logs through `GRDBSyncStore.logChange`, while a pull appends through the
  static `GRDBSyncStore.appendChange` (**local-version-bumped-by-every-write**,
  **local-version-never-travels**); `MarkdownProjection.upsert` fingerprints the row's
  `documentColumns` before and after the write and logs only when the
  fingerprint changed, and `markDeleted` only when the row was live
  (**unchanged-pull-is-silent**); `updateDocument` and `mutateDocument` are
  `@discardableResult` and return the new `local_version` (**writes-return-version**);
  `createDocument`,
  `updateDocument`, `publishDocument`/`unpublishDocument`, and `deleteDocument`
  implement the lifecycle methods above; `drainRemoteQueue` implements the queue
  drain, sending each operation through a caller-supplied `MarkdownRemoteWriter`;
  a writer throws `MarkdownRemoteRefusal(reason:)` for a permanent refusal, which
  the drain catches and parks (**refused-op-is-parked**); `parkedRemoteOps()`
  returns `[MarkdownParkedRemoteOp]` (`remoteOp`, `reason`, `parkedAt`), and
  `retryParkedRemoteOp(opID:)` and `discardParkedRemoteOp(opID:)` take an op out of
  the park (**parked-op-leaves-explicitly**); the private `claim(opID:)` returns
  whether the row still exists (**drain-skips-removed-op**);
  `document(id:marker:)` is the marker-scoped single read (**document-by-marker**);
  the shared-database initializer compares `syncStore.database` by identity and
  throws `MarkdownStoreError.syncStoreDatabaseMismatch`;
  `mutateDocument` is the reentrant merge-then-write update path called out in Edge
  Cases. `drainRemoteQueue`'s own doc comment states the one-drain-at-a-time
  precondition; nothing in `MarkdownStore` enforces it with an actor, lock, or
  semaphore (**drain-mutual-exclusion**).

  `MarkdownTaxonomy` extends `MarkdownStore` with `addCategoryEdge`,
  `removeCategoryEdge`, `createKeyword`, the shared item-assignment path, and
  `deleteCategory`; `categoryNoteCounts`' direct-not-transitive counting rule is
  explicitly modeled on Apple Notes' own folder-badge semantics — a precedent from a
  first-party Apple app, not a general database convention.
  `createCategory(id:name:description:color:icon:sortOrder:now:)` is the one body
  that inserts the row and stages its upsert, lowercasing the id; the id-minting
  `createCategory(name:…)` calls it with `UUID().uuidString.lowercased()`
  (**create-category-with-chosen-id**).

  `NoteTaxonomy.swift` declares `public protocol NoteTaxonomy: AnyObject, Sendable`,
  whose requirements spell out every parameter of `MarkdownStore`'s own methods, so
  `extension MarkdownStore: NoteTaxonomy {}` is the whole conformance; a protocol
  extension supplies `createCategory(name:)`, `renameCategory(_:to:)`,
  `deleteCategory(_:)`, `addCategoryEdge(parent:child:)`,
  `assignCategory(_:toDocument:)` and `unassignCategory(_:fromDocument:)`, each
  passing `0` and `Date()` for the rest. The notes feature reaches it as
  `any NoteTaxonomy` through `NoteTaxonomyProviding.taxonomy`
  (**note-taxonomy-conformance**).

  `defaultPath(inHome:token:)` resolves the default database path. Logging goes
  through `MarkdownStore.logger`, a plain `os.Logger` (Apple's unified-logging type)
  rather than a shared logging protocol, because this target does not link the
  framework that protocol lives in; its subsystem is the app's bundle identifier or
  the Swift literal `nil` when none is set, and its category is the literal string
  `"MarkdownStore"`. Error surfaces are typed Swift `enum`s, none conforming to
  `LocalizedError`. `document(from: Row)`, `documents(marker:)`, and `document(id:)`
  are the two read paths that disagree on unreadable-timestamp handling in Edge
  Cases.
- **WinUI 3**: A Windows port would replace the GRDB-backed database with a
  `Microsoft.Data.Sqlite`-backed store, replace the remote-writer contract's `send`
  method with `HttpClient` calls encoding payloads through `System.Text.Json`,
  replace the per-token home directory with a folder under
  `Windows.Storage.ApplicationData`, run the drain as a `Task`, and expose document
  lists to XAML through an `ObservableCollection` with `INotifyPropertyChanged`
  rather than this store's plain array return values.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Markdown/` | confirmed (2.0.0) |

## Design Decisions

**Decision**: Keep the revive-on-conflict update's guard clause — reviving only a row whose delete column is set — so that re-adding an edge, assignment, or keyword that is already live changes no columns, rather than letting the upsert unconditionally rewrite the updated-at and ordering columns on every call.
**Rationale**: An unconditional update would stage a mutation into the taxonomy outbox on every idempotent re-add, since staging follows the count of rows the database engine reports as actually changed; the guard makes "already exists and live" distinguishable from "actually changed" at the SQL level instead of requiring a pre-read.
**Approved**: pending

**Decision**: Add a local-only `local_version` per document as the concurrency token and the change-feed version, rather than reusing the server's `current_version`.
**Rationale**: The server's version moves only when adh accepts a write, so it cannot order local writers against each other or against a pull; a local counter bumped by every local write and every applied pull can. It never travels, because adh has no such column.
**Approved**: pending

**Decision**: An expected version is optional on update, mutate and delete, and omitting it writes unconditionally.
**Rationale**: Existing callers (the app's own notes storage) have no token to quote and kept their last-writer-wins behavior; a daemon serving several clients quotes one and gets a stale error instead of overwriting.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

Separation of concerns holds structurally: `MarkdownSchema` owns DDL and migration, `MarkdownProjection` owns the sync-mirror translation contract, `MarkdownStore` owns document and outbox lifecycle, and `MarkdownTaxonomy` extends the store for categories and keywords rather than folding taxonomy concerns into it, and `NoteTaxonomy` declares the category calls a notes window makes without naming the store — seven files, four clear responsibilities, no circular reach between them. Unit test coverage holds: the four test files covering this component between them exercise nearly every requirement above by name, including the schema-drift self-check against the live table definitions. Explicit error handling holds: every failure surface in this component is a typed enum thrown to the caller, never a swallowed optional-try or a silently substituted default — the two real optional-try uses in the projection guard a validity check with a proper fallthrough, not a discarded failure. Idempotent operations hold for every lifecycle method examined except the one place idempotency is explicitly not wanted: `deleteDocument` treats a missing id as success by design, and the taxonomy's revive-on-conflict pattern makes re-adding an edge, assignment, or keyword a no-op. Data integrity is marked partial: the dual-flag delete-state normalization, the cycle and self-edge refusals, and the orphan-purge refusal are all real integrity guards, but `drain-mutual-exclusion` in Behavioral Requirements leaves serializing drains to the caller: two concurrent drains would send one outbox operation to adh twice, with nothing in this component to prevent it.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-11-21 | Mike Fullerton | A sent outbox op is frozen: its claim is never released, edits queue behind it, and deleting a document keeps a claimed create; drain-clears-stale-claims-first replaced by claim-is-never-released, sent-operation-is-frozen, delete-keeps-claimed-create |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to adh/hub/content/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
