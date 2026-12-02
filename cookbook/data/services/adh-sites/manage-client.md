---
id: 8d7e497a-7d39-4cff-a094-11d3950ed43a
title: "ADH Sites Manager Client"
type: ingredient
version: 1.1.1
status: review
language: en
created: 2026-12-01
modified: 2026-12-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Manager and visitor calls on ADH sites, with tenant-keyed react-query hooks and mutations."
platforms:
  - typescript
  - web
tags:
  - site
  - client
  - cache
depends-on:
  - 0fcd16c1-a8da-4184-b63f-97b68ed6378d
related: []
references: []
approved-by: ""
approved-date: ""
---

# ADH Sites Manager Client

## Overview

This ingredient is the data layer under the hub's Sites feature: two modules in `@adh-sdk/data/adh-sites`.

- `manage-client.ts` holds the plain calls. The manager's calls address an ecosystem's sites at `/api/ecosystem/sites/<ecosystemId>[/<slug>[/…]]`: list them (every page), read one, change its fields, move it to a state, restart its inactivity clock, delete it, read and save the ecosystem's Sites settings, and delete one data document. The visitor's call lists the sites an owner's handle shows the signed-in caller, at `/api/sites/<owner>`. `isSitesFeatureOff` recognises the backend's Sites feature guard in an error.
- `use-managed-sites.ts` wraps those calls in react-query: the query keys (`adhSitesKeys`), one hook per read (`useManagedSites`, `useManagedSite`, `useSitesSettings`, `useOwnerSites`) and one hook returning every write (`useAdhSiteMutations`).

Every call goes through `authedJson` (from `@adh-sdk/auth/client`, re-exported by `../http`), except the two bodiless deletes, which go through `authedRequest` so a `204 No Content` is a success; either way the call carries the signed-in session and throws a status-carrying error on a refusal. Every path segment is encoded with `encodeURIComponent`, and every request is made with `cache: "no-store"`. The hooks run on the toolkit's own query client (`useToolkitQueryClient`, passed to each hook rather than read from context) and key every entry by the tenant (`useTenantId`), so a sign-in as somebody else never reads the previous account's sites as fresh. Every write invalidates every Sites read without waiting for the refetch, and a delete or slug rename first drops the old slug's entries. The wire shapes (`AdhManagedSite`, `AdhSiteLifespan`, `AdhSiteSchedule`, `AdhSitesSettings`, `AdhManagedSiteUpdate`, `AdhOwnerSite` and the page types) are in `wire.ts`, which this ingredient does not cover.

## Behavioral Requirements

### The calls

- **authed-json**: Every call MUST be made with `cache: "no-store"`, and a body, when there is one, MUST be sent as JSON. Every call that reads a response body MUST go through `authedJson`; the two bodiless deletes (`deleteManagedSite`, `clearManagedSiteData`) MUST go through `authedRequest`, so a `204 No Content` is a success (`authedJson` throws on a 204).
- **encode-segments**: Every path segment taken from an argument (ecosystem id, slug, owner handle, data key) MUST be encoded with `encodeURIComponent`.
- **read-all-pages**: `fetchManagedSites` and `fetchOwnerSites` MUST read every page: each request asks for `limit=200` through `withV1Query`, passes the previous page's `nextCursor` as `cursor`, and the reads stop at the first page whose `nextCursor` is null or absent. The rows MUST be returned in the backend's order, concatenated; a page with no `sites` field adds no rows.
- **list-managed**: `fetchManagedSites(ecosystemId, { state? })` MUST GET `/api/ecosystem/sites/<ecosystemId>`, sending `state` only when it is given. Without `state`, the backend lists the active and inactive sites.
- **fetch-site**: `fetchManagedSite(ecosystemId, slug)` MUST GET `/api/ecosystem/sites/<ecosystemId>/<slug>` and return the body's `site`.
- **update-site**: `updateManagedSite(ecosystemId, slug, patch)` MUST PATCH the site's path with the patch as the body and return the body's `site`.
- **set-state**: `setManagedSiteState(ecosystemId, slug, state)` MUST POST `{ state }` to the site's `/state` and return the body's `site`.
- **extend-site**: `extendManagedSite(ecosystemId, slug)` MUST POST to the site's `/extend` with no body and return the body's `site`.
- **delete-site**: `deleteManagedSite(ecosystemId, slug)` MUST DELETE the site's path through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **settings-read**: `fetchSitesSettings(ecosystemId)` MUST GET `/api/ecosystem/sites/<ecosystemId>/settings` and return the body's `settings`.
- **settings-save**: `saveSitesSettings(ecosystemId, settings)` MUST PUT the settings to the same path and return the body's `settings`, as saved.
- **clear-data**: `clearManagedSiteData(ecosystemId, slug, key)` MUST DELETE the site's `/data/<key>` through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **owner-list**: `fetchOwnerSites(owner)` MUST GET `/api/sites/<owner>` with no `state`, every page, returning the active sites the caller may see and the inactive sites of ecosystems the caller manages.
- **feature-off**: `isSitesFeatureOff(err)` MUST read the thrown error's `status` (through `httpStatus`) and `code` properties, and MUST be true only for status 404 with code `feature_not_enabled` or status 403 with code `feature_removed`, and false for any other error, a plain `Error`, or `null`.
- **errors-propagate**: The calls MUST NOT catch errors: a refusal or network failure rejects the returned promise with the error `authedJson` or `authedRequest` throws.

