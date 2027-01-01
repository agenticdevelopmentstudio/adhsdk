---
id: ec6e6ca5-8780-4ce2-8b3a-087adc50ed35
title: "Resource Data"
type: ingredient
version: 1.5.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Cross-cutting data substrate: tenant-scoped resource-list/resource-item caching, last-id/view-mode (FTD) persistence, workspace-preference caching, and workspace listing/slug-availability, built on a shared authenticated request layer."
platforms:
  - typescript
  - web
tags:
  - data
  - cache
  - tenant
  - persistence
  - workspace
  - http
depends-on:
  - 3ea9329e-5acc-4c43-b5ce-bb8c50570104
related:
  - 92720f75-89b0-484f-8c0c-403fadc40179
references:
  - packages/web/packages/data/src/client-helpers.ts (adhsdk)
  - packages/web/packages/data/src/config.ts (adhsdk)
  - packages/web/packages/data/src/ftd-storage.ts (adhsdk)
  - packages/web/packages/data/src/http.ts (adhsdk)
  - packages/web/packages/data/src/tenant.ts (adhsdk)
  - packages/web/packages/data/src/use-resource-item.ts (adhsdk)
  - packages/web/packages/data/src/use-resource-list.ts (adhsdk)
  - packages/web/packages/data/src/workspace-prefs.ts (adhsdk)
  - packages/web/packages/data/src/workspaces.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/ftd-storage.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/http.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/tenant.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/workspace-prefs.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/workspaces-changed.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/use-resource-item.test.tsx (adhsdk)
  - packages/web/packages/data/src/__tests__/use-resource-list.test.tsx (adhsdk)
  - packages/web/packages/data/src/__tests__/workspaces.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/workspace-rows.test.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/use-workspaces.test.tsx (adhsdk)
  - packages/web/packages/adh-api-types/src/data-workspace-wire.test-d.ts (adhsdk)
approved-by: ""
approved-date: ""
---

# Resource Data

## Overview

This ingredient is the app's cross-cutting data substrate: eleven
dependency-light modules that together give every per-domain feature area a
shared tenant-scoped resource cache (with public key builders and prefetches
that warm an entry before its pane mounts), persisted last-shown/view-mode state
(FTD: which id a collection last showed, and whether it renders as cards or a
list), a cached workspace-preferences round-trip, and workspace
listing (the owner-scopable list and every row, teams included) and its
change announcements. It builds directly on the shared authenticated request
layer, token/subject reading, and base64url decoding documented separately as
the Auth Client recipe (`depends-on`), and re-exports several of those
operations unchanged rather than re-implementing them. It has no visual
surface of its own: every list, detail pane, and workspace switcher in the
app is a consumer of this contract, not part of it.

## Behavioral Requirements

- **percent-encodes-uri-components**: The shared URI-component encoding
  helper MUST behave like standard percent-encoding of a URI component (for
  example, encoding a space as `%20`).
- **compact-drops-undefined-preserves-null**: The object-compacting helper,
  given an object, MUST return a new object containing every key whose value
  is not absent, and MUST preserve any key whose value is explicitly `null`.
- **compact-non-mutating**: The object-compacting helper MUST NOT mutate its
  input object.
- **narrow-fallback**: The allowed-value narrowing helper, given a value, a
  set of allowed values, and a fallback, MUST return the value when it is
  among the allowed values, and MUST return the fallback otherwise.
- **scope-by-owner-filters**: The owner-scoping filter, given a list of
  rows, an owner id, and an owner-extracting function, MUST return exactly
  the rows for which the extracted owner matches the given owner id.
- **sort-by-text-non-mutating**: The text-sorting helper, given a list of
  rows and a field name, MUST return a new array ordered by that field using
  locale-aware comparison, and MUST NOT mutate the input array.
- **workspace-query-encodes**: The workspace query-string builder, given a
  workspace slug, MUST return the query string `?workspace=<percent-encoded
  slug>` when a non-empty workspace is supplied, and MUST return an empty
  string when it is absent or empty.
- **data-config-default**: The data-configuration reader MUST return the
  shipped default storage-key prefix (see Configuration) before any
  configuration has been set; a host namespaces its stored keys by
  configuring the prefix, so no key name in this component is fixed to one
  product.
- **configure-data-merges**: The data-configuration setter, given a partial
  configuration, MUST shallow-merge it onto the current configuration,
  leaving any field it omits unchanged.
- **ftd-key-shape**: Every FTD storage key MUST be built as
  `<prefix>:ftd:<basePath>:<name>`, where `<prefix>` is the configured
  storage-key prefix.
- **read-last-id-null-safe**: Reading the last-shown id for a collection
  MUST return the stored id, and MUST return no value when nothing is stored
  or when reading storage fails.
- **write-last-id-swallow**: Writing the last-shown id MUST swallow any
  failure raised while writing storage.
- **clear-last-id-swallow**: Clearing the last-shown id MUST remove the
  stored id and MUST swallow any failure raised while doing so.
- **read-view-mode-safe-without-storage**: Reading the view mode MUST return
  `'cards'` when no persisted-storage environment is available yet.
- **read-view-mode-validates**: Reading the view mode MUST return the stored
  value only when it is exactly `'list'` or `'cards'`, and MUST return
  `'cards'` for any other stored value, including absence or a reading
  error.
- **write-view-mode-swallow**: Writing the view mode MUST swallow any
  failure raised while writing storage.
- **http-re-exports-auth**: This module MUST re-export, unchanged, the
  shared authenticated-request operations, error-message extraction,
  token/subject reading, and base64url-decoding operations documented by the
  Auth Client recipe — their contract is documented there, not restated
  here.
- **http-status-duck-typed**: The status-code extractor, given an error,
  MUST return its numeric status property when the error carries one, and
  MUST return no value otherwise, without ever checking the error's specific
  class.
- **client-refusal-shape**: The client-refusal error constructor, given a
  message and an optional status (default 400), MUST return an error whose
  message is that message and whose status is that status.
- **is-not-found-derivation**: The not-found predicate MUST return true
  exactly when the status-code extractor reports 404.
- **is-conflict-derivation**: The conflict predicate MUST return true
  exactly when the status-code extractor reports 409.
- **is-forbidden-derivation**: The forbidden predicate MUST return true
  exactly when the status-code extractor reports 403.
- **is-service-unavailable-derivation**: The service-unavailable predicate
  MUST return true exactly when the status-code extractor reports 503.
- **err-msg-fallback**: The error-message-with-fallback helper, given an
  error and a fallback string, MUST return a message derived from the error
  when one can be extracted, and MUST return the fallback otherwise.
- **rethrow-conflict-friendly**: The friendly-conflict rethrow helper, given
  an error and a friendly message, MUST raise a new error with the friendly
  message when the original error's message matches an "already exists"
  pattern (case-insensitive), and MUST rethrow the original error unchanged
  otherwise.
- **decode-jwt-claims-shape**: The token-claims decoder, given a token
  string, MUST split it on `.` and return no value unless the result has
  exactly 3 parts with a non-empty second part; otherwise it MUST return the
  base64url-JSON decoding of that second part.
- **decode-jwt-claims-null-safe**: The token-claims decoder MUST return no
  value when the base64url-JSON decoding of the payload segment fails —
  handled entirely by that decoding operation's own no-value-on-any-failure
  contract (see the Auth Client recipe), not re-implemented here.
- **tenant-id-priority**: The tenant-id derivation, given decoded token
  claims, MUST return, in order, the ecosystem id, else the tenant id, else
  the project id, else no value, and MUST return no value when the token
  itself is absent.
- **use-tenant-id-memoized**: The tenant-id read state MUST read the current
  access token once per render and MUST memoize the derived tenant id on the
  token's own identity.
- **use-tenant-id-session-hint**: During a server render, where storage never
  holds an access token, the tenant-id read state MUST return the `tenantId`
  of the session hint (`SessionHintContext`, exported from `tenant.ts`) that
  a workspace server seed provides above it, and no value when there is no
  hint. In the browser it MUST NOT use the hint: with no stored token it
  returns no value, so a hint left from a session that has since signed out
  never keys a read. When a token is stored, the token's tenant MUST win over
  the hint. The hint names the session cookie's tenant and subject, never the
  token.
