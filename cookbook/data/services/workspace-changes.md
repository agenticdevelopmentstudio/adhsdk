---
id: 8a1b08c5-fbcc-4ae5-b4c2-a1857a7dc00f
title: "Workspace Changes"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-03
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Push-driven freshness for an open workspace: turns each change-stream wake into invalidations of exactly the cache keys it names, and pins a long staleTime on the entries a live watch of their workspace has kept current since its stream opened."
platforms:
  - typescript
  - web
tags:
  - data
  - workspace
  - cache
  - sse
depends-on:
  - 0fcd16c1-a8da-4184-b63f-97b68ed6378d
  - 79098ad4-9f25-402b-86a5-0b4ffb9a5258
related:
  - 14a8624d-5527-47e5-9513-1727910a5f47
references:
  - packages/web/packages/data/src/workspace-changes.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/workspace-changes.test.ts (adhsdk)
approved-by: ""
approved-date: ""
---

# Workspace Changes

## Overview

The backend route `GET /v1/workspaces/{slug}/changes` is a server-sent-event stream that wakes an open workspace when its row, members, access, ecosystems, provisioned features or flags change. This component turns each wake into invalidations of exactly the cache keys that data lives under. The wake carries kinds and ecosystem ids, never rows: every key it names is re-read through the ordinary REST route that already serves it, under the access checks that route already makes.

It has five parts, all in one module:

- the **vocabulary and wire shape**: `WORKSPACE_CHANGE_KINDS` (`workspace`, `members`, `access`, `ecosystems`, `features`, `flags`), the type `WorkspaceChangeKind`, and the payload type `WorkspaceChangesEvent`, written by hand because the data package may not import the API types package (a type-level test in that package holds the kinds to the spec);
- the **kind-to-key table**: `workspaceChangeFilters` maps one kind and a `WorkspaceChangeContext` to the list of `invalidateQueries` filters it makes stale, and `parseWorkspaceChange` reads one `changed` payload;
- the **invalidation**: `invalidateWorkspaceChanges` applies the table (plus the host's `extra` keys) to a query client, fire-and-forget;
- the **pinned freshness**: `workspacePushedPrefixes` names the keys a watch pins a `staleTime` function on, and that function decides per entry: an entry gets `WORKSPACE_PUSHED_STALE_MS` (30 minutes) only when a watch is live on its client for the workspace its key belongs to (one of that watch's `workspacePushedPrefixes` matches the key, and for a per-ecosystem key the ecosystem is the workspace's default or hub-data ecosystem), that watch's stream is open now, and its data was fetched (`dataUpdatedAt`) at or after the stream's latest `ready`; every other entry gets what it would have had with no pin: a host's own default on the prefix, else the client's default, which is `TOOLKIT_STALE_MS` (five minutes) on the toolkit's client. So a workspace the user has left, another workspace's ecosystem, the tenant-wide lists (never pinned), every entry while the stream is down (reconnecting, or closed into the fallback), and an entry restored from IndexedDB or fetched before the stream could push to it, keep five minutes;
- the **watch**: `watchWorkspaceChanges` opens the stream for one workspace and returns a handle, and the React hook `useWorkspaceChanges` keeps one watch open for the mounted workspace.

Several keys in the table are built in feature packages that sit above this one, so they are named as strings in `WORKSPACE_CHANGE_FEATURE_KEYS`; a test in each of those packages checks the name against the key the package builds. A host's own keys never appear here and arrive through `extra`. The transport is the shared stream helper (`connectSse`), the cache is the toolkit query client ([adhsdk.ingredient.data.services.query-cache](cookbook:0fcd16c1-a8da-4184-b63f-97b68ed6378d)), and the bootstrap key it invalidates belongs to [adhsdk.ingredient.data.services.workspace-bootstrap](cookbook:79098ad4-9f25-402b-86a5-0b4ffb9a5258). It has no visual surface.

## Behavioral Requirements

- **change-kinds**: `WORKSPACE_CHANGE_KINDS` MUST be exactly the six strings `workspace`, `members`, `access`, `ecosystems`, `features` and `flags`, in that order.
- **all-is-not-a-kind**: The string `all` MUST NOT be a member of `WORKSPACE_CHANGE_KINDS`; it is a wire-only sentinel meaning "refetch everything".
- **url-path**: `workspaceChangesUrl(slug)` MUST return `/api/v1/workspaces/<slug>/changes` with the slug percent-encoded as a single path segment.
- **parse-reads-kinds**: `parseWorkspaceChange` MUST return the `kinds` strings of the payload that are members of `WORKSPACE_CHANGE_KINDS`, in payload order.
- **parse-drops-unknown-kinds**: `parseWorkspaceChange` MUST drop a `kinds` entry that is not one of the six kinds, including one that is not a string.
- **parse-reads-ids**: `parseWorkspaceChange` MUST return the string entries of the payload's `ecosystemIds` as `ecosystemIds`, dropping non-string entries.
- **parse-reads-snake-ids**: `parseWorkspaceChange` MUST read `ecosystem_ids` when `ecosystemIds` is absent (the v1 spec spells it that way, while the route writes `ecosystemIds`), and MUST prefer `ecosystemIds` when both are present.
- **parse-ids-default-empty**: `parseWorkspaceChange` MUST return an empty `ecosystemIds` when the id field is absent or is not an array.
- **parse-all-is-everything**: A payload whose `kinds` array includes `all` MUST parse to every kind in `WORKSPACE_CHANGE_KINDS` with an empty `ecosystemIds`, whatever ids it carries.
- **parse-malformed-is-everything**: A payload that is not valid JSON, is JSON `null` or another non-object, or has a `kinds` that is not an array MUST parse to every kind with an empty `ecosystemIds`, and `parseWorkspaceChange` MUST NOT throw.
- **filter-workspace**: For kind `workspace`, `workspaceChangeFilters` MUST return filters for `WORKSPACES_QUERY_KEY`, `WORKSPACE_ROWS_QUERY_KEY`, `ORGANIZATIONS_QUERY_KEY` and the workspace's bootstrap key.
- **filter-members**: For kind `members`, `workspaceChangeFilters` MUST return filters for the key prefixes `workspace-members` plus the slug and `workspace-assignments` plus the slug, and for the bootstrap key. The assignments are named because the backend removes a member by deleting only the roster row: the member's role assignments stay, `GET /assignments` does not filter by membership, and no `access` change is sent.
- **filter-access**: For kind `access`, `workspaceChangeFilters` MUST return filters for the key prefixes `workspace-roles` plus the slug and `workspace-assignments` plus the slug, and one predicate filter matching every `resource-list` or `resource-item` entry of the tenant whose cache-key string starts with `workspace:<slug>:item-access:` or `workspace:<slug>:effective-access:`.
- **filter-access-no-bootstrap**: For kind `access`, `workspaceChangeFilters` MUST NOT return the bootstrap key.
- **filter-ecosystems**: For kind `ecosystems`, `workspaceChangeFilters` MUST return filters for `workspaceDefaultEcosystemKey(tenantId, slug)`, `workspaceHubEcosystemKey(tenantId, slug)`, the bootstrap key, and one predicate filter matching every `resource-list` or `resource-item` entry of the tenant whose cache-key string is one of `/<slug>/ecosystems`, `/<slug>/products` or `/<slug>/games`.
- **filter-features-with-ids**: For kind `features` with a non-empty `ecosystemIds`, `workspaceChangeFilters` MUST return, for each id, filters for `ecosystemFeatureKeys.provisioned(id)` and `ecosystemFeatureKeys.availability(id)`, and the bootstrap key.
- **filter-features-without-ids**: For kind `features` with an empty `ecosystemIds`, `workspaceChangeFilters` MUST return one predicate filter matching every query whose key starts with `eco-features` and whose second element is not the catalog's, and the bootstrap key.
- **filter-flags-with-ids**: For kind `flags` with a non-empty `ecosystemIds`, `workspaceChangeFilters` MUST return one filter per id for the key prefix `ecosystem-feature-flags` plus that id.
- **filter-flags-without-ids**: For kind `flags` with an empty `ecosystemIds`, `workspaceChangeFilters` MUST return the single filter for the key prefix `ecosystem-feature-flags`.
- **filter-flags-no-bootstrap**: For kind `flags`, `workspaceChangeFilters` MUST NOT return the bootstrap key.
- **catalog-never-invalidated**: No kind, with or without ids, MUST invalidate `ecosystemFeatureKeys.catalog`, because the catalog is a property of the server build and not of a workspace.
- **resource-entries-scoped**: The predicate filters for `resource-list` and `resource-item` entries MUST match only entries whose tenant segment equals `ctx.tenantId` and whose cache-key segment is a string, so another tenant's entries and other workspaces' entries are left alone.
- **bootstrap-no-request**: The bootstrap key MUST be named by every kind that changes what the bootstrap holds (`workspace`, `members`, `ecosystems`, `features`), so a later `startWorkspaceBootstrap` does not reuse a stale answer; it has no observer, so naming it costs no request.
- **ecosystem-list-keys**: `workspaceEcosystemListCacheKeys(slug)` MUST return `/<slug>/ecosystems`, `/<slug>/products` and `/<slug>/games` in that order, built by `workspaceFeaturePath` for the segments in `WORKSPACE_ECOSYSTEM_LIST_SEGMENTS`.
- **invalidate-per-kind**: `invalidateWorkspaceChanges` MUST invalidate the filters of each kind in `kinds`, and MUST invalidate nothing for a kind not in `kinds`.
- **invalidate-extra-by-kind**: `invalidateWorkspaceChanges` MUST also invalidate, by key prefix, each key in `extra[kind]` for each kind in `kinds`, and MUST NOT invalidate `extra` keys filed under a kind that is not in `kinds`.
- **invalidate-refetch-type**: `invalidateWorkspaceChanges` MUST take an optional `refetchType` (`"active"`, the default, or `"none"`) and pass it on every filter it invalidates.
- **invalidate-fire-and-forget**: `invalidateWorkspaceChanges` MUST return `void` without awaiting any refetch, so a mounted reader refetches (with `refetchType` `"active"`), an unmounted entry is only marked stale, and a failed refetch is left in its own query's error state.
- **invalidate-no-reject**: A rejection from `client.invalidateQueries` MUST NOT escape `invalidateWorkspaceChanges`.
- **pushed-prefixes**: `workspacePushedPrefixes(tenantId, slug, extra)` MUST return the key prefixes `["workspace-members", slug]`, `["workspace-roles", slug]`, `["workspace-assignments", slug]`, `workspaceDefaultEcosystemKey(tenantId, slug)`, `workspaceHubEcosystemKey(tenantId, slug)`, the head of `ecosystemFeatureKeys.catalog` (`eco-features`), `ecosystem-feature-flags`, one `resource-list` and one `resource-item` prefix per ecosystem-list cache key of the tenant and slug, and every key listed in `extra`. It MUST NOT return the tenant-wide lists (`WORKSPACES_QUERY_KEY`, `WORKSPACE_ROWS_QUERY_KEY`, `ORGANIZATIONS_QUERY_KEY`): they hold every workspace the user can see, and one watch hears only about its own; they are still invalidated on its `workspace` kind.
- **pushed-excludes-bootstrap**: `workspacePushedPrefixes` MUST NOT include the bootstrap key, because `startWorkspaceBootstrap` passes its own 30-second `staleTime`.
- **pushed-excludes-item-access**: `workspacePushedPrefixes` MUST NOT include the item-access or effective-access entries, because they share the `resource-item` prefix with every resource in the app and a key prefix cannot tell them apart; they keep the client's five minutes and are still invalidated on push.
- **pushed-prefixes-per-slug**: Every prefix `workspacePushedPrefixes` returns for a key that carries the slug MUST name the slug, so the prefixes of one workspace match none of another's slug-keyed entries; the per-ecosystem heads (`eco-features`, `ecosystem-feature-flags`) carry no slug.
- **pushed-ecosystem-owned**: A watch MUST own an entry under a per-ecosystem head (`eco-features`, `ecosystem-feature-flags`) only when the entry's second key element is the id of its workspace's default ecosystem (the `id` of the data cached under `workspaceDefaultEcosystemKey(tenantId, slug)`) or hub-data ecosystem (the string cached under `workspaceHubEcosystemKey(tenantId, slug)`), read from the client's cache when the `staleTime` is resolved; any other ecosystem's entry, and every such entry while neither answer is cached, resolves to `TOOLKIT_STALE_MS`.
- **pushed-stale-open**: The pinned `staleTime` MUST resolve to `WORKSPACE_PUSHED_STALE_MS` (30 minutes, 1,800,000 ms) for an entry when a watch is live on the same client whose prefixes match the entry's key, that watch's stream is open (it has said `ready` and has not errored since), and the entry's `dataUpdatedAt` is at or after that `ready`.
- **pushed-stale-prior**: Wherever these requirements say an entry resolves to `TOOLKIT_STALE_MS`, the pinned `staleTime` MUST in fact resolve to what the entry would have resolved to with no pin: the `staleTime` registered on the longest pinned prefix matching its key as it stood when that prefix was first pinned (a host's own `setQueryDefaults`, never the pinned function itself), else the client's default `staleTime`, else `TOOLKIT_STALE_MS`; a function among these MUST be called with the query. On the toolkit's client, whose default is `TOOLKIT_STALE_MS`, that is five minutes.
- **pushed-stale-closed**: The pinned `staleTime` MUST resolve to `TOOLKIT_STALE_MS` (five minutes, 300,000 ms; see `pushed-stale-prior`) for every other entry, including at once after the last watch of its workspace closes, for an entry of a workspace the user has left while another is watched, and for an entry with no data.
- **pushed-stale-before-ready**: An entry whose data was fetched or restored (for example from IndexedDB) before the stream's latest `ready` MUST resolve to `TOOLKIT_STALE_MS`, even while the watch is live, because no push could have kept it current; once refetched after that `ready` it resolves to `WORKSPACE_PUSHED_STALE_MS`.
- **pushed-since-latest-ready**: A watch handle MUST record the time of its stream's `ready`, and MUST clear it whenever the stream errors (the shared stream helper's `onDisconnect`: a transient drop the browser reconnects from, or a close into the fallback) until the next `ready` records it again. While it is clear every entry of the watch resolves to `TOOLKIT_STALE_MS`, because nothing is pushed; an entry fetched before the stream came back keeps `TOOLKIT_STALE_MS` after it. A `ready` while the time is recorded MUST NOT move it.
- **pin-on-watch**: `watchWorkspaceChanges` MUST pin one `staleTime` function per query client, taking the query and deciding by the rule above, as the `staleTime` default on every prefix `workspacePushedPrefixes` returns, on the client it was given, before the stream is opened.
- **pin-merges-defaults**: `pinPushedStaleTimes` MUST merge the `staleTime` into the defaults already registered on a prefix, so a `gcTime` pinned there by query persistence survives, and persistence's own pinning MUST likewise keep a `staleTime` pinned there.
- **pin-own-stale-time-wins**: A reader that passes its own `staleTime` MUST keep it; the pinned value is a client default only.
- **pin-idempotent**: Opening a second watch on the same client MUST NOT change the resolved `staleTime` of any pinned key, and pinning one workspace's prefixes MUST NOT remove or replace the pin on another workspace's prefixes.
- **watch-stream**: `watchWorkspaceChanges` MUST open the shared token-in-query event stream at `workspaceChangesUrl(slug)` listening for the events `changed` and `ready`.
- **watch-changed**: On a `changed` event, `watchWorkspaceChanges` MUST parse the payload with `parseWorkspaceChange` and invalidate the kinds and ecosystem ids it returns, with the watch's `extra`.
- **watch-ready-ignored**: On the stream's first `ready` event (payload `{}`), and on a `ready` with no stream error since the last one, `watchWorkspaceChanges` MUST invalidate nothing; it only starts the watch's pushed window (`pushed-since-latest-ready`).
- **watch-reconnect-catches-up**: On a `ready` that follows a stream error (a reconnect, or a reopen from the fallback) after an earlier `ready`, `watchWorkspaceChanges` MUST invalidate every kind with no ecosystem ids and `refetchType` `"none"`, so whatever changed in the gap is refetched at its next reader, remount or window focus.
- **watch-no-interval-poll**: While no stream is live, the interval tick MUST only retry opening the stream and MUST NOT invalidate anything, because a timer-driven refetch of the whole topology is what push replaces.
- **watch-retry-refreshes-expired-token**: Because no poll runs on the tick to refresh the access token as a side effect, a tick whose stored access token has expired (by its `exp` claim) MUST refresh it through the auth client's single-flight refresh before retrying the stream, and MUST NOT start a second refresh while one is in flight; a tick whose token is unexpired, or has no readable expiry, MUST retry the stream without refreshing.
- **watch-focus-poll**: While no stream is live, window focus MUST invalidate every kind in `WORKSPACE_CHANGE_KINDS` with no ecosystem ids.
- **watch-default-client**: `watchWorkspaceChanges` MUST use the toolkit query client when `client` is not given.
- **watch-server-noop**: On the server (no `window`), `watchWorkspaceChanges` MUST return a handle whose `close()` does nothing, and MUST NOT open a stream or pin a `staleTime`.
- **watch-close-once**: `close()` on a watch handle MUST close the stream once and remove the handle from its workspace's live record once; a second call MUST do nothing.
- **watch-count**: The live record MUST be kept per tenant id and slug and hold every open handle of that workspace, so with two watchers of one workspace its entries keep `WORKSPACE_PUSHED_STALE_MS` until the last of them closes.
- **hook-skips**: `useWorkspaceChanges` MUST open no watch when `slug` is `null`, `undefined`, empty or `~home` (`HOME_WORKSPACE`), because the backend answers 404 for `~home`.
- **hook-one-watch**: `useWorkspaceChanges` MUST keep one watch per tenant id, slug and query client, MUST close it when any of the three changes, and MUST close it on unmount.
- **hook-extra-by-value**: `useWorkspaceChanges` MUST compare `extra` by its JSON value, so an inline literal MUST NOT reopen the stream on every render, and a change in value MUST reopen it.
- **hook-latest-extra**: A watch opened by `useWorkspaceChanges` MUST be given the `extra` of the render that opened it.
- **hook-tenant**: `useWorkspaceChanges` MUST read the tenant id with `useTenantId()` and the client with `useToolkitQueryClient()`.
- **feature-keys-by-name**: Keys built in feature packages above this one MUST be named as strings in `WORKSPACE_CHANGE_FEATURE_KEYS` and MUST NOT be imported into this module, so dependencies point downward only.
- **exports**: The package index MUST export `WORKSPACE_CHANGE_KINDS`, `WORKSPACE_PUSHED_STALE_MS`, `WORKSPACE_CHANGE_FEATURE_KEYS`, `WORKSPACE_ECOSYSTEM_LIST_SEGMENTS`, `workspaceEcosystemListCacheKeys`, `workspaceChangeFilters`, `parseWorkspaceChange`, `invalidateWorkspaceChanges`, `workspacePushedPrefixes`, `workspaceChangesUrl`, `watchWorkspaceChanges`, `useWorkspaceChanges` and the types `WorkspaceChangeKind`, `WorkspaceChangesEvent`, `WorkspaceChangeContext`, `WorkspaceChangeExtra` and `WatchWorkspaceChangesOptions`.

## Appearance

Not applicable — this is a data and cache-invalidation module with no visual surface, not a visual component.

## States

Not applicable — this is a data and cache-invalidation module with no visual surface, not a visual component. Its runtime state is one module-level record of open watch handles per tenant id and slug (`liveWatches`), each holding its client, its prefixes and the time of its stream's latest `ready` (cleared while the stream is down), plus, per watch, whether it is open; the transport's own live or polling state belongs to the shared stream helper.

## Accessibility

Not applicable — this is a data and cache-invalidation module with no visual surface, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| workspace-changes-001 | invalidate-per-kind, filter-workspace, bootstrap-no-request | Cache seeded for tenant `t1`, slug `acme`; `invalidateWorkspaceChanges(client, ["workspace"], ctx)` (test "workspace") | Invalidated entries are exactly `bootstrap`, `organizations`, `rows` and `workspaces` |
| workspace-changes-002 | filter-members, bootstrap-no-request | Same cache; kinds `["members"]` (test "members") | Invalidated entries are exactly `assignments` (`["workspace-assignments", "acme"]`), `bootstrap` and `members` (`["workspace-members", "acme"]`); `["workspace-members", "other"]` is untouched |
| workspace-changes-003 | filter-access, filter-access-no-bootstrap, resource-entries-scoped | Same cache, including item-access and effective-access `resource-item` entries for `acme`, and the same for `other`; kinds `["access"]` (test "access") | Invalidated entries are exactly `assignments`, `effectiveAccess`, `itemAccess` and `roles`; the `other` workspace's item-access entry and the bootstrap are untouched |
| workspace-changes-004 | filter-ecosystems, ecosystem-list-keys, resource-entries-scoped | Same cache, plus an ecosystems list of tenant `t2` and a `/acme/projects` list; kinds `["ecosystems"]` (test "ecosystems") | Invalidated entries are exactly `bootstrap`, `defaultEco`, `ecoList`, `gamesList`, `hubEco` and `productsList`; the other tenant's list and the projects list are untouched |
| workspace-changes-005 | filter-features-with-ids, catalog-never-invalidated | Kinds `["features"]`, `ecosystemIds` `["eco-1"]` (test "features, with ids: only those ecosystems") | Invalidated entries are exactly `availability1`, `bootstrap` and `provisioned1`; `provisioned2` is untouched |
| workspace-changes-006 | filter-features-without-ids, catalog-never-invalidated | Kinds `["features"]`, no ids (test "features, without ids: every ecosystem, never the catalog") | Invalidated entries are exactly `availability1`, `bootstrap`, `provisioned1` and `provisioned2`; the catalog entry is untouched |
| workspace-changes-007 | filter-flags-with-ids, filter-flags-no-bootstrap | Kinds `["flags"]`, `ecosystemIds` `["eco-2"]` (test "flags, with ids: only those ecosystems") | Invalidated entries are exactly `["flags2"]` |
| workspace-changes-008 | filter-flags-without-ids | Kinds `["flags"]`, no ids (test "flags, without ids: every ecosystem") | Invalidated entries are exactly `flags1` and `flags2` |
| workspace-changes-009 | invalidate-per-kind, change-kinds | All six kinds together (test "every kind together is every row, and nothing else") | Invalidated entries are the 19 rows of the table and none of the neighbours (catalog, other workspace, other tenant, projects list, other bootstrap) |
| workspace-changes-010 | parse-reads-kinds, parse-reads-ids | `{"kinds":["features","flags"],"ecosystemIds":["eco-1"]}` (test "reads kinds and ecosystem ids") | `{ kinds: ["features", "flags"], ecosystemIds: ["eco-1"] }` |
| workspace-changes-011 | parse-reads-snake-ids | `{"kinds":["flags"],"ecosystem_ids":["eco-2"]}` (test "reads the v1 spec's spelling of the ids too") | `ecosystemIds` is `["eco-2"]` |
| workspace-changes-012 | parse-drops-unknown-kinds, parse-ids-default-empty | `{"kinds":["members","personas"]}` (test "drops unknown kinds") | `{ kinds: ["members"], ecosystemIds: [] }` |
| workspace-changes-013 | parse-all-is-everything, parse-malformed-is-everything | Each of `{"kinds":["all"]}`, `not json`, `null`, `{"kinds":"members"}` and `{}` (test "is every kind with no ids") | Each returns `{ kinds: [...WORKSPACE_CHANGE_KINDS], ecosystemIds: [] }`; none throws |
| workspace-changes-014 | invalidate-extra-by-kind | `extra` `{ ecosystems: [["workspace-ecosystems", "acme"]] }`; invalidate kind `members`, then kind `ecosystems` (test "is invalidated under its own kind only") | After `members` the extra key is not invalidated; after `ecosystems` it is |
| workspace-changes-015 | watch-stream, watch-changed, watch-ready-ignored, url-path | Token `tok`; `watchWorkspaceChanges` on `acme`; a `ready` event with `{}`; then `changed` with `{"kinds":["flags"],"ecosystemIds":["eco-1"]}` (test "opens the slug's stream and invalidates what a `changed` event names") | The stream URL contains `/api/v1/workspaces/acme/changes` and `access_token=tok`; after `ready` nothing is invalidated; after `changed` only `flags1` is invalidated |
| workspace-changes-016 | watch-changed, parse-all-is-everything | A `changed` event with `{"kinds":["all"]}` on an open watch (test "`all` invalidates every row") | All 19 table rows are invalidated |
| workspace-changes-017 | watch-no-interval-poll, watch-focus-poll | No access token, so no stream opens; advance 60,000 ms; then dispatch a window `focus` event (test "in fallback the interval does not invalidate, and focus invalidates everything") | No `EventSource` is created; after 60,000 ms nothing is invalidated; after `focus` all 19 table rows are invalidated |
| workspace-changes-018 | pin-on-watch, pushed-stale-open, pushed-stale-closed, watch-close-once, pushed-excludes-bootstrap, pushed-prefixes | Fresh client; watch on `acme` with `extra` `{ ecosystems: [["workspace-ecosystems", "acme"]] }`; `ready`; advance 1,000 ms; fetch each key; close twice (test "is 30 minutes for entries fetched after the first ready, and 5 minutes after close") | With the default ecosystem cached as `eco-1` and the hub as `eco-hub`: the default- and hub-ecosystem keys, members, roles and assignments keys, `eco-1`'s flags and provisioned keys, the ecosystems list and the extra key resolve to 1,800,000; the bootstrap key, the projects list and the workspaces, rows and organizations keys have no pinned value; after the two `close()` calls the members, `eco-1` flags and extra keys resolve to 300,000 |
| workspace-changes-019 | pin-merges-defaults | `setQueryDefaults(["resource-list"], { gcTime: 123 })`, then a watch (test "keeps a gcTime pinned on the same prefix") | The ecosystems list key still resolves `gcTime` 123 |
| workspace-changes-038 | pushed-stale-prior, pin-idempotent | `setQueryDefaults(["workspace-ecosystems"], { staleTime: 60000 })` and a function `staleTime` on `["workspace-roles", "acme"]` answering 7,000 for `acme`; watch `acme` with that extra; fetch; then `ready`, refetch; close; watch again (test "falls back to what the host had pinned on the prefix, not to 5 minutes") | Before `ready`: 60,000 and 7,000; after: 1,800,000; after close and after the second watch: 60,000 |
| workspace-changes-039 | pushed-stale-prior | A client whose default `staleTime` is 0; watch `acme`; fetch the members key (test "falls back to the client's own default staleTime") | The members key resolves to 0 |
| workspace-changes-020 | watch-server-noop | `watchWorkspaceChanges` called where `window` is undefined (derived from the guard in `watchWorkspaceChanges`; no test asserts it) | A handle is returned; `close()` does nothing; no stream is opened and no default is pinned |
| workspace-changes-021 | hook-skips | `useWorkspaceChanges` rendered with slug `~home`, then `null`, then `undefined` (derived from the guard in the hook; no test asserts it) | No watch is opened for any of them |
| workspace-changes-022 | hook-extra-by-value, hook-one-watch | Hook re-rendered with a new but equal inline `extra` literal, then with a different `extra` value (derived from `extraSignature`; no test asserts it) | The first re-render keeps the open watch; the second closes it and opens another |
| workspace-changes-023 | invalidate-no-reject | `invalidateQueries` on the client rejects (derived from the empty catch in `invalidateWorkspaceChanges`; no test asserts it) | `invalidateWorkspaceChanges` returns `void` and raises no unhandled rejection |
| workspace-changes-024 | all-is-not-a-kind, change-kinds | `WORKSPACE_CHANGE_KINDS` (derived from the declaration; test "every kind together..." iterates it) | The array is `workspace`, `members`, `access`, `ecosystems`, `features`, `flags` and does not contain `all` |
| workspace-changes-025 | url-path | `workspaceChangesUrl("a b")` (derived from the function; no test asserts the encoding) | `/api/v1/workspaces/a%20b/changes` |
| workspace-changes-026 | pin-own-stale-time-wins | A query on a pinned prefix created with its own `staleTime` of 1,000 ms while a watch is open (derived from the comment on `pinPushedStaleTimes`; no test asserts it) | The query resolves a `staleTime` of 1,000 ms, not 1,800,000 |
| workspace-changes-027 | pin-idempotent, watch-count | Two watches on one client for `acme`, both `ready`; fetch the members key; close one, then the other (test "stays 30 minutes until the last watcher of a workspace closes") | The members key resolves to 1,800,000 with one closed and to 300,000 after both close |
| workspace-changes-028 | watch-default-client | `watchWorkspaceChanges({ tenantId, slug })` with no `client` (derived from the source; no test asserts it) | Invalidation and pinning happen on the toolkit query client |
| workspace-changes-029 | pushed-excludes-item-access | Item-access entry of `acme` (a `resource-item` key) while a watch is open (test "is 30 minutes for entries fetched after the first ready..." checks the keys it lists; this entry is derived from the comment on `workspacePushedPrefixes`) | The entry is invalidated by `access` but resolves no pinned `staleTime`, so it keeps the client's 300,000 |
| workspace-changes-030 | feature-keys-by-name | `WORKSPACE_CHANGE_FEATURE_KEYS.itemAccess("acme")` and `.effectiveAccess("acme")` (derived from the declaration) | `workspace:acme:item-access:` and `workspace:acme:effective-access:`; `members`, `roles`, `assignments` and `featureFlags` are `workspace-members`, `workspace-roles`, `workspace-assignments` and `ecosystem-feature-flags` |
| workspace-changes-031 | invalidate-fire-and-forget, ecosystem-list-keys | `workspaceEcosystemListCacheKeys("acme")` and a call to `invalidateWorkspaceChanges` (derived from the source) | The list is `/acme/ecosystems`, `/acme/products`, `/acme/games`; the invalidation returns `undefined` before any refetch settles |
| workspace-changes-032 | hook-latest-extra, hook-tenant, hook-one-watch, exports | `useWorkspaceChanges("acme", { extra })` mounted, then unmounted (derived from the hook; no test asserts it) | One watch opens with the tenant from `useTenantId()`, the toolkit client and the render's `extra`; unmount closes it; the package index exports the names listed under `exports` |
| workspace-changes-033 | pushed-stale-before-ready, pushed-stale-closed | Extra key stored as fetched ten minutes ago (restored); watch on `acme`; members key fetched before `ready`; advance 1,000 ms; `ready`; advance 1,000 ms; refetch both (test "is 5 minutes for data restored or fetched before the watch's first ready") | Both resolve to 300,000 before and just after `ready`, and to 1,800,000 once refetched after it |
| workspace-changes-034 | pushed-since-latest-ready | Watch on `acme`; `ready`; advance 1,000 ms; fetch the default-ecosystem key; a second `ready` with no error between; then the stream errors while reconnecting; advance 1,000 ms; `ready`; then refetch (test "drops to 5 minutes while the stream reconnects, and starts again at the next ready") | 1,800,000 after the second `ready`; 300,000 once the stream errors and still after the next `ready` (fetched before it); 1,800,000 once refetched after it |
| workspace-changes-036 | pushed-since-latest-ready, pushed-stale-closed | Watch on `acme`; `ready`; fetch the members key; the stream reaches CLOSED (the fallback) (test "is 5 minutes while the stream is in the fallback") | The members key resolves to 300,000 while the watch stays open |
| workspace-changes-035 | pushed-prefixes-per-slug, pushed-stale-closed, pin-idempotent | Watch `acme` (extra `["workspace-ecosystems", "acme"]`), `ready`, fetch its keys, close; watch `other` (extra `["workspace-ecosystems", "other"]`), `ready`, fetch its keys (test "falls back to 5 minutes for a workspace the user has left") | `acme`'s extra, members, default-ecosystem, ecosystems-list and `eco-1` flags keys resolve to 300,000; `other`'s extra, members, default-ecosystem and ecosystems-list keys resolve to 1,800,000 |
| workspace-changes-037 | pushed-ecosystem-owned | Watch `acme`, `ready`; fetch flags and features keys for `eco-1`, `eco-2` and `eco-hub`; then cache `acme`'s default ecosystem as `eco-1` and hub as `eco-hub` (test "owns a per-ecosystem key only for the workspace's own default and hub ecosystems") | Before the ecosystems are cached, `eco-1` flags resolve to 300,000; after, `eco-1` and `eco-hub` keys resolve to 1,800,000 and `eco-2` keys to 300,000 |
| workspace-changes-040 | watch-reconnect-catches-up, watch-ready-ignored, invalidate-refetch-type | Seeded client; watch `acme`; `ready`; a second `ready`; the stream errors while reconnecting; `ready` (test "a ready after a drop marks every row stale without refetching; the first ready does not") | Nothing invalidated after either of the first two `ready`s or the error; after the last `ready` every row is invalidated, each with `refetchType` `"none"` |
## Edge Cases

- **Empty `kinds`, or only unknown kinds**: A `changed` payload whose `kinds` is `[]` or holds only unknown kinds MUST parse to an empty `kinds`, so nothing is invalidated; this differs from a payload that does not parse, which invalidates everything.
- **`all` with ids**: A payload naming `all` and ecosystem ids MUST drop the ids, so the per-ecosystem rows fall back to their prefixes.
- **Empty or non-string ids**: An empty `ecosystemIds`, or one holding only non-string entries, MUST be treated as no ids, so `features` and `flags` invalidate every ecosystem.
- **Ids on a kind that takes none**: `ecosystemIds` MUST be ignored for `workspace`, `members`, `access` and `ecosystems`, which have no per-ecosystem rows.
- **Slug needing encoding**: A slug containing a space, slash or other reserved character MUST be percent-encoded as one path segment in the stream URL (`a b` becomes `a%20b`); the table's keys use the slug unencoded.
- **Empty slug**: `watchWorkspaceChanges` does not check its slug, so an empty one opens `/api/v1/workspaces//changes`; the hook skips a falsy slug and the backend decides the rest.
- **The `~home` selector**: `watchWorkspaceChanges` itself does not reject `~home`; the hook MUST skip it, and a caller of the function MUST pass a real slug.
- **Null tenant**: A `null` tenant id MUST be a valid context; the resource predicate then matches only entries whose tenant segment is `null`.
- **Feature predicate over unrelated keys**: The no-ids `features` predicate matches every query whose key starts with `eco-features` and whose second element is not `catalog`, so it also invalidates each ecosystem's availability entry; it matches no key outside that prefix.
- **Unmounted entries**: An invalidated key with no mounted reader MUST only be marked stale and MUST NOT be refetched, so naming a key with no observer costs no request.
- **Refetch fails after invalidation**: A refetch that fails MUST leave the error in that query's own state; the invalidation neither retries nor reports it, and its returned promise is discarded with an empty catch.
- **Missed change during reconnect**: The server closes the stream after five minutes and the browser reconnects; a change that lands in the gap is not pushed. The `ready` that ends the gap marks every kind stale without refetching (`refetchType: "none"`), so a pane showing gap-era data refreshes at its next remount, reader or window focus, never 30 minutes later. A mounted pane the user keeps looking at, with no focus change, shows the gap-era data until then.
- **No token, or a token that expires**: With no access token the stream does not open and the transport polls; each tick retries opening the stream with a freshly read token, and focus invalidates everything meanwhile. A stream that closes for good (for example a 401 on reconnect) falls back the same way.
- **Offline**: A connectivity loss leaves the `EventSource` connecting, and the browser's own reconnect handles it; the fallback starts only if the stream reaches CLOSED. Refetches of invalidated keys fail into their own queries until the network returns.
- **Concurrent watches**: Two open watches of one workspace each hold their own stream and their own `ready` time in the workspace's live record; its entries stay long until both close, and `pinPushedStaleTimes` is idempotent. JavaScript runs this module single-threaded, so the record and the pinning cannot interleave.
- **Switching workspaces**: The pins of the workspace the user left stay registered, but its slug-keyed entries match no live watch, so they resolve to five minutes, and so do the per-ecosystem entries of its ecosystems; the tenant-wide entries (workspaces, rows, organizations) are pinned by no watch and keep five minutes throughout.
- **Another workspace's ecosystem**: A per-ecosystem entry (`eco-features`, `ecosystem-feature-flags`) for an ecosystem that is neither the watched workspace's default nor its hub-data ecosystem keeps five minutes, because that ecosystem's changes go to its own workspace's stream.
- **Restored from IndexedDB**: Persistence restores an entry with its original `dataUpdatedAt`, which is before the watch's `ready`, so it resolves to five minutes and a mount refetches it once it is five minutes old; no stream was open while the tab was closed.
- **Never ready**: A watch whose stream never says `ready` (no token, the fallback) pushes nothing, so its entries keep five minutes.
- **Stream down after ready**: From the stream's first error (the server's periodic close, a network blip, a 401 that closes it into the fallback) until its next `ready`, the watch's `ready` time is clear and its entries resolve to five minutes, so a dead stream does not keep a pane counted fresh for 30 minutes.
- **Watch closed before an event arrives**: After `close()` the transport's listener is removed, so a late frame invalidates nothing.
- **Reader with its own `staleTime`**: A hook that passes its own `staleTime` keeps it; the pinned default applies only to readers that pass none.
- **Pinned defaults outlive the watch**: The pin is never removed; the pinned function reads the live record on every check, so a closed watch returns its entries to five minutes at once without unregistering anything.
- **Server rendering**: On the server `watchWorkspaceChanges` returns an inert handle and the hook's effect does not run, so nothing is pinned or opened.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `tenantId` | string or null | none (required) | The tenant segment of every `resource-list`, `resource-item`, bootstrap and ecosystem key; the hook reads it with `useTenantId()` |
| `slug` | string | none (required) | The workspace's slug as the URL names it, never `~home` |
| `client` | `QueryClient` | the toolkit query client (`getToolkitQueryClient()`; the hook uses `useToolkitQueryClient()`) | The cache that is invalidated and that the `staleTime` is pinned on |
| `extra` | `WorkspaceChangeExtra` | none | A host's own query keys per kind, invalidated by prefix with that kind and pinned with the rest; the hook compares it by JSON value |
| `WORKSPACE_PUSHED_STALE_MS` | milliseconds | 1,800,000 (30 minutes) | `staleTime` of an entry a live watch of its workspace matches and that was fetched after its stream's latest `ready`, while the stream is open; fixed in source |
| `TOOLKIT_STALE_MS` | milliseconds | 300,000 (five minutes) | `staleTime` of every other pinned entry when neither a prior default on its prefix nor the client's default names one; imported from the query module, and the toolkit client's own default |
| `WORKSPACE_ECOSYSTEM_LIST_SEGMENTS` | string list | `ecosystems`, `products`, `games` | Route segments whose resource lists hold the workspace's ecosystems, in the default route shape |
| `pollOnInterval` | boolean | `false` (fixed by this module) | Passed to the shared stream helper so the interval tick only retries the stream |
| Poll interval | milliseconds | 20,000 | The shared helper's `DEFAULT_SSE_POLL_INTERVAL_MS`, the cadence at which the fallback retries the stream |
| Access token | string | the signed-in session | Read by the shared stream helper; this module never reads it |