### The hooks

- **query-keys**: `adhSitesKeys` MUST put every key under `all` (`["adh-sites"]`), followed by the tenant: `managed(tenant, ecosystemId, state = null)`, `site(tenant, ecosystemId, slug)`, `settings(tenant, ecosystemId)` and `owner(tenant, owner)`, each adding its kind and arguments. A hook given an undefined argument MUST key its entry with an empty string in that place.
- **toolkit-client**: Every hook MUST run on the client from `useToolkitQueryClient`, passed explicitly to `useQuery` or `useMutation`, and every read MUST be keyed by `useTenantId`.
- **managed-list-hook**: `useManagedSites(ecosystemId, state?)` MUST read `fetchManagedSites` under `managed(tenant, ecosystemId, state ?? null)`, be enabled only when `ecosystemId` is given, refetch every 30 seconds, and refetch on every window focus (`refetchOnWindowFocus: 'always'`, because the toolkit client's 5-minute `staleTime` would otherwise skip a focus re-read).
- **site-hook**: `useManagedSite(ecosystemId, slug)` MUST read `fetchManagedSite` under `site(...)`, enabled only when both are given, and poll like the lists: every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`), since the list polls use other keys and never refresh an open site.
- **settings-hook**: `useSitesSettings(ecosystemId)` MUST read `fetchSitesSettings` under `settings(...)`, enabled only when `ecosystemId` is given.
- **owner-hook**: `useOwnerSites(owner)` MUST read `fetchOwnerSites` under `owner(...)`, enabled only when `owner` is given, refetch every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`).
- **mutations**: `useAdhSiteMutations(ecosystemId)` MUST return `update` (`{ slug, patch }`), `setState` (`{ slug, state }`), `extend` (`{ slug }`), `remove` (`{ slug }`), `saveSettings` (the settings) and `clearData` (`{ slug, key }`), each calling its plain call with the hook's ecosystem.
- **invalidate-all**: Each mutation MUST invalidate every query under `adhSitesKeys.all` on success, so every list, site, settings, data and logs read refreshes; a failed mutation MUST invalidate nothing. The invalidation MUST NOT be returned from `onSuccess` (it is `void`ed): react-query awaits a returned promise before settling the write, so the write settles first and the reads refetch after.
- **forget-old-slug**: On success, `remove` MUST first `removeQueries` the deleted slug's `site(tenant, ecosystemId, slug)` key, and `update` MUST do the same for the old slug when the patch changes the slug (`patch.slug` given and different). Removal is by prefix, so the slug's data and logs entries go with it (`site(...)` plus `"data"` or `"logs"`, keyed by `SiteDataSection` in [adhsdk.ingredient.adh-sites](cookbook:c476a083-02a4-44ae-ba3e-2544f7dfb3ee) under this key on purpose); otherwise the invalidation would refetch them into a 404.
- **no-ecosystem-write**: A mutation run while `ecosystemId` is undefined or empty MUST fail with "No ecosystem for this site yet" and send no request.