- **tenant-claims-shared-decode**: The token-claims decoder and the tenant-id
  derivation MUST delegate to the Auth Client's server-safe claim readers
  (`jwtClaims`, `tokenTenantId`), so a server reading the session cookie and
  the browser reading storage derive the same tenant from the same token.
  The tenant-id derivation reads only a non-empty string claim, so an empty
  or non-string `ecosystem_id` falls through to `tenant_id`. The token-claims
  decoder MUST keep its string-typed return (`ecosystem_id`, `tenant_id`,
  `project_id`, each an optional string), so a consumer reading
  `.ecosystem_id` as a string still compiles.
- **hooks-bind-render-client**: The resource-item read state, the
  resource-item writer, the resource-item prefetch and the resource-list read
  state MUST take their cache client from the query cache's consumer accessor
  (`useToolkitQueryClient`), so during a server render they read the
  render's client, the one a server seed writes, and in the browser the
  toolkit singleton.
- **resource-item-key-shape**: The resource-item cache-key builder, given a
  tenant id, a cache key, and an item id, MUST return the ordered tuple
  `('resource-item', tenantId, cacheKey, id)`. It is public, and the read
  state, writer, and prefetches build their keys through it, so a writer
  outside the read state (a seed, a warmer) cannot build a key that drifts
  from the one the read state reads.
- **revalidate-resource-items-delegates**: The resource-item cache
  invalidation operation, given a match predicate, MUST invalidate every
  resource-item cache entry whose key the predicate accepts.
- **resource-item-cache-key-includes-tenant**: The resource-item read
  state's cache key MUST be the resource-item cache key built from the cache
  key, item id (or an empty id when absent), and the tenant id derived from
  the tenant-id read state.
- **resource-item-enabled-gate**: The resource-item read state MUST NOT
  invoke its load operation when the item id is absent — the read is gated
  off entirely in that case.
- **resource-item-error-reporting-gated**: When the underlying read fails,
  the resource-item read state MUST report the failure (naming the
  resource-item feature, the load step, and the cache key) when error
  reporting is enabled (the default), and MUST rethrow the failure
  regardless of that setting.
- **resource-item-no-retry**: The resource-item read state MUST NOT
  automatically retry a failed read.
- **resource-item-cache-retention**: The resource-item read state's cache
  entries MUST be retained for the configured resource cache-retention
  period (30 minutes) after their last observer goes away.
- **resource-item-placeholder-data**: The resource-item read state MUST use
  a caller-supplied seed value, when given, only as a placeholder shown
  while the real read is pending — never treated as though it were already
  the settled answer.
- **resource-item-is-settled-sticky**: The returned settled indicator MUST
  become true the first time the read settles a real answer for the current
  item id (not a placeholder, not pending, not in flight), and MUST remain
  true for that same id afterward even during a background refresh; it MUST
  reset to unsettled only when the item id itself changes.
- **resource-item-is-missing-derivation**: The returned missing indicator
  MUST equal the not-found predicate applied to the read's error.
- **resource-item-error-message-fallback**: The returned error message MUST
  be absent when there is no error, MUST be the error's own message when it
  carries one, and MUST be the literal string `'Failed to load.'` otherwise.
- **resource-item-reload-null-id-behavior**: The returned reload operation
  MUST re-run the read unconditionally, whether or not there is an item id:
  its documentation says it is a no-op when there is no id, but the
  implementation does not guard on the id, so the underlying load call is
  invoked with the absent id (asserted by a type cast, not checked at
  runtime). A caller MUST NOT call reload when it has no item id.
- **resource-item-writer-write-or-evict**: The resource-item cache writer's
  returned function MUST write the given value into the cache when it is
  not null, and MUST evict the cache entry (never writing a null
  placeholder) when the given value is null.
- **resource-item-prefetch-never-throws**: The resource-item prefetch
  operation's returned function MUST never raise.
- **resource-item-prefetch-no-retry**: The prefetch MUST issue its
  underlying read with no automatic retry.