## Deep Linking

Not applicable: the module registers no route and parses no URL; the only URL it builds is the backend stream path for a slug it is given.

## Localization

Not applicable: the module defines no user-facing string; a failed refetch surfaces through the error of the query that owns it, not through this module.

## Accessibility Options

Not applicable: the module has no visual surface, so Reduce Motion, Increase Contrast and Differentiate Without Color do not apply.

## Feature Flags

Not applicable: the module reads no flag and gates nothing on one. It invalidates the `ecosystem-feature-flags` cache keys when a `flags` change arrives, but that is cache invalidation, not a flag read.

## Analytics

Not applicable: the source emits no analytics event.

## Privacy

- **Data collected**: None by this module. The wake carries change kinds and ecosystem ids only, never rows.
- **Storage**: None. The module holds a count of open watches and no data; the keys it invalidates and pins live in the query client.
- **Transmission**: One long-lived authenticated GET stream per watch. The shared stream helper puts the access token on the query string as `access_token`, because `EventSource` cannot set an Authorization header; this module passes it nothing and never reads the token.
- **Retention**: None in this module; the cache retention of the keys it invalidates is the query client's policy.

## Logging

Not applicable: the source makes no log call; the empty catch on `invalidateQueries` discards the rejection without logging it.

## Platform Notes