## Appearance

Not applicable — this is a data client and its react-query hooks, not a visual component.

## States

Not applicable — this is a data client and its react-query hooks, not a visual component.

## Accessibility

Not applicable — this is a data client and its react-query hooks, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| adh-sites-manage-client-001 | read-all-pages, list-managed | `fetchManagedSites("eco_1")`; first page `nextCursor: "c2"`, second `null` | slugs `["a", "b"]`; GET `/api/ecosystem/sites/eco_1?limit=200` then `…?limit=200&cursor=c2` (manage-client.test.ts "follows nextCursor across two pages and returns every site") |
| adh-sites-manage-client-002 | list-managed, encode-segments | `fetchManagedSites("eco/1", { state: "archived" })` | GET `/api/ecosystem/sites/eco%2F1?state=archived&limit=200` ("sends the state when one is asked for, and encodes the ecosystem") |
| adh-sites-manage-client-003 | fetch-site | `fetchManagedSite("eco_1", "status")` | GET `/api/ecosystem/sites/eco_1/status`, returns the site ("fetchManagedSite reads the site") |
| adh-sites-manage-client-004 | update-site | `updateManagedSite("eco_1", "status", { title: "New", lifespan: { restartOnPush: true } })` | PATCH `/api/ecosystem/sites/eco_1/status` with that body ("updateManagedSite patches the site with the patch") |
| adh-sites-manage-client-005 | set-state | `setManagedSiteState("eco_1", "status", "archived")` | POST `/api/ecosystem/sites/eco_1/status/state` with `{ state: "archived" }` ("setManagedSiteState posts the state") |
| adh-sites-manage-client-006 | extend-site | `extendManagedSite("eco_1", "status")` | POST `/api/ecosystem/sites/eco_1/status/extend` with no body ("extendManagedSite posts to extend with no body") |
| adh-sites-manage-client-007 | delete-site, encode-segments | `deleteManagedSite("eco_1", "my site")` | DELETE `/api/ecosystem/sites/eco_1/my%20site` ("deleteManagedSite deletes the site") |
| adh-sites-manage-client-008 | clear-data, encode-segments | `clearManagedSiteData("eco_1", "status", "a/b")` | DELETE `/api/ecosystem/sites/eco_1/status/data/a%2Fb` ("clearManagedSiteData deletes the encoded data key") |
| adh-sites-manage-client-009 | settings-read, settings-save | `fetchSitesSettings("eco_1")` answered `{ settings: { archivedDeleteAfterDays: 7 } }`; `saveSitesSettings("eco_1", { archivedDeleteAfterDays: 30 })` answered `{ settings: { archivedDeleteAfterDays: 30 } }` | GET `…/eco_1/settings` returns `{ archivedDeleteAfterDays: 7 }`; PUT `…/eco_1/settings` with the settings returns them ("fetchSitesSettings reads them", "saveSitesSettings puts them") |
| adh-sites-manage-client-010 | owner-list, read-all-pages | `fetchOwnerSites("acme")`, first page `nextCursor: "n"` | GET `/api/sites/acme?limit=200` then `…?limit=200&cursor=n`; slugs `["a", "b"]` ("reads the visitor list by handle, following its cursor") |
| adh-sites-manage-client-011 | feature-off | thrown errors with `status` 404 and `code` `feature_not_enabled`; `status` 403 and `code` `feature_removed` | `true`; `true` ("is true for 404 feature_not_enabled", "is true for 403 feature_removed") |
| adh-sites-manage-client-012 | feature-off | thrown errors with `status`/`code` 404 `site_not_found` and 403 `feature_not_enabled`; `new Error("boom")`; `null` | `false` for each ("is false for any other refusal") |
| adh-sites-manage-client-013 | delete-site, clear-data, authed-json | `deleteManagedSite("eco_1", "status")` and `clearManagedSiteData("eco_1", "status", "k")`, each answered `204` with an empty body | both resolve `undefined`; neither throws the `authedJson` 204 error ("deleteManagedSite and clearManagedSiteData resolve on a 204") |
| adh-sites-manage-client-014 | forget-old-slug, invalidate-all | `remove.mutate({ slug: "status" })` succeeds; `update.mutate({ slug: "status", patch: { slug: "board" } })` succeeds; `update.mutate({ slug: "status", patch: { title: "T" } })` succeeds | the first two `removeQueries` `site(tenant, ecosystemId, "status")` (taking its `"data"` and `"logs"` entries) before invalidating `["adh-sites"]`; the third only invalidates; each mutation settles without waiting for the refetch (use-managed-sites.test.tsx "the writes") |
| adh-sites-manage-client-015 | managed-list-hook, site-hook, owner-hook | `useManagedSites`, `useManagedSite` and `useOwnerSites` options | each sets `refetchInterval: 30000` and `refetchOnWindowFocus: 'always'`; `useSitesSettings` sets neither (use-managed-sites.test.tsx "the reads poll every 30 s", "the reads re-read on every focus") |