- **resource-item-prefetch-cleanup-conditional**: After the prefetch
  settles, its cleanup MUST remove the cache entry only if the entry's state
  is still an error at that time and no mounted read state observes the
  entry, and MUST leave the entry alone if a concurrent successful read has
  since replaced it or a read state observes it (the failure may be that
  read state's own joined read, and it shows the error itself).
- **resource-list-key-shape**: The resource-list cache-key builder, given a
  tenant id and a cache key, MUST return the ordered tuple `('resource-list',
  tenantId, cacheKey)`. It is public, and the read state and the list
  prefetch build their keys through it.
- **prefetch-resource-list-key**: The resource-list prefetch operation, given
  a cache client, a tenant id, a cache key, and a load operation, MUST read
  into the resource-list cache key built from that tenant id and cache key —
  the entry the resource-list read state for that cache key reads.
- **prefetch-resource-item-key**: The resource-item prefetch operation, given
  a cache client, a tenant id, a cache key, an item id, and a load operation,
  MUST invoke the load operation with that item id and read into the
  resource-item cache key built from that tenant id, cache key, and item id.
- **prefetch-skips-fresh**: Both prefetch operations, and the resource-item
  prefetch's returned function, MUST NOT invoke the load operation when the
  entry already holds data younger than the cache client's default staleness
  period (5 minutes, the same period the read states use), and MUST join a
  read of the same key already in flight rather than start a second one.
- **prefetch-hooks-options**: Both prefetch operations MUST read with no
  automatic retry and MUST retain the entry for the resource cache-retention
  period (30 minutes), the options the read states use.
- **prefetch-never-rejects-cleanup**: Both prefetch operations MUST resolve,
  never reject, once the read has settled, and MUST apply the same
  conditional cleanup as the resource-item prefetch (remove the entry only
  if it is still in error and nothing observes it), so a failed guess
  leaves nothing for a mounting read state to show as an error, and never
  removes the entry a mounted read state is showing.
- **workspace-feature-path**: The warm context MUST carry an optional route
  root, the path under which the host mounts the workspace's feature panes,
  and the workspace feature-path operation, given a warm context and a
  feature segment, MUST answer `<route root>/<segment>`, the route root
  defaulting to `/<workspace slug>` when the context names none. Every warmer
  whose pane keys its first read by its mount path MUST build that key with
  this operation.
- **first-read-query-shape**: The package MUST export a named first-read query
  definition type, a query key paired with a load operation answering the
  data, so a feature's exported query factory names its key and data type as
  its return type instead of leaving them inferred.
- **revalidate-resources-delegates**: The resource-list cache invalidation
  operation, given a match predicate, MUST invalidate every resource-list
  cache entry whose key the predicate accepts.
- **resource-list-error-reporting-gated**: When the underlying read fails,
  the resource-list read state MUST report the failure (naming the
  resource-list feature, the load step, and the cache key) when error
  reporting is enabled (the default), and MUST rethrow the failure
  regardless of that setting.
- **resource-list-no-retry**: The resource-list read state MUST NOT
  automatically retry a failed read.
- **resource-list-cache-retention**: The resource-list read state's cache
  entries MUST be retained for the configured resource cache-retention
  period (30 minutes) after their last observer goes away.
- **resource-list-reload-identity-guard**: The resource-list read state's
  refresh behavior MUST cancel the in-flight request and re-fetch only when
  the caller's load-function identity has changed AND the cache
  key/tenant have stayed the same.
- **resource-list-reload-rethrows**: The returned reload operation MUST
  trigger a refresh and MUST rethrow whatever error that refresh resolves
  with.
- **resource-list-set-items-writes-through**: The returned setItems
  operation MUST write the given rows directly into the cache.
- **resource-list-is-fetching-derivation**: The returned loading indicator
  MUST be true whenever the read is either actively fetching or still
  pending its first result.
- **resource-list-error-status-derivation**: The returned error status MUST
  be the status-code extractor's result for the read's error, or absent when
  there is none.
- **resource-list-error-message-fallback**: The returned error message MUST
  be absent when there is no error, MUST be the error's own message when it
  carries one, and MUST be the literal string `'Failed to load.'` otherwise.
- **make-entity-delete-handler-sequence**: The entity-delete handler
  factory's returned handler MUST, in order: await the delete operation for
  the given id; when the last-shown id for the base path equals that id,
  clear the last-shown id; navigate to the base path's `all` view without
  scrolling; then trigger a reload, swallowing any error the reload raises.
- **make-entity-delete-handler-del-not-caught**: A failure from the delete
  operation itself MUST NOT be caught by this handler — only the subsequent
  reload's failure is swallowed.
- **workspace-prefs-cache-key**: The cached workspace slug MUST be stored
  under the key `<prefix>:home:workspace`.
- **cached-workspace-owner**: Caching a workspace slug MUST record, beside
  the slug, the token subject of the signed-in user it was written for, and
  MUST write nothing when nobody is signed in. Reading the cached workspace
  MUST answer the slug only when the recorded subject is the signed-in
  user's current token subject, and MUST answer the empty result otherwise:
  nobody signed in, a different user, or an entry in the earlier bare-slug
  format, which records no owner. Hosts trust this answer before any
  workspace list has loaded (the hub's early shell draws the saved
  workspace's frame from it), so a previous user's entry on a shared browser
  must never answer.
- **read-cached-workspace-safe-without-storage**: Reading the cached
  workspace MUST return a safe empty result (no raised failure) both when no
  persisted-storage environment is available and when reading storage fails.
- **write-cached-workspace-swallow**: Caching a workspace slug MUST swallow
  any failure raised while writing storage.
- **workspace-prefs-get-unwraps**: The workspace-preferences read operation
  MUST issue a GET request to `/api/v1/account` with the
  `workspace_prefs` include, unwrap the response's `workspace_prefs.prefs`
  field, and MUST default to an empty object when the account carries none.
- **workspace-prefs-put-full-replace**: The workspace-preferences write
  operation MUST issue a POST request to `/api/v1/account` with the
  full preferences object under `workspace_prefs`, replacing the stored
  preferences rather than merging into them.
- **workspace-prefs-cache-identity**: The workspace-preferences module MUST
  export the preference row's identity in the shared item cache — cache key
  `workspace-prefs`, item id `me` — and a loader that reads the row through
  the workspace-preferences read operation, from a module with no
  UI-framework dependency, so every reader and writer of the row (a read
  state, a non-React seed) builds one resource-item key.
- **workspace-list-cache-key-constant**: The workspace-list cache key MUST
  be the constant `('workspaces')`.
- **workspace-rows-cache-key-constant**: The workspace-rows cache key (the
  entry every-row readers share, holding the all-rows operation's result)
  MUST be the constant `('workspace-rows')`: its own key, never the
  workspace-list key and never a prefix of it, because the two entries hold
  differently shaped rows and a sweep of one must never silently reach the
  other.
- **notify-workspaces-changed-dual-invalidate**: The
  workspace-list-changed announcement operation MUST invalidate the
  workspace-list cache entry and the workspace-rows cache entry directly,
  AND MUST invalidate, via the resource-list cache invalidation operation,
  every resource-list cache entry whose cache key is `'workspaces'`.
- **notify-workspaces-changed-swallows**: Both direct cache invalidations
  the workspace-list-changed announcement performs MUST swallow any failure
  they produce.
- **notify-workspaces-changed-dispatches-event**: The
  workspace-list-changed announcement operation MUST broadcast an event
  named by the workspaces-changed event name (see Configuration for its
  shipped default), after its direct invalidations, and MUST be a no-op when
  no environment capable of receiving it is available.
- **notify-workspaces-changed-marks-own-event**: The announcement operation
  MUST record each event it broadcasts as sent by this copy of the module,
  without keeping the event alive once nothing else holds it.
- **on-workspaces-changed-subscribe**: The workspace-list-changed
  subscription operation, given a listener, MUST subscribe it to that event
  and MUST return an unsubscribe function; both MUST be no-ops when no
  environment capable of delivering the event is available.
- **on-workspaces-changed-elsewhere-skips-own**: The package-internal
  subscription for announcements made elsewhere, given a listener, MUST NOT
  call it for an event this copy of the module broadcast (its direct
  invalidations already covered this copy's caches, and a second
  invalidation cancels the refetch in flight and starts another request),
  MUST call it for a workspaces-changed event anyone else broadcast (a host
  bundling its own copy of the package), and MUST return an unsubscribe
  function; both MUST be no-ops when no environment capable of delivering
  the event is available. A host's own cache uses the plain subscription,
  never this one.
- **check-workspace-slug-available**: The workspace-slug availability
  check, given a slug, MUST issue a GET request to
  `/api/v1/handles/<percent-encoded slug>` and return its slug-availability
  result (`available`, and a `reason` of `'format'` or `'taken'` naming the
  test that refused it) verbatim.
- **workspace-list-all**: The all-rows operation MUST read every page of
  `GET /api/v1/workspaces` through the shared /v1 list reader and return
  every row, teams included, in the order the backend returned them.
- **workspace-list-all-maps-from-v1**: The all-rows operation MUST map each
  row through the shared /v1-to-client mapping, so the /v1 `object` tag is
  dropped and the row carries only `slug`, `name` and `type`.
- **workspace-cursor-slug**: The workspace row cursor MUST be the row's
  `slug` when that is a string, and MUST be absent for any other row
  (including no row at all); the all-rows operation MUST page by it, because
  a workspace row carries no `id`.
- **workspace-row-type-closed**: A workspace row's `type` MUST be exactly
  one of `'individual'`, `'organization'` or `'team'`.
- **workspace-row-wire-fit**: The hand-written workspace row MUST be held to
  the generated API spec by a type-check gate kept beside that spec (the
  adh API types package), not derived from it, because the portable data
  package may not import that vocabulary tier. The gate MUST fail when the
  generated row, as the /v1 mapping reads it, is no longer assignable to the
  workspace row; MUST fail unless the generated `type` and the row's `type`
  are the same set, both ways; and MUST fail when the row names a key the
  generated row no longer has. The gate MUST fail closed: a path that
  resolves to nothing, or to an untyped value, fails it.
- **workspace-list-drops-team-rows**: The workspace-list operation MUST
  read the all-rows operation and exclude any row whose type is `'team'`.
- **workspace-list-ordering**: The workspace-list operation MUST order the
  caller's own individual workspace first, followed by every organization
  sorted by name via the text-sorting helper.

## Appearance

Not applicable — this is a headless data/caching layer, not a visual
component.

## States

Not applicable — this is a headless data/caching layer, not a visual
component.

## Accessibility

Not applicable — this is a headless data/caching layer, not a visual
component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| resource-data-001 | percent-encodes-uri-components | the string `a b` | `a%20b` |
| resource-data-002 | compact-drops-undefined-preserves-null | an object with one key set to `1`, one key absent, one key set to `null` | `{ that key: 1, the null key: null }`, the absent key dropped |
| resource-data-003 | compact-non-mutating | an object with one key left absent, passed through the compacting helper | the original object still carries that key with an absent value afterward |
| resource-data-004 | narrow-fallback | value `'x'`, allowed values `['a', 'b']`, fallback `'a'` | `'a'` (fallback, since `'x'` is not allowed) |
| resource-data-005 | scope-by-owner-filters | rows `[{owner:1},{owner:2}]`, owner id `1` | `[{owner:1}]` |
| resource-data-006 | sort-by-text-non-mutating | rows `[{name:'b'},{name:'a'}]` sorted by name | returned array is `[{name:'a'},{name:'b'}]`; the original array is unchanged |
| resource-data-007 | workspace-query-encodes | workspace `'a b'` | `'?workspace=a%20b'` |
| resource-data-008 | workspace-query-encodes | no workspace supplied | `''` |
| resource-data-009 | data-config-default | the configuration reader called with no prior configuration set | the shipped default storage-key prefix (see Configuration) |
| resource-data-010 | configure-data-merges | setting the storage-key prefix to `'x'`, then reading configuration | storage-key prefix `'x'` |
| resource-data-011 | ftd-key-shape | writing last-shown id `'p-1'` for collection `'projects'` with prefix `'x'` | writes under storage key `'x:ftd:projects:lastId'` |
| resource-data-012 | read-last-id-null-safe | reading the last-shown id for `'projects'` with nothing stored | no value |
| resource-data-013 | read-last-id-null-safe | reading the last-shown id for `'projects'` when reading storage fails | no value, no failure propagates |
| resource-data-014 | write-last-id-swallow | writing last-shown id `'p-1'` for `'projects'` when writing storage fails | resolves without raising |
| resource-data-015 | clear-last-id-swallow | clearing the last-shown id for `'projects'` when removing storage fails | resolves without raising |
| resource-data-016 | read-view-mode-safe-without-storage | reading the view mode for `'projects'`/`'root'` with no persisted-storage environment available | `'cards'` |
| resource-data-017 | read-view-mode-validates | reading the view mode for `'projects'`/`'root'` with `'grid'` stored | `'cards'` (invalid value rejected) |
| resource-data-018 | read-view-mode-validates | reading the view mode for `'projects'`/`'root'` with `'list'` stored | `'list'` |
| resource-data-019 | write-view-mode-swallow | writing view mode `'list'` for `'projects'`/`'root'` when storage fails | resolves without raising |
| resource-data-020 | http-re-exports-auth | importing the shared authenticated-request operation from this module | resolves to the same operation the Auth Client recipe exports |
| resource-data-021 | http-status-duck-typed | the status-code extractor given an error carrying status `404` | `404` |
| resource-data-022 | http-status-duck-typed | the status-code extractor given a plain error with no status | no value |
| resource-data-023 | client-refusal-shape | the client-refusal constructor given message `'bad input'` | an error with message `'bad input'` and status `400` |
| resource-data-024 | is-not-found-derivation | the not-found predicate given an error with status `404` | `true` |
| resource-data-025 | is-conflict-derivation | given status `409` | `true` |
| resource-data-026 | is-forbidden-derivation | given status `403` | `true` |
| resource-data-027 | is-service-unavailable-derivation | given status `503` | `true` |
| resource-data-028 | err-msg-fallback | given an error with message `'boom'`, fallback `'fallback'` | `'boom'` |
| resource-data-029 | err-msg-fallback | given a non-error value `'not an error'`, fallback `'fallback'` | `'fallback'` |
| resource-data-030 | rethrow-conflict-friendly | given an error whose message is `'a project with this name already exists'`, friendly message `'Pick another name'` | raises an error with message `'Pick another name'` |
| resource-data-031 | rethrow-conflict-friendly | given an error with message `'network down'` | rethrows the original error unchanged |
| resource-data-032 | decode-jwt-claims-shape | decoding the token-claims of `'not-a-jwt'` (no dots) | no value |
| resource-data-033 | decode-jwt-claims-shape | decoding a well-formed three-part token whose middle part is valid base64url JSON | the decoded claims object |
| resource-data-034 | decode-jwt-claims-null-safe | decoding a three-part token whose middle part is not valid base64url | no value |
| resource-data-035 | tenant-id-priority | claims containing both an ecosystem id `'e1'` and a tenant id `'t1'` | `'e1'` |
| resource-data-036 | tenant-id-priority | claims containing a tenant id `'t1'` and a project id `'p1'` | `'t1'` |
| resource-data-037 | tenant-id-priority | no token present | no value |
| resource-data-038 | use-tenant-id-memoized | the tenant-id read state rendered twice against the same underlying token | returns the same tenant id both times without re-decoding |
| resource-data-039 | resource-item-key-shape | cache key `'projects'`, tenant `'t1'`, item id `'p-1'` | `('resource-item', 't1', 'projects', 'p-1')` |
| resource-data-040 | revalidate-resource-items-delegates | invalidating every resource-item entry whose cache key matches `'projects'` | every matching entry is invalidated |
| resource-data-041 | resource-item-cache-key-includes-tenant | the resource-item read state for cache key `'projects'`, item `'p-1'`, under tenant `'t1'` | cache key `('resource-item', 't1', 'projects', 'p-1')` |
| resource-data-042 | resource-item-enabled-gate | the resource-item read state with no item id supplied | the load operation is never invoked |
| resource-data-043 | resource-item-error-reporting-gated | the load operation fails with error reporting left at its default | the failure is reported naming the resource-item feature, the load step, and cache key `'projects'`, before the failure propagates |
| resource-data-044 | resource-item-error-reporting-gated | the load operation fails with error reporting explicitly disabled | the failure is not reported; it still propagates |
| resource-data-045 | resource-item-no-retry | the load operation fails once | no retry occurs; the error is set after the first failure |
| resource-data-046 | resource-item-cache-retention | inspecting the read state's resolved cache settings | the retention period equals the configured 30-minute value (1,800,000 ms) |
| resource-data-047 | resource-item-placeholder-data | a seed value is supplied before the load settles | the seed value is shown and the settled indicator is `false` |
| resource-data-048 | resource-item-is-settled-sticky | the load resolves, then a background refresh begins for the same item id | the settled indicator remains `true` throughout the refresh |
| resource-data-049 | resource-item-is-missing-derivation | the load fails with a not-found-shaped error | the missing indicator is `true` |
| resource-data-050 | resource-item-error-message-fallback | the load fails with a plain string value rather than an error | the error message is `'Failed to load.'` |
| resource-data-051 | resource-item-reload-null-id-behavior | calling reload with no item id | the read is re-run and the load call receives the absent id, as stated in the requirement; not exercised by the reference tests |
| resource-data-052 | resource-item-writer-write-or-evict | writing a non-null row through the cache writer | the row is written into the cache |
| resource-data-053 | resource-item-writer-write-or-evict | writing a null value through the cache writer | the cache entry is evicted, not written as a null placeholder |
| resource-data-054 | resource-item-prefetch-never-throws | prefetching an item whose load fails | the prefetch call never raises |
| resource-data-055 | resource-item-prefetch-cleanup-conditional | a prefetch's load fails, then a concurrent mount's load for the same id succeeds before the prefetch's cleanup runs | the entry is left holding the successful data, not removed |
| resource-data-056 | resource-list-key-shape | cache key `'projects'`, tenant `'t1'` | `('resource-list', 't1', 'projects')` |
| resource-data-057 | revalidate-resources-delegates | invalidating every resource-list entry whose cache key is `'workspaces'` | every matching entry is invalidated |
| resource-data-058 | resource-list-error-reporting-gated | the load fails with error reporting left at its default | the failure is reported naming the resource-list feature, the load step, and cache key `'projects'` |
| resource-data-059 | resource-list-no-retry | the load fails once | no retry occurs |
| resource-data-060 | resource-list-cache-retention | inspecting the read state's resolved cache settings | the retention period equals the configured 30-minute value |
| resource-data-061 | resource-list-reload-identity-guard | the same load-function identity passed across two renders | no cancel/refresh occurs |
| resource-data-062 | resource-list-reload-identity-guard | a new load-function identity passed with the same cache key/tenant | the in-flight request is cancelled and refreshed |
| resource-data-063 | resource-list-reload-rethrows | calling reload when the underlying refresh resolves with an error | reload's returned outcome carries that same error |
| resource-data-064 | resource-list-set-items-writes-through | setting new rows through setItems | the rows are written directly into the cache |
| resource-data-065 | resource-list-is-fetching-derivation | a read state actively fetching and still pending its first result | the loading indicator is `true` |
| resource-data-066 | resource-list-error-status-derivation | the load fails with a conflict-shaped (409) error | the error status is `409` |
| resource-data-067 | resource-list-error-message-fallback | the load fails with a plain object rather than an error | the error message is `'Failed to load.'` |
| resource-data-068 | make-entity-delete-handler-sequence | the delete resolves, and the last-shown id for the base path equals the deleted id | the last-shown id is cleared, then navigation to the base path's `all` view occurs, then a reload is attempted |
| resource-data-069 | make-entity-delete-handler-sequence | the delete resolves, and the last-shown id differs from the deleted id | the last-shown id is not cleared; navigation and reload still occur |
| resource-data-070 | make-entity-delete-handler-del-not-caught | the delete itself fails | the handler's outcome carries that failure; navigation never occurs |
| resource-data-071 | make-entity-delete-handler-del-not-caught | the delete resolves but the subsequent reload fails | the handler's outcome still resolves successfully (the reload failure is swallowed) |
| resource-data-072 | workspace-prefs-cache-key, cached-workspace-owner | caching workspace `'acme'` with prefix `'x'`, signed in as subject `'user-a'` | writes `{ slug: 'acme', sub: 'user-a' }` under storage key `'x:home:workspace'` |
| resource-data-073 | read-cached-workspace-safe-without-storage | reading the cached workspace with no persisted-storage environment available | returns a safe empty result, no failure raised |
| resource-data-074 | write-cached-workspace-swallow | caching workspace `'acme'` when storage fails | resolves without raising |
| resource-data-075 | workspace-prefs-get-unwraps | reading workspace preferences when the account answers without the workspace-preferences include (a user who never chose) | resolves to an empty object, never raises |
| resource-data-076 | workspace-prefs-get-unwraps | reading workspace preferences when the account answer's workspace-preferences include holds `{ prefs: { slug: 'acme' } }` | resolves to `{ slug: 'acme' }` |
| resource-data-077 | workspace-prefs-put-full-replace | writing preferences `{ slug: 'acme' }` | issues a POST request to `/api/v1/account` with body `{ "workspace_prefs": { "slug": "acme" } }` |
| resource-data-078 | workspace-list-cache-key-constant | the workspace-list cache key | `('workspaces')` |
| resource-data-079 | notify-workspaces-changed-dual-invalidate | announcing that the workspace list changed | the workspace-list and workspace-rows cache entries are invalidated directly, and a matching invalidation accepts a resource-list entry keyed `'workspaces'` while rejecting one keyed `'organizations'` |
| resource-data-080 | notify-workspaces-changed-swallows | announcing a change when the underlying invalidation fails | does not raise or produce an unhandled failure |
| resource-data-081 | notify-workspaces-changed-dispatches-event | subscribing a listener, then announcing a change | the listener is called exactly once |
| resource-data-082 | on-workspaces-changed-subscribe | subscribing, unsubscribing, then announcing a change again | the listener is not called again |
| resource-data-083 | check-workspace-slug-available | checking availability of slug `'a b'` | issues a GET request to `/api/v1/handles/a%20b` and resolves to the answer `{ available: true }` unchanged |
| resource-data-084 | workspace-list-drops-team-rows | the workspace list includes one row of type `'team'` | that row is excluded from the result |
| resource-data-085 | workspace-list-ordering | the workspace list has one individual row and two organization rows named `'Zeta'` and `'Acme'` | order is `[individual, 'Acme', 'Zeta']` |
| resource-data-086 | workspace-rows-cache-key-constant | the workspace-rows cache key | `('workspace-rows')`, which is neither the workspace-list key nor a prefix of it |
| resource-data-087 | workspace-list-all | the backend returns rows `me` (individual), `acme` (organization), `crew` (team) | the all-rows operation resolves to slugs `['me', 'acme', 'crew']` in that order, read from `/api/v1/workspaces` |
| resource-data-088 | workspace-list-all-maps-from-v1 | the backend returns `{ object: 'workspace', slug: 'me', name: 'Me', type: 'individual' }` | the all-rows operation resolves to `[{ slug: 'me', name: 'Me', type: 'individual' }]` |
| resource-data-089 | workspace-cursor-slug | rows `{ slug: 'acme' }`, `{ id: 'x' }`, and no row | `'acme'`, absent, absent |
| resource-data-090 | on-workspaces-changed-elsewhere-skips-own, notify-workspaces-changed-marks-own-event | a listener subscribed for announcements made elsewhere, then this copy announces a change | the listener is not called; the workspace-rows entry is invalidated exactly once (by the direct invalidation) |
| resource-data-091 | on-workspaces-changed-elsewhere-skips-own | a listener subscribed for announcements made elsewhere, then a workspaces-changed event another copy broadcast | the listener is called exactly once |
| resource-data-092 | workspace-row-wire-fit | the generated `/v1/workspaces` row, read through the /v1 mapping | assignable to the workspace row; its `type` equals the row's `type` set both ways; the row names no key the generated row lacks |
| resource-data-093 | prefetch-resource-list-key | prefetching list `'projects'` for tenant `'t1'` with a load resolving `['warmed']`, then mounting the resource-list read state for `'projects'` as `'t1'` | the read state's own load is not invoked and its rows are `['warmed']` |
| resource-data-094 | prefetch-resource-item-key | prefetching item `'p-1'` of `'projects'` for tenant `'t1'`, then mounting the resource-item read state for that id | the prefetch load is called with `'p-1'`; the read state's own load is not invoked and its item is the prefetched value |
| resource-data-095 | prefetch-skips-fresh | prefetching list `'projects'` when its entry holds data written just now | the load is not invoked and the entry is unchanged |
| resource-data-096 | prefetch-skips-fresh | prefetching list `'projects'` when its entry holds data written six minutes ago | the load is invoked once and the entry holds its result |
| resource-data-097 | prefetch-skips-fresh | two list prefetches of the same key started before the first settles | the load is invoked once |
| resource-data-098 | prefetch-hooks-options | a list prefetch that succeeds, and one whose load fails | the entry's retention is 30 minutes; the failing load is invoked exactly once |
| resource-data-099 | prefetch-never-rejects-cleanup | a list prefetch whose load fails | the returned promise resolves; no entry remains under the key |
| resource-data-100 | prefetch-skips-fresh | prefetching item `'p-1'` when its entry holds data written just now | the load is not invoked |
| resource-data-101 | prefetch-hooks-options, prefetch-never-rejects-cleanup | an item prefetch that succeeds, and one whose load fails | the entry's retention is 30 minutes; the failing prefetch resolves, its load is invoked exactly once, and no entry remains under its key |
| resource-data-102 | workspace-prefs-cache-identity | the exported preference cache key and id, built into a resource-item key for tenant `'t1'` | `'workspace-prefs'`, `'me'`, and `('resource-item', 't1', 'workspace-prefs', 'me')` |
| resource-data-103 | workspace-prefs-cache-identity | calling the exported loader when the account answer's workspace-preferences include holds `{ prefs: { slug: 'acme' } }` | resolves to `{ slug: 'acme' }`, read from `/api/v1/account` with the workspace-preferences include |
| resource-data-104 | prefetch-never-rejects-cleanup, resource-item-prefetch-cleanup-conditional | a list prefetch of `'projects'` for `'t1'` whose load fails while the resource-list read state for `'projects'` is mounted and observing the key | the load is invoked once; the entry remains, in error; the read state's error is the load's message |
| resource-data-105 | workspace-feature-path | the feature path for segment `'teams'` from a context with slug `'acme'` and no route root, then from one whose route root is `'/admin/acme'` | `'/acme/teams'`, then `'/admin/acme/teams'` |
| resource-data-106 | cached-workspace-owner | caching `'acme'` as subject `'user-a'`, then reading as `'user-b'`, then as `'user-a'` | null, then `'acme'` |
| resource-data-107 | cached-workspace-owner | caching `'acme'` as `'user-a'`, then reading signed out; caching `'globex'` signed out, then reading as `'user-a'` | null; then `'acme'` (the signed-out write wrote nothing) |
| resource-data-108 | cached-workspace-owner | the storage key holds the bare slug `'acme'` (the earlier format) and `'user-a'` is signed in | null; after caching `'acme'` as `'user-a'`, `'acme'` |
| resource-data-109 | use-tenant-id-session-hint | the tenant-id read state in the browser under a session hint naming tenant `hinted`, with no stored token (test "never uses the hint in the browser when storage holds no token (the server test covers the server)"); the server render is workspace-bootstrap-034 | returns no value |
| resource-data-110 | use-tenant-id-session-hint | the same, with a stored token whose tenant is `from-token` (test "prefers the token's tenant over the hint") | returns `from-token` |
| resource-data-111 | use-tenant-id-session-hint | the tenant-id read state with no stored token and no hint (test "is null with neither") | returns no value |
| resource-data-112 | hooks-bind-render-client | a server render, under one cache provider, of the resource-item and resource-list read states after their keys were written through the consumer accessor (query-cache test "every toolkit hook under the provider reads what was written to its client") | both read the written values |
## Edge Cases

- **Null/empty input**: The tenant-id derivation and the token-claims
  decoder MUST return no value for an absent token or an empty string,
  respectively (resource-data-032, resource-data-037). The workspace
  query-string builder MUST return an empty string when no workspace is
  supplied (resource-data-008). Reading the last-shown id with nothing
  stored MUST return no value (resource-data-012).
- **Boundary/malformed values**: A token with no dot, one dot, or a payload
  that is not valid base64url/JSON MUST all decode to no value via the
  token-claims decoder (resource-data-032, resource-data-034), relying
  entirely on the base64url-JSON decoding operation's own contract (see the
  Auth Client recipe) — this component adds no additional payload
  validation of its own. A stored view-mode value that is neither `'cards'`
  nor `'list'` MUST be rejected back to the `'cards'` default rather than
  passed through (resource-data-017).
- **Concurrent access**: A prefetch racing a mount's own read of the same
  item MUST NOT let the prefetch's failure cleanup remove data a concurrent
  success has since written (resource-data-055). Two renders of the
  resource-list read state with the same load-function identity MUST NOT
  cancel/refetch, but a changed load-function identity (with cache
  key/tenant unchanged) MUST (resource-data-061, resource-data-062) —
  this guard exists specifically because a naive effect keyed only on mount
  would otherwise refetch on every render.
- **Error states**: Every read state's underlying load operation MUST
  rethrow whatever its load/delete callback raises after optionally
  reporting it, never swallowing a primary read/write failure
  (resource-item-error-reporting-gated,
  resource-list-error-reporting-gated); the one deliberate exception is the
  entity-delete handler's post-delete reload, whose failure is swallowed
  because the delete itself already succeeded (see Design Decisions).
- **Offline/disconnected state**: Neither the resource-item nor the
  resource-list read state defines its own retry policy for a network-level
  failure — both explicitly disable automatic retry (resource-item-no-retry,
  resource-list-no-retry), so a caller that wants offline resilience must
  layer it on the load/delete callback itself; this component's own
  contract is to surface the failure promptly, not to mask it behind hidden
  retries.
- **Storage unavailable** (private browsing, disabled storage — an edge
  case specific to browser-hosted implementations, with no analog on a
  platform with a conventional persisted-settings store): every last-shown-id
  and view-mode operation and the cached-workspace operations MUST swallow a
  thrown storage exception rather than propagate it, degrading to the
  documented default (no value/`'cards'`) rather than crashing a render.
- **More than one copy of the package**: A host that bundles its own copy of
  this package announces a workspace change with an event this copy did not
  send, so this copy's subscription for announcements made elsewhere hears it
  and sweeps this copy's caches, while this copy's own announcements reach
  that subscription without calling it (resource-data-090, resource-data-091).
- **Paging workspaces**: A workspace row carries no `id`, so the all-rows
  operation pages by `slug`; a row whose `slug` is not a string yields no
  cursor (resource-data-089), and the shared /v1 list reader refuses to
  truncate a list it cannot page further rather than return a partial one.
- **Backend row drift**: A renamed, removed or retyped workspace column, or
  a fourth workspace type, regenerates the API spec and fails the
  workspace-row wire-fit gate's type-check rather than reaching a switcher
  as `undefined` (resource-data-092).

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| storage-key prefix | `string` (via the data-configuration setter) | the host's namespace (the web implementation ships `'adh'`; see Platform Notes) | Prefix for every FTD key (`<prefix>:ftd:...`) and the cached-workspace key (`<prefix>:home:workspace`) |
| workspace-list cache key | exported constant | `('workspaces')` | Cache key the workspace-list operation's owner-scopable rows are cached under |
| workspace-rows cache key | exported constant | `('workspace-rows')` | Cache key the all-rows operation's rows, teams included, are cached under (read by the Workspace Switching ingredient's every-row read state) |
| workspace-list-changed event name | exported constant | a fixed name, `<namespace>:workspaces-changed` (see Platform Notes) | Name of the event the workspace-list-changed announcement operation broadcasts |
| resource cache-retention period | imported constant (defined alongside the shared cache, not one of this component's own files) | `1,800,000` ms (30 min) | Retention period every resource-list/resource-item entry this component mints uses |
| `reportErrors` | caller-supplied option, per call to the resource-item/resource-list read state | `true` | Gates whether a load failure is sent to the failure-reporting sink |
| `seedFrom` | caller-supplied option, per call to the resource-item read state | `undefined` | Supplies a placeholder value (never treated as settled) while the real read is in flight |

## Deep Linking

Not applicable: this component defines no URL scheme, route, or platform
deep-link registration of its own, and parses no inbound URL itself. The
entity-delete handler's navigation call uses a caller-supplied navigation
function, not a link scheme this component owns.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `resourceItem.loadFailedFallback` | Failed to load. | The resource-item read state's returned error message when the underlying failure is not an error instance |
| `resourceList.loadFailedFallback` | Failed to load. | The resource-list read state's returned error message when the underlying failure is not an error instance |

Both occurrences are the same hardcoded English literal, with no lookup
table, message-catalog entry, or locale parameter anywhere in this
component — there is no localization mechanism in this component at all.
This is a plain fact about the source, not a gap: a port to a platform with
a localization layer MUST decide, as a design choice outside this contract,
whether and how to route this string through it.

## Accessibility Options

Not applicable: this module renders no UI and defines no Reduce Motion,
Increase Contrast, or Differentiate-Without-Color behavior of its own. Those
display options act on whatever list or detail UI a host renders around the
resource-list/resource-item read states, not on this headless module.

## Feature Flags

Not applicable: no part of this component defines or reads a feature-flag
key. Every conditional path (whether an id is present, whether error
reporting is set, whether a stored view-mode value is valid) is derived
from a caller argument or stored state, never from a flag this module owns.

## Analytics

Not applicable: no part of this component emits a client-side analytics or
product-telemetry event. The failure-reporting calls in the
resource-item/resource-list read states send operational error diagnostics
to the same injected sink the Auth Client recipe's own Logging section
documents — failure telemetry, not product-analytics events.

## Privacy

- **Data collected**: This component collects no new personal data of its
  own. It caches, in memory or in persisted local storage, whatever rows
  and preference objects its callers already fetched: resource lists/items
  keyed by an opaque tenant id (ecosystem id/tenant id/project id, read via
  the tenant-id read state, never re-derived or stored separately by this
  module), a last-selected id and view-mode string per collection (FTD),
  and a cached workspace slug.
- **Storage**: The FTD last-id/view-mode values and the cached workspace
  slug live in persisted local storage under keys `<prefix>:ftd:...` and
  `<prefix>:home:workspace` as plaintext — readable by anything with access
  to that storage, the same tradeoff the Auth Client recipe's own Privacy
  section documents for the access token; none of these values is itself a
  credential. The cached workspace slug is stored with the signed-in user's
  token subject (an opaque user id, already in the stored access token), so
  it answers only that user. Resource lists/items live only in an in-memory cache, never
  written to persisted storage.
- **Transmission**: Every network call this component makes goes through
  the shared authenticated request layer the Auth Client recipe documents;
  this module adds no transmission channel of its own.
- **Retention**: Resource-list/resource-item cache entries persist in
  memory for the configured cache-retention period (30 minutes) after their
  last observer goes away, and the whole cache is cleared the moment the
  signed-in principal changes (a session-watching mechanism outside this
  component, but the reason a tenant-keyed cache entry cannot survive a
  sign-out/sign-in on a shared machine). FTD and workspace-slug
  persisted-storage entries persist until explicitly overwritten or the
  host clears its storage; this component enforces no TTL on them.

## Logging

Not applicable: no part of this component calls a console/log API directly.
The only diagnostic path is the failure-reporting call inside the
resource-item/resource-list read states, which delegates to the sink the
Auth Client recipe's own Logging section documents, not duplicated here.

## Platform Notes

- **React/Web**: This is the reference implementation. `@tanstack/react-query`
  v5 (via the toolkit's own module-scope `QueryClient`, see `query/index.tsx`)
  backs the resource-list/resource-item cache; `window.localStorage` backs
  FTD and the cached workspace slug; `window.CustomEvent`/
  `window.addEventListener`/`window.dispatchEvent` back the
  `workspaces-changed` cross-module announcement, and a module-scope
  `WeakSet<Event>` marks the events this copy dispatched so
  `onWorkspacesChangedElsewhere` can skip them; `String.prototype
  .localeCompare` (via `sortByText`) provides locale-aware ordering.
  `workspacesApi.listAll` reads through `v1List` (`v1-case.ts`, which maps
  rows with `fromV1`) with `workspaceCursor` as its `cursorOf`; the
  `WorkspaceRow` wire-fit gate is
  `packages/web/packages/adh-api-types/src/data-workspace-wire.test-d.ts`,
  which reads `data`'s built `dist/*.d.ts` and the generated `schema.ts`.
- **SwiftUI / AppKit / UIKit**: An `ObservableObject`/actor-backed
  dictionary cache keyed identically (tenant, then cache key, then id) is
  the idiomatic replacement for the react-query cache; `UserDefaults`
  (namespaced by the same `storageKeyPrefix` convention) replaces
  `localStorage` for FTD and the workspace-slug cache;
  `NotificationCenter.default.post`/`.addObserver` replaces the
  `workspaces-changed` `CustomEvent` pair; `String.localizedStandardCompare`
  replaces `sortByText`'s comparator.
- **Compose / Android**: A `MutableStateFlow`-backed map cache keyed
  identically is the idiomatic cache substitute; Android `DataStore` (or
  `SharedPreferences` for the simplest case) replaces `localStorage` for
  FTD and the workspace-slug cache; a `SharedFlow` replaces the
  `workspaces-changed` event pair; `java.text.Collator` replaces
  `sortByText`'s comparator.
- **WinUI 3**: `Microsoft.Extensions.Caching.Memory`'s `IMemoryCache` (or a
  hand-rolled `Dictionary<(string tenantId, string cacheKey, string? id),
  CacheEntry<T>>`) is the idiomatic replacement for the react-query cache —
  a native port MUST keep `tenantId` as the FIRST key segment exactly as
  `resourceListKey`/`resourceItemKey` do, not as a secondary filter applied
  after a shared read, to preserve the same hard cross-account isolation on
  a machine shared between signed-in users.
  `Windows.Storage.ApplicationData.Current.LocalSettings` replaces
  `localStorage` for the FTD (`readLastId`/`writeLastId`/`readViewMode`/
  `writeViewMode`) and cached-workspace-slug values, using the same
  `{prefix}:ftd:{basePath}:{name}` / `{prefix}:home:workspace` key shape so
  the `storageKeyPrefix` convention (see Configuration for the shipped default) still disambiguates
  multiple apps sharing one settings container. A C# `event` (or a
  `WeakEventManager` to avoid the listener-leak `onWorkspacesChanged`'s
  unsubscribe function exists to prevent) replaces the `workspaces-changed`
  `CustomEvent`/`onWorkspacesChanged` pair. `string.Compare(a, b,
  StringComparison.CurrentCulture)` replaces `sortByText`'s
  `localeCompare`-based ordering. `System.Text.Json`'s `JsonSerializer`
  replaces every inline JSON parse/serialize this component does for its
  own cached values (not the JWT/token parsing itself, which `auth-client`'s
  own Platform Notes already cover).
- **Host namespace**: The web implementation was extracted from the ADH hub and keeps its names: the storage-key prefix defaults to `'adh'` and the workspace-list-changed event is the fixed constant `'adh:workspaces-changed'`. A host other than ADH sets its own prefix through the data-configuration setter; the event name is not configurable.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/client-helpers.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/config.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/ftd-storage.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/http.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/tenant.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/use-resource-item.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/use-resource-list.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/workspace-prefs.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/workspaces.ts` | confirmed (1.3.0) |
| web | `packages/web/packages/data/src/prefetch.ts` | unverified |
| web | `packages/web/packages/data/src/query/prefetch-quietly.ts` | unverified |

## Design Decisions

**Decision**: Tenant-scoped resource cache keys embed `tenantId` as a KEY
SEGMENT (`['resource-list', tenantId, cacheKey]` /
`['resource-item', tenantId, cacheKey, id]`), never as a filter applied
after a shared read.
**Rationale**: Two users signed into the same browser tab in sequence — or
two ecosystems on one account — must never be served one another's cached
rows even for the instant before a filter would run; keying by tenant makes
cross-tenant leakage structurally impossible rather than merely policed
after the fact. `watchSession()`'s cache-clear-on-subject-change in
`query/index.tsx` is a second, independent layer against the same threat,
not a substitute for this one.
**Approved**: pending

**Decision**: `useResourceItemWriter`'s `next === null` case removes the
query entry (`client.removeQueries`) rather than writing a `null` tombstone
via `setQueryData`.
**Rationale**: A tombstoned `null` is itself a cached "answer" a later
reader would treat as settled-and-empty; eviction instead forces the next
reader to ask the server, rather than trust a locally invented negative
that could go stale the moment the row is recreated.
**Approved**: pending

**Decision**: `useResourceItemPrefetch`'s post-settle cleanup removes the
entry only if its state is still `'error'` at that time, not unconditionally.
**Rationale**: A hover-triggered prefetch and the item's own mount can race
against the same cache entry; if the mount's successful read has already
replaced the failed prefetch's entry by the time the prefetch's own cleanup
runs, an unconditional removal would throw away good data the prefetch
itself never touched.
**Approved**: pending

**Decision**: `makeEntityDeleteHandler` lets a rejection from `del(id)`
propagate uncaught, but swallows a rejection from the subsequent `reload()`.
**Rationale**: A failed delete is the very operation the caller asked for
and must surface. Once the delete has already succeeded, though, a failure
to refresh the list afterward is a staleness problem, not a correctness
one — the row has already left the server-side list — so leaving it to a
later revalidation is preferable to reporting a phantom failure for an
operation that in fact succeeded.
**Approved**: pending

**Decision**: `notifyWorkspacesChanged()` invalidates the toolkit's own
`['workspaces']` and `['workspace-rows']` cache entries directly,
revalidates the `resource-list`-keyed `'workspaces'` entry via a predicate,
AND dispatches a `CustomEvent` on `window` — three mechanisms to announce
one fact.
**Rationale**: The workspace list is read through at least two distinct
react-query cache entries inside this package (the switcher's key-only
entry and a consumer's `useResourceList('workspaces')` entry), and, per
`query/index.tsx`'s own documented trap, may also be re-read by a host's
entirely separate react-query copy that this module's `invalidateQueries`
call cannot reach at all — the window event is the only channel that
crosses that physical-module boundary.
**Approved**: pending

**Decision**: `httpStatus`/`isNotFound`/`isConflict`/`isForbidden`/
`isServiceUnavailable` duck-type a numeric `.status` off any thrown `Error`
rather than checking `instanceof` against a specific error class.
**Rationale**: Mirrors `auth-client`'s own `reportUnexpectedAuthError`
duck-typing decision for the identical reason — a host may layer its own
distinctly-classed `AuthHttpError`-shaped error on top of this fetch layer,
and an `instanceof` check would fail to recognize its 404/409/403/503 as
the very condition these predicates exist to detect.
**Approved**: pending

**Decision**: Every FTD function and the workspace-slug cache
(`readLastId`, `writeLastId`, `clearLastId`, `readViewMode`, `writeViewMode`,
`readCachedWorkspace`, `writeCachedWorkspace`) swallows a thrown storage
exception rather than propagating it.
**Rationale**: These are cosmetic UI-continuity conveniences (which id a
collection last showed, whether it renders as cards or a list, which
workspace to preselect) whose failure should degrade to the documented
default rather than crash a page render; a private-browsing session or a
full storage quota must not turn a persistence nicety into a hard error.
**Approved**: pending

**Decision**: `RESOURCE_GC_TIME` (30 minutes) is deliberately far longer
than react-query's shared 5-minute `staleTime` default, and is set once, by
key prefix, in `query/index.tsx` rather than in each of this component's own
hooks.
**Rationale**: Cited here because it directly governs how long a
`resource-list`/`resource-item` entry this component's hooks mint survives
with no observer; the long `gcTime` is what lets a stale seed still repaint
instantly on a return visit while a background revalidation settles behind
it — pinned by prefix so a prefetch or a post-write `setQueryData`, both of
which mint an entry with no observer at all, get the same lifetime as the
reading hooks.
**Approved**: pending

**Decision**: This recipe records `reload()`'s no-op-when-no-id doc-comment
discrepancy as an open question rather than restating the doc comment as a
MUST.
**Rationale**: Reading the call site shows `refetch()` is invoked
unconditionally regardless of `id`, and TanStack Query v5's documented
`refetch` behavior executes a query's `queryFn` even when that query is
`enabled: false` — so the doc comment and the implementation disagree, and
no test in `use-resource-item.test.tsx` exercises `id === null` through
`reload()` to settle which one is authoritative. See Behavioral
Requirements.
**Approved**: pending

**Decision**: The item read state's reload operation does not honor its documented no-op when there is no item id.
**Rationale**: The implementation hands the reload straight to the underlying query refetch, which ignores the enabled gate, so the load call runs with an absent id that is only asserted by a cast; the documentation says otherwise. Closing it takes either a guard that makes reload a no-op without an id (matching the documentation) or correcting the documentation, plus a test vector for the no-id case.
**Approved**: pending

**Decision**: `workspacesApi.listAll()`'s rows live under their own key,
`WORKSPACE_ROWS_QUERY_KEY` (`['workspace-rows']`), not under
`WORKSPACES_QUERY_KEY`, and not under a key that is a prefix of it.
**Rationale**: The source's doc comment: `WORKSPACES_QUERY_KEY` holds
`list()`'s `Workspace[]` (`kind`, no teams), "and two shapes under one key
would hand each reader the other's array"; not a prefix either, "so a sweep
of one never silently means the other". `notifyWorkspacesChanged` names
both.
**Approved**: pending

**Decision**: `notifyWorkspacesChanged` records each event it dispatches in
a module-scope `WeakSet`, and `onWorkspacesChangedElsewhere` skips those
events; the package's own every-row reader subscribes through it, a host
through `onWorkspacesChanged`.
**Rationale**: The source's doc comment: the announcement has already swept
this copy's client directly, and "react-query's `invalidateQueries` cancels
a refetch in flight and starts another, so a second sweep is a second
request". An event another copy sent still reaches the listener, "because
that copy's sweep reached that copy's client, not this one's". Weak, "so a
dispatched event is not kept alive by it". A host's own cache is never swept
by the announcement, so a host wants every event.
**Approved**: pending

**Decision**: `WorkspaceRow` is written out by hand in this package and held
to the generated spec by `adh-api-types`' `data-workspace-wire.test-d.ts`,
rather than derived from the spec with `FromV1`.
**Rationale**: The source's doc comment: the spec lives in
`@adh-sdk/adh-api-types`, "the adh vocabulary tier above this portable
package, and `tools/check_boundaries.py` refuses that import". The gate
points the sanctioned way: the generated row, through `FromV1`, must
satisfy the interface, and `type` is pinned exactly both ways, "so a fourth
type the backend adds fails that package's type-check instead of reaching
the menu". The runtime matches what the gate measures because `listAll`
reads through `v1List`, which maps every row with `fromV1`.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-use-platform-secure-storage` is **partial**: the FTD last-id/view-mode values and the
cached workspace slug sit in plaintext `localStorage` with no encryption —
an accepted SPA tradeoff (see Privacy), though none of these values is
itself a credential, unlike the access token `auth-client`'s own
`must-use-platform-secure-storage` row covers. `should-validate-sanitize-escape-in-order` **passed**: every dynamic
path segment this component builds into a URL
(`workspaceQuery`, `checkWorkspaceSlugAvailable`'s slug) is passed through
`enc`/`encodeURIComponent` before interpolation. `should-return-typed-errors`
**passed**: every read/write path in these nine files either rethrows a
caller-visible error or falls back to a documented default — the two
deliberate swallow paths (storage exceptions; `makeEntityDeleteHandler`'s
post-delete `reload()`) are each covered by their own Design Decisions
entry, not silent omissions. `should-fail-gracefully-in-production-loudly-in-debug` **passed**: `retry: false`
plus the long `RESOURCE_GC_TIME`, the storage-exception swallowing, and the
del-not-caught/reload-swallowed split in `makeEntityDeleteHandler`
collectively keep a transient or permission failure from corrupting cache
state or crashing a render. `must-detect-corrupt-data` **passed**: tenant-keyed cache
segments make cross-tenant leakage structurally impossible rather than
merely policed, and `useResourceItemWriter`'s evict-not-tombstone choice
means a deleted row can never be misread back as a cached empty answer.
`should-collect-only-what-is-needed` **passed**: this component collects no personal data of
its own beyond the opaque `tenantId` it reads via `useTenantId()`.
`must-make-user-facing-strings-localizable` **failed**: the `'Failed to load.'` fallback in
`use-resource-item.ts`/`use-resource-list.ts` is hardcoded English with no
lookup table or locale parameter anywhere in this component (see
Localization) — a plain, honestly-reported gap in the source, not a hidden
one.

`should-separate-ui-logic-and-data` passes because each of the eleven source files owns one concern — `http.ts` request helpers, `tenant.ts` the tenant-id read state, `ftd-storage.ts` browser persistence, `workspace-prefs.ts` the preference row's API, browser cache and shared-cache identity, `use-resource-item.ts` and `use-resource-list.ts` the read states over the shared cache and their public key builders, `prefetch.ts` the out-of-React warmers over those keys and `query/prefetch-quietly.ts` the one quiet-prefetch path the warmers and the hover prefetch share, `workspaces.ts` the workspace client and its change announcements (the every-row read state and the row helpers built on it are the Workspace Switching ingredient's), `config.ts` the host-injectable prefix, `client-helpers.ts` pure list helpers — with no presentation code. `must-unit-test-business-logic` passes: the data package's `__tests__` directory (`client-helpers.test.ts`, `config.test.ts`, `ftd-storage.test.ts`, `http.test.ts`, `tenant.test.ts`, `use-resource-item.test.tsx`, `use-resource-list.test.tsx`, `workspace-prefs.test.ts`, `workspaces.test.ts` and `workspaces-changed.test.ts`) holds one passing test for each of the 85 conformance vectors, the reload-without-id behavior included. Vector 086 is the exported constant, whose sweep `workspaces-changed.test.ts` asserts beside the list key's; vectors 087-091 are pinned by `workspace-rows.test.ts` (`workspacesApi.listAll` in backend order and through `fromV1`, `workspaceCursor`) and `use-workspaces.test.tsx` (one sweep per change, and one for another copy's event); vector 092 is the type-level gate `adh-api-types/src/data-workspace-wire.test-d.ts`, run by `tsc --noEmit`. Vectors 093-101, 104 and 105 (the prefetch operations and the workspace feature path) are written in `prefetch.test.tsx`, and vectors 102-103 (the preference row's cache identity) and 106-108 (the cached workspace's owner) in `workspace-prefs.test.ts`; neither has been run yet.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.5.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.5.0 | 2026-12-03 | Mike Fullerton | useTenantId falls back to the server seed's session hint (SessionHintContext) when storage holds no token, the token winning; the claim decode delegates to auth's server-safe jwtClaims/tokenTenantId; the item and list hooks bind the consumer accessor's client; vectors 109-112. Review fixes: the hint is used only during a server render; in the browser a missing token means no tenant, so a hint outliving a sign-out keys nothing (vector 109); decodeJwtClaims keeps its string-typed return (ecosystem_id, tenant_id, project_id as optional strings) instead of auth's unknown-typed JwtClaims. Behaviour change, deliberate: tenantIdFromToken now skips an empty or non-string claim (an empty ecosystem_id falls through to tenant_id; a numeric one is no tenant). The adh backend mints string ecosystem_id and sub and refuses a token whose sub or ecosystem_id is falsy (adhbackend src/adh/src/lib/jwt.ts), and a grep of every checkout under ~/Development/projects finds no caller outside adhsdk and its vendored copies. |
| 1.4.0 | 2026-12-03 | Mike Fullerton | Key builders are public (resourceListQueryKey(tenantId, cacheKey), resourceItemQueryKey(tenantId, cacheKey, id)); prefetchResourceList and prefetchResourceItem warm an entry outside React with the read states' options, skipping fresh data, sharing one quiet-prefetch path with the hover prefetch, whose cleanup leaves an observed failed entry alone; the warm context's optional route root and workspaceFeaturePath; the FirstReadQuery type; the cached workspace records its owner's token subject and answers only that user; vectors 093-101 and 104-108, 072 amended. |
| 1.3.0 | 2026-11-25 | Mike Fullerton | Workspace client follows the branch: workspacesApi.listAll reads through v1List (fromV1, slug cursor) under its own workspace-rows key, notifyWorkspacesChanged sweeps both keys and marks its own event for onWorkspacesChangedElsewhere, the slug check reads /api/v1/handles, and the hand-written WorkspaceRow is held to the spec by the adh-api-types wire-fit gate. |
| 1.2.2 | 2026-11-14 | Mike Fullerton | Conformance tests added (client-helpers, config, workspaces, ftd-storage, http, tenant, use-resource-item, use-resource-list, workspace-prefs, workspaces-changed; 85 of 85 vectors); vectors 075-077 and their two requirements corrected to the source's real /api/v1/account endpoints; unit-test-coverage now passed. |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Hub framing removed: vector ids take this spec's own name, and the ADH host's default names move to Platform Notes as the web implementation's shipped values. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Key prefixes and event name are configuration; reload-without-id restated as current behavior with pending decision; add separation-of-concerns and unit-test-coverage. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to data/services/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial recipe. |