- **SwiftUI**: Subscribe with `URLSession.bytes(for:)` and iterate `lines`, parsing the `event:` and `data:` fields of the server-sent-event frames, because Apple platforms have no built-in `EventSource`; send the token in an `Authorization` header instead of the query string. Decode the payload with `Codable` (`kinds` as `[String]`, `ecosystemIds` optional, with a fallback key for `ecosystem_ids`), and make decode failure return every kind. Keep the kind-to-key table a pure function from kind and context to a list of cache-key predicates, and apply it to the app's own cache (an `actor` over a keyed store, or an `@Observable` repository) with a staleness lifetime that reads an open-watch counter. Reconnect with the same backoff the app's other streams use.
- **Compose**: Use OkHttp's `EventSources` (okhttp-sse) or Ktor's SSE client in a `callbackFlow` or a coroutine scope tied to the screen. Send an Authorization header rather than the query token. Parse with kotlinx.serialization (`@SerialName("ecosystem_ids")` as an alternate through a custom serializer or a nullable second field), and hold kinds as an enum with unknown values dropped. Express the table as a `when` over the enum returning predicates over the repository's cache keys, and keep the open-watch count in an `AtomicInteger` or a `StateFlow` that the repository's freshness check reads.
- **React/Web**: The source platform. The module is `packages/web/packages/data/src/workspace-changes.ts`, with its test in `packages/web/packages/data/src/__tests__/workspace-changes.test.ts`. It builds on TanStack Query's `invalidateQueries` with key or predicate filters and `setQueryDefaults` (merged through `pinPushedStaleTimes` in `query/persist.ts`, because `setQueryDefaults` replaces an entry), on the shared `connectSse` in `stream`, and on `useTenantId` and `useToolkitQueryClient`. A type-level test in the API types package (`data-workspace-changes-wire.test-d.ts`) holds the kinds to the spec, and a test in each feature package pins its `WORKSPACE_CHANGE_FEATURE_KEYS` string. The hook uses a ref plus a JSON signature so the effect depends on `extra` by value.
- **AppKit / UIKit**: The same stream and decode as SwiftUI, with no UI-framework dependency: a `URLSessionDataDelegate` or `bytes(for:)` reader owned by a controller or store object, started when the workspace screen appears (`viewDidAppear` or a window controller's `showWindow`) and stopped when it goes away. Apply the invalidations on the main actor or through the store's serial queue, and have the controller refresh visible views from the cache's change notifications.
- **WinUI 3**: Open the stream with a shared `HttpClient` (from `IHttpClientFactory`, bearer token added by a `DelegatingHandler`) using `HttpCompletionOption.ResponseHeadersRead`, read `await response.Content.ReadAsStreamAsync()` through a `StreamReader`, and parse the `event:` and `data:` lines yourself, or use the `System.Net.ServerSentEvents` `SseParser` (.NET 9). Windows has no built-in `EventSource`, so reconnect and the five-minute server close are your loop: a `Task`-based `while` with `CancellationToken` and a delay, falling back to a `DispatcherQueueTimer` that only retries and to `Window.Activated` for the focus catch-up. Deserialize the payload with `System.Text.Json` into a record with `IReadOnlyList<string>` kinds and an `EcosystemIds` property carrying `[JsonPropertyName("ecosystemIds")]` plus a second nullable property for `ecosystem_ids`; wrap `JsonSerializer.Deserialize` in try and catch `JsonException` so a bad payload means every kind. Hold the cache in an `IMemoryCache` or a keyed repository with `INotifyPropertyChanged` view models, and keep the table as a static method from kind and context to a list of `Func<CacheKey, bool>` predicates. Keep the open-watch count in an `Interlocked`-updated field, because unlike single-threaded JavaScript the count can be touched from several threads.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/workspace-changes.ts` | unverified |

## Design Decisions

**Decision**: The wake carries kinds and ecosystem ids and never rows; each named key is re-read through the ordinary REST route.
**Rationale**: The header comment says every key is re-read "under the access checks that route already makes", so the stream cannot leak a row a reader may not see and needs no payload schema beyond the kinds.
**Approved**: pending

**Decision**: Keys built in feature packages above this one are named as strings in `WORKSPACE_CHANGE_FEATURE_KEYS` instead of being imported.
**Rationale**: The header comment states "dependencies point down" and names `PERSISTED_QUERY_PREFIXES` as precedent; a test in each of the three feature packages checks the string against the key the package builds, so a rename fails a test rather than leaving a pane stale in production.
**Approved**: pending

**Decision**: The payload type and its kinds are declared in this module and not taken from the API types package.
**Rationale**: The doc comment on `WorkspaceChangesEvent` says this package may not import that package; the API types package's `data-workspace-changes-wire.test-d.ts` checks the kinds against the spec.
**Approved**: pending

**Decision**: `parseWorkspaceChange` reads both `ecosystemIds` and `ecosystem_ids`, preferring the first.
**Rationale**: The doc comment explains that the v1 spec spells the ids `ecosystem_ids` because its converter snake-cases every schema property, while the gateway streams SSE unchanged and the route writes `ecosystemIds`. The source reads both and states no reason to choose a winner beyond the `??` order.
**Approved**: pending

**Decision**: An unparseable payload, or one naming `all`, invalidates every kind with no ecosystem ids, while a payload of only unknown kinds invalidates nothing.
**Rationale**: The doc comment says a payload that does not parse means "every kind"; over-invalidating costs a refetch, under-invalidating leaves a stale pane for 30 minutes. An empty or unknown-only `kinds` is a well-formed answer that names nothing, so the code does not widen it. The source states no reason for treating the two differently.
**Approved**: pending

**Decision**: A pinned entry gets a 30-minute `staleTime` only when a live watch of its workspace matches its key, that watch's stream is open, and its data was fetched at or after the stream's latest `ready`; the decision is a function of the query, and the pin is never removed.
**Rationale**: The header comment says push keeps these keys fresh, so the client's five-minute window would only add refetches. But only data the stream could have pushed to is kept current: a workspace the user has left is watched by nothing, an entry restored from IndexedDB or fetched before the stream opened may already be out of date, and while the stream is down (reconnecting, or closed into the fallback after a 401 or a server error) nothing is pushed at all, so the watch's `ready` time is cleared on every stream error and set again at the next `ready`. A function of the query lets each entry decide by its key and fetch time, lets a closed watch fall back to five minutes at once without unregistering defaults, and leaves a host that never watches at five minutes. Slug-keyed prefixes name the slug so a key maps back to its workspace.
**Approved**: pending

**Decision**: The `staleTime` is pinned on the client by key prefix, not passed by each hook.
**Rationale**: The comment on `pinPushedStaleTimes` explains that the readers of these keys sit in three tiers and some entries have no reader at all (the bootstrap seed, idle warmers, a post-write `setQueryData`); a hook that passes its own `staleTime` still wins.
**Approved**: pending

**Decision**: `pinPushedStaleTimes` and persistence merge into existing query defaults instead of overwriting them.
**Rationale**: The comment on `mergeQueryDefaults` says `setQueryDefaults` replaces the entry for a key, and persistence pins `gcTime` on the same prefixes this module pins `staleTime` on; either may run first.
**Approved**: pending

**Decision**: The bootstrap key is invalidated by the four kinds that change what it holds but is not pinned.
**Rationale**: The doc comment on `workspaceChangeFilters` says a later `startWorkspaceBootstrap` must not reuse a stale answer, and that the bootstrap has no observer so invalidating costs no request; the comment on `workspacePushedPrefixes` says `startWorkspaceBootstrap` passes its own 30-second `staleTime`.
**Approved**: pending

**Decision**: Item-access and effective-access entries are invalidated on `access` but not pinned.
**Rationale**: The comment on `workspacePushedPrefixes` says they share the `resource-item` prefix with every resource in the app and are told apart only by a string prefix inside the key, which a key prefix cannot express; pinning that prefix would lengthen every resource's freshness.
**Approved**: pending

**Decision**: The ecosystem catalog is never invalidated.
**Rationale**: The doc comment on `workspaceChangeFilters` says the catalog is a property of the server build, not of a workspace. The catalog's `eco-features` head is in `workspacePushedPrefixes` because per-ecosystem feature keys share it, but a watch owns an entry under that head only for its own ecosystems' ids, and `catalog` is never one, so the catalog keeps its hook's own `staleTime` (`CATALOG_STALE_MS`) or five minutes.
**Approved**: pending

**Decision**: While no stream is live, the interval tick only retries the stream (`pollOnInterval: false`), and window focus invalidates every kind.
**Rationale**: The comment on `watchWorkspaceChanges` says a timer-driven refetch of the whole topology is what push replaces, and a focus catch-up is enough.
**Approved**: pending

**Decision**: A `ready` after a drop invalidates every kind with `refetchType: "none"`; the first `ready` invalidates nothing.
**Rationale**: The comment on `watchWorkspaceChanges` says a change in the gap is never pushed, so without a catch-up its keys could sit out the 30-minute window. `"active"` would refetch every mounted topology query at each of the server's five-minute closes, in every open tab including background ones: the timer-driven refetch push replaces, paid for a gap of seconds. `"none"` costs no request: the entries are marked stale, so their next reader, remount or window focus refetches them. The first `ready` catches up on nothing, because the initial fetch follows it.
**Approved**: pending

**Decision**: `invalidateWorkspaceChanges` is fire-and-forget and discards the invalidation's promise with an empty catch.
**Rationale**: The doc comment says a mounted reader refetches, an unmounted entry is only marked stale, and a failed refetch is "already recorded in its own query's error", so reporting it again would duplicate the signal.
**Approved**: pending

**Decision**: The stream carries the access token in the query string.
**Rationale**: The shared stream helper's header comment says `EventSource` cannot set an Authorization header, so the token rides the query string. This module inherits that choice and does not make it; the token can appear in server or proxy request logs, which is a trade-off the transport owns.
**Approved**: pending

**Decision**: The hook skips `~home` and a missing slug, and keeps one watch per tenant, slug and client.
**Rationale**: The option comment says the backend answers 404 for `~home`, and the hook's doc says it does nothing for a null or undefined slug; `extra` is compared by value "so an inline literal does not reopen the stream on every render".
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | Performance |
| must-reconnect-with-backoff ([adc.guideline.implementing.networking.real-time-communication](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2e317c68-384d-46b8-b3b3-0bcc6602e545)) | partial | Access Patterns |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |

`should-separate-ui-logic-and-data` passes: the module holds only the kind-to-key table, the payload parse, the invalidation, the pinned freshness and the watch; transport comes from the shared stream helper, the cache from the toolkit query client, the lifetime merge from `query/persist.ts`, and every key it names is built by the module that owns it or named by string where that module sits above. `must-unit-test-business-logic` is partial: `workspace-changes.test.ts` covers every kind with and without ids, `parseWorkspaceChange`, `extra`, the stream, `all`, the fallback and the pinned stale time (open, closed, left workspace, before `ready`, across reconnects, two watchers), but no test asserts the server no-op, the hook's skips and by-value `extra`, the empty-catch path, or the exact `workspacePushedPrefixes` list (it is covered through the keys it resolves). `should-return-typed-errors` is partial: a malformed payload is handled as every kind, but a rejected invalidation is discarded without a log, relying on the owning query's error state. `caching` passes: freshness is a stated window granted only to an entry a live watch of its workspace matches and that was fetched after its stream's latest `ready` while the stream is open, with the bootstrap and item-access entries excluded for stated reasons. `must-reconnect-with-backoff` is partial: reconnect and fallback belong to the shared helper, and this module marks every kind stale (without refetching) on the `ready` that ends a reconnect gap, so a change missed in the gap is refetched at the next read or focus rather than refetched at once. `must-require-tls-1-2-minimum` is partial: the stream rides the backend's HTTPS origin, but the token travels in the query string, which this module inherits from the transport.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