## Edge Cases

- A list page without a `sites` field adds no rows; a page without `nextCursor` ends the read like `nextCursor: null`.
- A list with many pages makes one request per page, in sequence; there is no upper bound on the number of pages.
- A failure on any page rejects the whole list; the rows already read are discarded.
- `state` and `cursor` left undefined are not sent; `withV1Query` drops them.
- An ecosystem id, slug, handle or data key holding `/`, a space or another reserved character is encoded, so it stays one segment.
- `isSitesFeatureOff` checks status and code together: a 403 `feature_not_enabled` or a 404 with another code is not the guard.
- A hook given an undefined argument stays disabled.
- A mutation made before the ecosystem is known throws before any request, and react-query reports that as the mutation's error.
- Every successful write invalidates every Sites read for every tenant, not only the site it changed.
- The two list hooks and the single-site hook refetch every 30 seconds while mounted, so a state change made by the backend's sweep shows without a reload; the settings read does not poll.
- The toolkit query client sets a 5-minute `staleTime`, so a plain `refetchOnWindowFocus: true` would skip the focus re-read for five minutes after a fetch; the list and site hooks use `'always'`.
- A delete answered `204 No Content` is a success; `authedJson` would throw on it, so the two deletes use `authedRequest`.
- A successful write settles before the invalidation's refetches finish; a refetch that fails afterwards does not turn the write into a failure.
- After a delete, or a rename of the slug, the old slug's site, data and logs entries are removed rather than invalidated, so no read refetches a site that no longer answers at that slug.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `ecosystemId` | `string` | required | The ecosystem whose sites a manager call addresses; the hooks take `string \| undefined` and stay off until it is given |
| `slug` | `string` | required | The site within the ecosystem |
| `owner` | `string` | required | The owner handle whose visitor list to read |
| `state` | `"active" \| "inactive" \| "archived"` | none | `fetchManagedSites` and `useManagedSites` only: list one state |

Fixed values in source: the page size (200, `SITES_PAGE_LIMIT`, the backend's maximum) and the refetch period of the lists and the open site (30 seconds, `SITES_LIST_REFETCH_MS`). The routes reach the backend through the hub's `/api/:path*` rewrite.

## Deep Linking

Not applicable: this client defines no app URL; it calls backend API routes.

## Localization

Not applicable: the client renders no text. Its one message of its own, "No ecosystem for this site yet", is an English literal thrown as an error.

## Accessibility Options

Not applicable: this client renders no UI.

## Feature Flags

Not applicable: the client reads no flag. `isSitesFeatureOff` recognises the backend's feature guard in an error; the guard itself is the backend's.

## Analytics

Not applicable: the client emits no events.

## Privacy

- **Data collected**: None. The client collects nothing of its own.
- **Storage**: The reads are held in memory in the toolkit's react-query cache, keyed by tenant; nothing is written to storage by this client.
- **Transmission**: Every call is an authenticated request to the backend's Sites routes through `authedJson` or `authedRequest`, with `cache: "no-store"` so no response is kept by the browser's HTTP cache.
- **Retention**: Not applicable. Deleting a site or a data document is the backend's act; the client only asks for it.

## Logging

Not applicable: the client contains no logging call; failures reach the caller as rejected promises and react-query errors.

## Platform Notes

- **SwiftUI**: Write the calls as `async throws` functions on a `SitesClient` over `URLSession` with `URLRequest.cachePolicy = .reloadIgnoringLocalCacheData`, encoding segments with `addingPercentEncoding(withAllowedCharacters: CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/")))`, and a `while let cursor` loop for every page. Expose the reads from an `@Observable` store keyed by account, with a `Task` that re-reads the lists and the open site every 30 seconds while a view is on screen (`.task` with `Task.sleep(for: .seconds(30))`) and on `scenePhase` becoming active; each write reloads every list, and a delete or slug rename first drops the old slug's cached site, data and logs. Treat any 2xx, a 204 with no body included, as a delete's success.
- **Compose**: Write the calls as `suspend` functions on a Retrofit or Ktor client, with path parameters left to Retrofit's default `@Path` encoding, and a loop over `nextCursor`. Expose the reads as `StateFlow`s from a `ViewModel` keyed by account (or `Flow`s through a cache such as Store), re-read every 30 seconds with a `repeatOnLifecycle(STARTED)` loop, the open site included; each write triggers a refresh of every Sites flow, and a delete or slug rename first evicts the old slug's site, data and logs. Declare the deletes as returning `Unit` (Retrofit `Response<Unit>`) so a 204 is a success.
- **React/Web**: Source is TypeScript at `packages/web/packages/data/src/adh-sites/manage-client.ts` and `use-managed-sites.ts`, exported from `@adh-sdk/data/adh-sites`. Calls use `authedJson`, `authedRequest` (the two deletes) and `withV1Query` from `@adh-sdk/auth/client` via `../http`, and `httpStatus` from `../http`. Hooks use `@tanstack/react-query` `useQuery` and `useMutation` with the client passed as the second argument, from `useToolkitQueryClient` (`../query`) and `useTenantId` (`../tenant`). That client's 5-minute `staleTime` is why the list and site hooks pass `refetchOnWindowFocus: 'always'`; mutations `void` their `invalidateQueries` so the write settles first, and `removeQueries` on `adhSitesKeys.site(...)` drops a gone slug's data and logs entries by prefix. Tests are Vitest with `fetch` stubbed by `vi.stubGlobal`.
- **AppKit / UIKit**: Share the same `URLSession` client as SwiftUI, with a `Timer` (or `DispatchSourceTimer`) re-reading the lists and the open site every 30 seconds while the window or view controller is visible, and a `NotificationCenter` post after each write that every Sites view observes to reload; a delete or slug rename first drops the old slug's cached entries, and a 204 delete is a success.
- **WinUI 3**: Write the calls as `async Task<T>` methods on a `SitesClient` over `HttpClient`, with `HttpRequestMessage` headers `CacheControl = new CacheControlHeaderValue { NoStore = true }`, segments encoded with `Uri.EscapeDataString`, and a `do … while (cursor != null)` loop for every page, deserialising with `System.Text.Json` `JsonSerializer.DeserializeAsync`. Expose the reads from a view model (CommunityToolkit.Mvvm `ObservableObject` with `[ObservableProperty]` collections), keyed by the signed-in account, with a `DispatcherQueueTimer` at 30 seconds re-reading the lists and the open site while the page is loaded and on `Window.Activated`; each write's `AsyncRelayCommand` sends a `WeakReferenceMessenger` message that every Sites view model handles by reloading, after a delete or slug rename first drops the old slug's cached entries. Check `IsSuccessStatusCode` without reading a body for the deletes, so a 204 is a success.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/adh-sites/manage-client.ts` | unverified |
| web | `packages/web/packages/data/src/adh-sites/use-managed-sites.ts` | unverified |

## Design Decisions

- **Decision**: The list calls follow the cursor to the end and return every site.
  **Rationale**: The Sites pages count and filter the whole list (live against archived, active against inactive) and an ecosystem's sites are few, so one complete list is simpler than paging in the interface.
  **Approved**: pending

- **Decision**: Every query key starts with `["adh-sites", tenant]`, and every write invalidates `["adh-sites"]`.
  **Rationale**: A state change moves a site between the live and archived lists and changes its row, its page and its data at once; invalidating everything is one rule that cannot miss a read, and keying by tenant keeps one account's sites from reading as fresh for another.
  **Approved**: pending

- **Decision**: The two lists and the open site refetch every 30 seconds and on every window focus (`'always'`); the settings read does not poll.
  **Rationale**: The backend's sweep moves sites between states on a timer, and both the lists and an open site show that; the list polls use other keys, so the site needs its own. `'always'` is needed because the toolkit client's 5-minute `staleTime` would otherwise skip the focus re-read. The settings read refreshes through the writes' invalidation.
  **Approved**: pending

- **Decision**: The bodiless deletes go through `authedRequest`, not `authedJson`.
  **Rationale**: The backend may answer a delete with `204 No Content`, and `authedJson` throws on a 204 because it has no body to parse; `authedRequest` resolves on any 2xx.
  **Approved**: pending

- **Decision**: A write's invalidation is fired, not awaited, and a delete or slug rename removes the old slug's entries before it.
  **Rationale**: react-query holds a write pending until a promise returned from `onSuccess` settles, so a returned invalidation would keep every write busy until every Sites read had re-read. Entries under a slug that no longer exists would refetch into a 404, so they are dropped instead.
  **Approved**: pending

- **Decision**: A write made before the ecosystem is known throws instead of sending.
  **Rationale**: A request to an empty ecosystem segment would address the wrong route; failing in the client surfaces the mistake as the mutation's error.
  **Approved**: pending

- **Decision**: `isSitesFeatureOff` matches status and code together.
  **Rationale**: A 404 is also an unknown site and a 403 is also a refused caller; only the backend's guard codes mean Sites is off for the ecosystem.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | best-practices |
| [adc.check.security.input-sanitization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/d7d737e1-b124-5f9a-b1c2-0ca1b96eeb8a) | passed | security |
| [adc.check.security.secure-transport](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0a75f61f-9508-506e-b92e-0f5b29a91c95) | passed | security |
| [adc.check.performance.pagination-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e29ce31a-67cb-5690-b2ca-b1065ccdaf1a) | passed | performance |
| [adc.check.performance.caching-strategy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3b773606-ab90-5e7d-8e96-093777dcf070) | passed | performance |

The plain calls are separate from the react-query hooks, and neither renders anything. Vitest covers every call's method, path, body and pagination, and the feature-guard test; a hook suite covers the reads' polling and focus re-reads and the writes' invalidation and old-slug drop, but the keys, the enabling and the no-ecosystem refusal have no test of their own, so unit-test coverage is partial. Errors are never swallowed: every refusal rejects with the status-carrying error `authedJson` or `authedRequest` throws, and `isSitesFeatureOff` reads it by status and code. Every argument placed in a path is encoded. Requests go through the authenticated client to the backend over the hub's rewrite with `cache: "no-store"`. The lists follow the backend's cursor at its maximum page size, and the cache is keyed by tenant, polled for the lists and the open site, and invalidated as a whole on every write.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2026-12-01 | Mike Fullerton | Point vectors 014-015 at the new hook tests; the hooks now have partial test coverage |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Review fixes: 204 deletes through authedRequest, open site polls, focus refetch 'always', voided invalidation, old-slug entries removed |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial ingredient for the ADH Sites phase 8 manager client |
