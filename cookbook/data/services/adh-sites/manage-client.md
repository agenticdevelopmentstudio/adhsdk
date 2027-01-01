---
id: 8d7e497a-7d39-4cff-a094-11d3950ed43a
title: "ADH Sites Manager Client"
type: ingredient
version: 3.1.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Manager and visitor calls on ADH sites, including create, validate and a one-PUT file upload through the hub, with tenant-keyed react-query hooks and mutations."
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

This ingredient is the data layer under the hub's Sites feature: three modules in `@adh-sdk/data/adh-sites`, one server-only module published as `@adh-sdk/data/adh-sites/server`, and one at the root of `@adh-sdk/data`.

- `manage-client.ts` holds the plain calls. The manager's calls address an ecosystem's sites at `/api/ecosystem/sites/<ecosystemId>[/<slug>[/…]]`: list them (every page), create one, check a page document against the catalog without saving it, read one, change its fields, move it to a state, restart its inactivity clock, delete it, read and save the ecosystem's Sites settings, read and change the ecosystem's address handle (`/api/ecosystem/sites/<ecosystemId>/address`), write one data document, delete one data document, upload a file and delete a file. The visitor's call lists the sites an owner's handle shows the caller: signed in at `/api/sites/<owner>`, signed out at the anonymous twin `/api/public/sites/<owner>`. `isSitesFeatureOff` recognises the backend's Sites feature guard in an error, and `siteRefusalCode` reads the backend's refusal code off one.
- `public-site-meta.ts` holds `fetchPublicSiteMeta`, a server read of one site's title, description, visibility, state, address and owning workspace's handle for a public site page's `generateMetadata`. It is always anonymous: it calls the backend directly at `${API_BACKEND_URL}/public/sites/<owner>/<slug>` with no credential and a 30-second revalidate. It is its own entry, `./adh-sites/server`, and is not in the `./adh-sites` barrel, so a client component cannot reach it through the normal import.
- `use-managed-sites.ts` wraps those calls in react-query: the query keys (`adhSitesKeys`), one hook per read (`useManagedSites`, `useManagedSite`, `useSitesSettings`, `useSiteEcosystemAddress`, `useOwnerSites`, and `useManagedSiteFiles`, which reads a site's files through the site reader's `fetchSiteFiles`), a prefetch of one site and its data for a row about to be opened (`usePrefetchManagedSite`), the cache a manager's live site feed reads the site and its data through (`managedSiteFeedCache`), and one hook returning every write (`useAdhSiteMutations`). `useManagedSite` can also answer from a list row already cached while the site's own read is in flight (`frameFromList`), for the panes that only draw the site's frame.
- `wire.ts` holds the wire shapes: `AdhManagedSite`, `AdhSiteLifespan`, `AdhSiteSchedule`, `AdhSitesSettings`, `AdhSiteAddress`, `AdhSiteEcosystemAddress`, `AdhManagedSiteUpdate`, `AdhManagedSiteCreate`, `AdhSiteValidation`, `AdhSiteValidationError`, `AdhSiteFile`, `AdhOwnerSite` and the page types. A site's public address is `/<ecosystem handle>/sites/<site slug>`: the handle names the site's ecosystem, not its workspace (the two are the same word only for a workspace's own ecosystem), and every site the manager or the owner list answers carries it as `address: { ecosystem, site, path }`.
- A file upload is one PUT of the bytes to the hub's upload route, `…/<slug>/uploads?path=/files/<name>`, through `authedUpload` from `@adh-sdk/auth/client`, which follows upload progress and answers the stored file. The bytes pass through the hub's `/api` proxy to the backend, which writes them to storage. A file's bytes are read back by its `id` from the content route, `…/<site>/files/<id>/content` (see the site reader).

Every call but the upload, the signed-out owner list and the server metadata read goes through `authedJson` (from `@adh-sdk/auth/client`, re-exported by `../http`). The signed-out owner list goes through `publicJson`, which sends no bearer, and the metadata read is a plain server `fetch`. The exceptions to `authedJson` are also the three bodiless deletes (a site, a data document, a file), which go through `authedRequest` so a `204 No Content` is a success; either way the call carries the signed-in session and throws a status-carrying error on a refusal. Every path segment is encoded with `encodeURIComponent`, and every request is made with `cache: "no-store"`. The hooks run on the toolkit's own query client (`useToolkitQueryClient`, passed to each hook rather than read from context) and key every entry by the tenant (`useTenantId`), so a sign-in as somebody else never reads the previous account's sites as fresh; the owner list's key also carries whether the reader is signed in, so a sign-in or sign-out re-reads it from the right twin. Every write invalidates only the reads it changed, without waiting for the refetch, and a delete or slug rename first drops the old slug's entries. The upload goes to the same API as every other call, with the bearer.

## Behavioral Requirements

### The calls

- **authed-json**: Every call except the upload MUST be made with `cache: "no-store"`, and a body, when there is one, MUST be sent as JSON. Every call that reads a response body MUST go through `authedJson`, except the signed-out owner list (`publicJson`, **owner-list-signed-out**), the server metadata read (**public-meta-call**) and the upload, which goes through `authedUpload` and reads its answer with `res.json()` (**upload-file**); the three bodiless deletes (`deleteManagedSite`, `clearManagedSiteData`, `deleteManagedSiteFile`) MUST go through `authedRequest`, so a `204 No Content` is a success (`authedJson` throws on a 204).
- **encode-segments**: Every path segment taken from an argument (ecosystem id, slug, owner handle, data key, file id) MUST be encoded with `encodeURIComponent`.
- **read-all-pages**: `fetchManagedSites` and `fetchOwnerSites` MUST read every page: each request asks for `limit=200` through `withV1Query`, passes the previous page's `nextCursor` as `cursor`, and the reads stop at the first page whose `nextCursor` is null or absent. The rows MUST be returned in the backend's order, concatenated; a page with no `sites` field adds no rows. Every page of one list MUST be read through the same reader: `authedJson`, or `publicJson` for the signed-out owner list.
- **list-managed**: `fetchManagedSites(ecosystemId, { state? })` MUST GET `/api/ecosystem/sites/<ecosystemId>`, sending `state` only when it is given. Without `state`, the backend lists the active and inactive sites.
- **create-site**: `createManagedSite(ecosystemId, body)` MUST POST the `AdhManagedSiteCreate` body to `/api/ecosystem/sites/<ecosystemId>` and return the body's `site`. `title` is the one required field; the rest (`slug`, `description`, `themeKey`, `colorMode`, `visibility`, a partial `lifespan`, `templateKey`, `document`) are optional, and without a `slug` the backend derives one from the title.
- **validate-document**: `validateManagedSiteDocument(ecosystemId, document)` MUST POST `{ document }` to `/api/ecosystem/sites/<ecosystemId>/validate` and return the `AdhSiteValidation` answer unchanged: `{ valid }`, plus `errors` (each `{ pointer, code, message }`) and `truncated` when the document fails. The backend lists at most 100 faults and sets `truncated` when it found more.
- **fetch-site**: `fetchManagedSite(ecosystemId, slug)` MUST GET `/api/ecosystem/sites/<ecosystemId>/<slug>` and return the body's `site`.
- **update-site**: `updateManagedSite(ecosystemId, slug, patch)` MUST PATCH the site's path with the patch as the body and return the body's `site`.
- **set-state**: `setManagedSiteState(ecosystemId, slug, state)` MUST POST `{ state }` to the site's `/state` and return the body's `site`.
- **extend-site**: `extendManagedSite(ecosystemId, slug)` MUST POST to the site's `/extend` with no body and return the body's `site`.
- **delete-site**: `deleteManagedSite(ecosystemId, slug)` MUST DELETE the site's path through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **settings-read**: `fetchSitesSettings(ecosystemId)` MUST GET `/api/ecosystem/sites/<ecosystemId>/settings` and return the body's `settings`.
- **settings-save**: `saveSitesSettings(ecosystemId, settings)` MUST PUT the settings to the same path and return the body's `settings`, as saved.
- **site-address**: Every site the manager's calls and the owner list answer MUST carry the address the backend gives it: `address: { ecosystem, site, path }` (`AdhSiteAddress`), where `path` is `/<ecosystem>/sites/<site>` and `ecosystem` is the handle of the site's ecosystem, not of its workspace (the two are the same word only for a workspace's own ecosystem). The client MUST NOT build an address from the workspace slug, and passes `address` through unchanged. `AdhManagedSite.address` is null only when a workspace ecosystem's owner has no slug. `AdhOwnerSite.address` is optional and nullable: a backend older than the ecosystem address sends none, and such a row is served where it was asked for.
- **owner-site-pick**: `ownerSiteAt(sites, owner, slug)` MUST answer `{ site, movedTo }` for the row of an owner's list that `/<owner>/sites/<slug>` names. A slug is unique per ecosystem and a workspace's list holds every ecosystem's sites, so the list can hold the slug twice: among the rows with the slug it MUST pick the one served under `owner` (its `address.ecosystem` equals `owner`, both lower-cased, or it has no `address`), with `movedTo: null`; only when there is none MUST it pick the first row with the slug, with `movedTo` that row's `address.path`. A slug the list does not hold, or an undefined list, MUST answer `{ site: undefined, movedTo: null }`. `ownerSitesBySlug(sites, owner)` MUST return the list with one row per slug, the row `ownerSiteAt` picks, in the list's order. `pathElsewhere(site, owner)` MUST answer the site's `address.path` when its `address.ecosystem` names another handle than `owner` (both lower-cased), and null when it names `owner`, when it has no `address`, or when there is no site.
- **address-read**: `fetchSiteEcosystemAddress(ecosystemId)` MUST GET `/api/ecosystem/sites/<ecosystemId>/address` and return the body's `address`, an `AdhSiteEcosystemAddress`: `{ handle, fromWorkspace, path }`, where `path` is the ecosystem's sites list, `/<handle>/sites`, and `fromWorkspace` is true for a workspace's own ecosystem, whose handle is the workspace's name. The backend gives an ecosystem that has no handle one on this read.
- **address-save**: `saveSiteEcosystemAddress(ecosystemId, handle)` MUST PUT `{ handle }` to the same path and return the body's `address`, as saved; the change moves every site of the ecosystem to `/<handle>/sites/<slug>`. A refusal is the backend's, read with `siteRefusalCode`: 409 `handle_taken` (a workspace or another ecosystem has the handle), and 422 `invalid_handle`, `handle_reserved` or `address_fixed` (a workspace's own ecosystem, named by its workspace).
- **put-data**: `putManagedSiteData(ecosystemId, slug, key, value, format?)` MUST PUT the site's `/data/<key>` (the key encoded as one path segment) through `authedRequest` with the JSON body `{ value }`, or `{ value, format }` when a format is given (`json`, the backend's default, or `markdown`, which needs a string value), writing the whole value as a new revision, and resolve with nothing on any 2xx, a 201 included.
- **clear-data**: `clearManagedSiteData(ecosystemId, slug, key)` MUST DELETE the site's `/data/<key>` through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **delete-file**: `deleteManagedSiteFile(ecosystemId, slug, fileId)` MUST DELETE the site's `/files/<fileId>` through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **upload-file**: `uploadManagedSiteFile(ecosystemId, slug, file, { name?, contentType?, onProgress?, signal? })` MUST send one PUT of `file` through `authedUpload` (from `@adh-sdk/auth/client`) to the hub's upload route, `/api/ecosystem/sites/<ecosystemId>/<slug>/uploads?path=<encoded "/files/<name ?? file.name>">`, every segment encoded, with the content type as the PUT's `Content-Type`: the option when given, else `file.type`, or `application/octet-stream` when the file has no type. It MUST pass `onProgress` and `signal` to `authedUpload`, MUST make no other request (no start call, no PUT to a storage host, no complete call), and MUST return the answer's `file`, an `AdhSiteFile`, for a 201 (a new path) and a 200 (a replaced one) alike. `authedUpload` carries the bearer, sends the path to the configured API base as `apiUrl` does, refreshes a token that has expired or is about to before sending, and on a 401 runs the one refresh and the one retry.
- **upload-no-cleanup**: When the PUT fails, is refused or is aborted, `uploadManagedSiteFile` MUST rethrow the error unchanged (a refusal is an `AuthHttpError` carrying the status and the backend's code, an abort a `DOMException` named `AbortError`) and MUST NOT send a clean-up request: the server discards a failed upload's pending file and its object itself.
- **refusal-code**: `siteRefusalCode(err)` MUST return the error's `code` when it is a string (for example `slug_taken` or `file_too_large`), and undefined for an error with no code, a plain `Error`, `null` or `undefined`.
- **owner-list**: `fetchOwnerSites(owner, signedIn = isSiteReaderSignedIn())` MUST, when `signedIn` is true, GET `/api/sites/<owner>` through `authedJson` with no `state`, every page, returning the active sites the caller may see and the inactive sites of ecosystems the caller manages. The default MUST be the site reader's own `isSiteReaderSignedIn()` (`./site-client`): true only in a browser holding an access token.
- **owner-list-signed-out**: When `signedIn` is false, `fetchOwnerSites` MUST GET the anonymous twin `/api/public/sites/<owner>` through `publicJson` (from `@adh-sdk/auth/client`), every page, with no `state` and no `Authorization` header; the backend answers only the owner's active public sites.
- **feature-off**: `isSitesFeatureOff(err)` MUST read the thrown error's `status` (through `httpStatus`) and `code` properties, and MUST be true only for status 404 with code `feature_not_enabled` or status 403 with code `feature_removed`, and false for any other error, a plain `Error`, or `null`.
- **errors-propagate**: The calls MUST NOT catch errors: a refusal or network failure rejects the returned promise with the error `authedJson`, `publicJson`, `authedRequest` or `authedUpload` throws.

### The server metadata read

- **public-meta-entry**: `fetchPublicSiteMeta` MUST be exported only from its own entry, `@adh-sdk/data/adh-sites/server` (`src/adh-sites/public-site-meta.ts`), never from the `@adh-sdk/data/adh-sites` barrel, and MUST import nothing but types, so its bundle carries no client module.
- **public-meta-type**: The entry MUST export the answer's type, `AdhPublicSiteMeta` (`Pick<AdhSiteRecord, "title" | "description" | "visibility" | "state">` plus `address: AdhSiteAddress | null` and `owner: string | null`, the handle of the workspace the site belongs to, null when the answer names none), so a caller can name what `fetchPublicSiteMeta` resolves.
- **public-meta-backend**: `fetchPublicSiteMeta(owner, slug)` MUST read `API_BACKEND_URL` from the environment, trimmed and with any trailing slashes stripped; when it is unset or empty it MUST throw an `Error` naming `API_BACKEND_URL` and make no request.
- **public-meta-call**: It MUST make one `fetch` of `<backend>/public/sites/<owner>/<slug>`, each segment encoded with `encodeURIComponent`, with no `Authorization` header and no credentials, and with Next's `next: { revalidate: 30 }`.
- **public-meta-answer**: On a 2xx it MUST return `{ title, description, visibility, state, address }` from the body's `site`, a missing description read as `null`. A missing `address` (a backend older than migration 0341) MUST read as `null`; otherwise it is the site's address now, which is not the path asked for when the site was asked for by an old workspace address or a handle the ecosystem gave up, and the page redirects to it. On a 404 it MUST return `null` (no such site, or none this anonymous request may see, which the backend does not tell apart). On any other status it MUST throw an `Error` whose message holds the status ("Failed to fetch site: <status>").

### The hooks

- **query-keys**: `adhSitesKeys` MUST put every key under `all` (`["adh-sites"]`), followed by the tenant: `managed(tenant, ecosystemId, state = null)`, `managedAll(tenant, ecosystemId)` (the prefix of every `managed` key of the ecosystem, whatever its state), `site(tenant, ecosystemId, slug)`, `settings(tenant, ecosystemId)`, `address(tenant, ecosystemId)`, `owner(tenant, owner, signedIn?)`, each adding its kind and arguments (`owner` without `signedIn` MUST be `["adh-sites", tenant, "owner", owner]`, the prefix of both signed-in twins' keys, so a caller can invalidate or read either), `ownerAll(tenant)` (`["adh-sites", tenant, "owner"]`, the prefix of every owner list), and `files(tenant, ecosystemId, slug)`, `data(tenant, ecosystemId, slug)` and `logs(tenant, ecosystemId, slug)`, which MUST be `site(tenant, ecosystemId, slug)` plus `"files"`, `"data"` or `"logs"` so each sits under the site's key (`[...logs(...), stream]` holds one stream's lines). A hook given an undefined argument MUST key its entry with an empty string in that place.
- **toolkit-client**: Every hook MUST run on the client from `useToolkitQueryClient`, passed explicitly to `useQuery` or `useMutation`, and every read MUST be keyed by `useTenantId`.
- **managed-list-hook**: `useManagedSites(ecosystemId, state?)` MUST read `fetchManagedSites` under `managed(tenant, ecosystemId, state ?? null)`, be enabled only when `ecosystemId` is given, refetch every 30 seconds, and refetch on every window focus (`refetchOnWindowFocus: 'always'`, because the toolkit client's 5-minute `staleTime` would otherwise skip a focus re-read).
- **site-hook**: `useManagedSite(ecosystemId, slug)` MUST read `fetchManagedSite` under `site(...)`, enabled only when both are given, and poll like the lists: every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`), since the list polls use other keys and never refresh an open site.
- **site-frame-from-list**: `useManagedSite(ecosystemId, slug, { frameFromList: true })` MUST, until the site's own read lands, answer with the site's row from any list of that ecosystem already in the cache (any state filter, found under the `[...all, tenant, "managed", ecosystemId]` prefix), flagged `isPlaceholderData`; with no cached row it answers nothing until the read lands. A list row carries no `document`, so only a caller that draws the site's frame (its name, state and buttons) MAY ask for it, never one that seeds an editor from the document. Without the option there is no placeholder.
- **site-prefetch**: `usePrefetchManagedSite(ecosystemId)` MUST return a function of a slug that warms `useManagedSite`'s entry through the shared `prefetchQueryQuietly` (query-cache) on the same `site(tenant, ecosystemId, slug)` key with `fetchManagedSite`, and the site's data the same way on `data(tenant, ecosystemId, slug)` with `fetchSiteData({ kind: "manager", ecosystemId, slug })`, so an entry still fresh is not read again, a failed read is not retried, and a failure leaves no errored entry for the site view to open on. It MUST do nothing while `ecosystemId` or the slug is empty. The Sites rail calls it when a site's row is hovered or focused.
- **feed-cache**: `managedSiteFeedCache(client, tenant, { ecosystemId, slug })` MUST return a `SiteFeedCache` on the keys `site(tenant, ecosystemId, slug)` and `data(tenant, ecosystemId, slug)`: each slot's `read()` MUST answer through `client.fetchQuery` with `fetchManagedSite` or `fetchSiteData({ kind: "manager", ecosystemId, slug })`, so a fresh entry is served without a request; each slot's `fetch()` MUST make the read itself and `setQueryData` its answer under the key before returning it; `dataChanged()` MUST invalidate the data key exactly with `refetchType: "none"`, marking it stale without a refetch. A data read that was in flight when `dataChanged()` was called answers with what came before the change, so it MUST NOT clear that mark: the data slot's `fetch()` MUST then return its answer without writing it, and its `read()` MUST invalidate the key again after `fetchQuery` has written it. It MUST take the client and tenant as arguments, not read them from context.
- **settings-hook**: `useSitesSettings(ecosystemId)` MUST read `fetchSitesSettings` under `settings(...)`, enabled only when `ecosystemId` is given.
- **address-hook**: `useSiteEcosystemAddress(ecosystemId)` MUST read `fetchSiteEcosystemAddress` under `address(...)`, enabled only when `ecosystemId` is given. It is a manager's read: the backend refuses anybody else.
- **owner-hook**: `useOwnerSites(owner)` MUST read `isSiteReaderSignedIn()` on each render and call `fetchOwnerSites(owner, signedIn)` under `owner(tenant, owner, signedIn)`, so a sign-in re-reads the signed-in list rather than serving the anonymous one as fresh. It MUST be enabled only when `owner` is given, refetch every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`), and need no workspace provider above it: signed out, `useTenantId` answers null and the hook still reads, as on a visitor's page.
- **signed-in-hook**: `useSiteReaderSignedIn()` MUST answer `isSiteReaderSignedIn()` through `useSyncExternalStore` with a server snapshot of `false`, so the server and the hydrating render both answer false and markup drawn from it hydrates without a mismatch; after hydration it MUST answer the browser's real state. Markup that depends on the token MUST read this hook, never `isSiteReaderSignedIn()` during render.
- **files-hook**: `useManagedSiteFiles(ecosystemId, slug)` MUST read `fetchSiteFiles({ kind: "manager", ecosystemId, slug })` under `files(...)`, enabled only when both are given, refetch every 10 minutes (`SITE_FILES_REFETCH_MS`) and on every window focus (`refetchOnWindowFocus: 'always'`), so a file another client (the CLI, an agent, a second tab) uploaded, replaced or deleted while the list was open is shown. A file's bytes are read by its `id` from the content route, an address that does not expire.
- **mutations**: `useAdhSiteMutations(ecosystemId)` MUST return these mutations, each calling its plain call with the hook's ecosystem:
  - `create` (the `AdhManagedSiteCreate` body, resolving with the new site);
  - `update` (`{ slug, patch }`);
  - `setState` (`{ slug, state }`);
  - `extend` (`{ slug }`);
  - `remove` (`{ slug }`);
  - `saveSettings` (the settings);
  - `saveAddress` (`{ handle }`, calling `saveSiteEcosystemAddress` and resolving with the address as saved);
  - `clearData` (`{ slug, key }`);
  - `putData` (`{ slug, key, value, format? }`, calling `putManagedSiteData`);
  - `uploadFile` (`{ slug, file, name?, contentType?, onProgress?, signal? }`, resolving with the stored file);
  - `deleteFile` (`{ slug, fileId }`).
- **invalidate-targeted**: Each mutation MUST, on success, invalidate only the reads it changed, and never `adhSitesKeys.all`: `create` the ecosystem's lists (`managedAll`) and every owner list (`ownerAll`); `update` the site's own key exactly (or, on a slug rename, **forget-old-slug** instead), then `managedAll` and `ownerAll`; `setState` the site's key exactly, `managedAll` and `ownerAll`; `extend` the site's key exactly and `managedAll`; `remove` (after **forget-old-slug**) `managedAll` and `ownerAll`; `saveSettings` `settings(...)` exactly; `saveAddress` `address(...)` exactly, `managedAll`, every site key of the ecosystem exactly (a five-segment `["adh-sites", tenant, "site", ecosystemId, slug]` key, none of the data, logs or files under it) and `ownerAll`; `clearData` and `putData` the slug's `data(...)` exactly; `uploadFile` and `deleteFile` the slug's `files(...)` exactly. A site key invalidated exactly MUST leave its data, logs and files entries as they are. A failed mutation MUST invalidate nothing. The invalidation MUST NOT be returned from `onSuccess` (it is `void`ed): react-query awaits a returned promise before settling the write, so the write settles first and the reads refetch after.
- **forget-old-slug**: On success, `remove` MUST first `removeQueries` the deleted slug's `site(tenant, ecosystemId, slug)` key, and `update` MUST do the same for the old slug when the patch changes the slug (`patch.slug` given and different). Removal is by prefix, so the slug's data, logs and files entries go with it (`site(...)` plus `"data"` or `"logs"`, keyed by `SiteDataPane` in [adhsdk.ingredient.adh-sites](cookbook:c476a083-02a4-44ae-ba3e-2544f7dfb3ee) under this key on purpose, and `files(...)`, which is `site(...)` plus `"files"`); otherwise the invalidation would refetch them into a 404.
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
| adh-sites-manage-client-010 | owner-list, read-all-pages | `fetchOwnerSites("acme")` with a token held, first page `nextCursor: "n"` | GET `/api/sites/acme?limit=200` then `…?limit=200&cursor=n`; slugs `["a", "b"]` ("reads the visitor list by handle, following its cursor") |
| adh-sites-manage-client-011 | feature-off | thrown errors with `status` 404 and `code` `feature_not_enabled`; `status` 403 and `code` `feature_removed` | `true`; `true` ("is true for 404 feature_not_enabled", "is true for 403 feature_removed") |
| adh-sites-manage-client-012 | feature-off | thrown errors with `status`/`code` 404 `site_not_found` and 403 `feature_not_enabled`; `new Error("boom")`; `null` | `false` for each ("is false for any other refusal") |
| adh-sites-manage-client-013 | delete-site, clear-data, authed-json | `deleteManagedSite("eco_1", "status")` and `clearManagedSiteData("eco_1", "status", "k")`, each answered `204` with an empty body | both resolve `undefined`; neither throws the `authedJson` 204 error ("deleteManagedSite and clearManagedSiteData resolve on a 204") |
| adh-sites-manage-client-014 | forget-old-slug, invalidate-targeted | `remove.mutate({ slug: "status" })` succeeds; `update.mutate({ slug: "status", patch: { slug: "board" } })` succeeds; `update.mutate({ slug: "status", patch: { title: "T" } })` succeeds | the first two `removeQueries` `site(tenant, ecosystemId, "status")` (taking its `"data"`, `"logs"` and `"files"` entries) before invalidating `managedAll(tenant, "eco_1")` and `ownerAll(tenant)`, and never `["adh-sites"]`, leaving another site's entry fresh; the third invalidates `site(tenant, "eco_1", "status")` exactly, leaving its `"data"` and `"logs"` entries fresh; each mutation settles without waiting for the refetch (use-managed-sites.test.tsx "the writes") |
| adh-sites-manage-client-015 | managed-list-hook, site-hook, owner-hook | `useManagedSites`, `useManagedSite` and `useOwnerSites` options | each sets `refetchInterval: 30000` and `refetchOnWindowFocus: 'always'`; `useSitesSettings` sets neither (use-managed-sites.test.tsx "the reads poll every 30 s", "the reads re-read on every focus") |
| adh-sites-manage-client-016 | create-site | `createManagedSite("eco_1", { title: "Status", slug: "status", templateKey: "status-board", lifespan: { inactiveAfterMinutes: 60 } })` answered 201 `{ site }` | one POST `/api/ecosystem/sites/eco_1` with that body; returns the site (manage-client-create.test.ts "POSTs the body to the ecosystem and returns the site of the 201") |
| adh-sites-manage-client-017 | validate-document | `validateManagedSiteDocument("eco_1", { schemaVersion: 1, root: [], elements: {} })` answered `{ valid: true }` | POST `/api/ecosystem/sites/eco_1/validate` with `{ document }`; resolves `{ valid: true }` ("POSTs { document } and returns a valid answer") |
| adh-sites-manage-client-018 | validate-document | the same call answered `{ valid: false, errors: [{ pointer: "/elements/hero", code: "unknown_element", message: "No such element" }], truncated: true }` | resolves with that answer unchanged ("returns the faults of an invalid answer") |
| adh-sites-manage-client-019 | delete-file | `deleteManagedSiteFile("eco_1", "status", "file_1")` | DELETE `/api/ecosystem/sites/eco_1/status/files/file_1` ("DELETEs the file by id") |
| adh-sites-manage-client-020 | upload-file | `uploadManagedSiteFile("eco_1", "status", file)`, `file` a `logo.png` of type `image/png`, answered 201 `{ file }` | one PUT to `/api/ecosystem/sites/eco_1/status/uploads?path=%2Ffiles%2Flogo.png` with `Content-Type: image/png`, `Authorization: Bearer tok` and the File as the body, no `fetch`; returns the answer's file (manage-client-upload.test.ts "sends one PUT of the File to the upload route with the bearer and its type") |
| adh-sites-manage-client-021 | upload-file | `uploadManagedSiteFile("eco 1", "st/atus", new File(["12345"], "raw"), { name: "a b.bin" })`; an untyped file with neither `contentType` | PUT to `/api/ecosystem/sites/eco%201/st%2Fatus/uploads?path=%2Ffiles%2Fa%20b.bin`; `Content-Type: application/octet-stream` ("names the file by `name` and encodes the path and every segment", "falls back to application/octet-stream with neither") |
| adh-sites-manage-client-022 | upload-no-cleanup | the PUT answered 413 `file_too_large`; 409 `site_not_active` | rejects with an `AuthHttpError` of that status and code; one request in all, no DELETE (manage-client-upload.test.ts "surfaces a %i %s as AuthHttpError with the code, and sends no DELETE") |
| adh-sites-manage-client-023 | upload-file, upload-no-cleanup | progress events (2, 5) then (5, 5), then a 201; the signal aborts mid-upload | `onProgress` called with `[2, 5]` then `[5, 5]`; rejects with `name` `AbortError` and no `fetch` ("passes progress events to onProgress", "rejects with an AbortError when the signal aborts") |
| adh-sites-manage-client-024 | refusal-code | refusals 409 `slug_taken` and 413 `file_too_large`; `new Error("boom")`, `null`, `undefined` | `"slug_taken"`, `"file_too_large"`; undefined for each of the rest ("reads the backend's code off a refusal", "is undefined for an error with no code") |
| adh-sites-manage-client-025 | upload-file | `configureApiBase("https://api.example")`, then an upload | the PUT goes to `https://api.example` and to no other host (manage-client-upload.test.ts "sends the PUT to the configured API base and to no other host") |
| adh-sites-manage-client-029 | owner-list-signed-out, read-all-pages | `fetchOwnerSites("acme", false)`, first page `nextCursor: "n"` | `publicJson` twice: `/api/public/sites/acme?limit=200` then `…?limit=200&cursor=n`, neither with an `Authorization` header; slugs `["a", "b"]` (owner-sites-visitor.test.ts "reads the public twin through publicJson, every page, with no bearer") |
| adh-sites-manage-client-030 | owner-list, owner-list-signed-out | `fetchOwnerSites("acme")` with no token; then with token `tok` | GET `/api/public/sites/acme?limit=200` through `publicJson`; then GET `/api/sites/acme?limit=200` with `Authorization: Bearer tok` and no `publicJson` call ("defaults to signed out when this browser holds no token", "reads the signed-in list through authedJson, with the bearer, as before") |
| adh-sites-manage-client-031 | owner-list-signed-out, encode-segments | `fetchOwnerSites("a b", false)` | GET `/api/public/sites/a%20b?limit=200` ("encodes the handle") |
| adh-sites-manage-client-032 | query-keys, owner-hook | `adhSitesKeys.owner(null, "acme", false)` and `(null, "acme", true)` | the two keys differ, and both start with `["adh-sites"]` ("differs by the signed-in state, so a sign-in refetches, and stays under `all`") |
| adh-sites-manage-client-033 | public-meta-backend, public-meta-call, public-meta-answer | `API_BACKEND_URL=" https://backend.test/ "`; `fetchPublicSiteMeta("a b", "my site")` answered 200 `{ site }`; a site whose description is null | one fetch of `https://backend.test/public/sites/a%20b/my%20site` with `next: { revalidate: 30 }`, no `Authorization` and no `credentials`; resolves `{ title, description, visibility, state }`; a null description stays null (public-site-meta.test.ts "maps a 200 to the site's title, description, visibility and state", "calls the anonymous twin on the trimmed backend, with no credential and a 30 s revalidate", "keeps a null description null") |
| adh-sites-manage-client-034 | public-meta-answer, public-meta-backend | answered 404; answered 500; `API_BACKEND_URL` empty | resolves `null`; rejects with a message holding `500`; rejects with a message naming `API_BACKEND_URL` and makes no fetch ("answers null on a 404", "throws on a 500", "throws without API_BACKEND_URL, and asks nothing") |
| adh-sites-manage-client-035 | query-keys | `adhSitesKeys.owner(null, "acme")` | `["adh-sites", null, "owner", "acme"]`, the prefix of `owner(null, "acme", false)` and `owner(null, "acme", true)` (owner-sites-visitor.test.ts "without the signed-in state is the prefix of both twins, so the two-argument form still invalidates") |
| adh-sites-manage-client-036 | signed-in-hook | a browser holding a token; the hook rendered to a string, then hydrated | the server HTML says signed out; hydration reports no recoverable error, then the hook answers true; with no token it stays false (site-reader-signed-in.test.tsx) |
| adh-sites-manage-client-037 | public-meta-type | `fetchPublicSiteMeta`'s return type | `Promise<AdhPublicSiteMeta \| null>` (public-site-meta.test.ts "is exported as the type the read answers, so a caller can name it") |
| adh-sites-manage-client-038 | address-read | `fetchSiteEcosystemAddress("eco_1")` answered `{ address: { handle: "acme-docs", fromWorkspace: false, path: "/acme-docs/sites" } }` | GET `/api/ecosystem/sites/eco_1/address`; resolves that address (manage-client.test.ts "fetchSiteEcosystemAddress reads it") |
| adh-sites-manage-client-039 | address-save | `saveSiteEcosystemAddress("eco_1", "acme-docs")` answered with the same address | PUT `/api/ecosystem/sites/eco_1/address` with `{ handle: "acme-docs" }`; resolves the address ("saveSiteEcosystemAddress puts the handle") |
| adh-sites-manage-client-040 | address-hook, query-keys | `useSiteEcosystemAddress(undefined)`, then `useSiteEcosystemAddress("eco_1")` | the first stays idle and asks nothing; the second GETs `/api/ecosystem/sites/eco_1/address` once and answers `{ handle: "acme-docs", fromWorkspace: false, path: "/acme-docs/sites" }` (use-managed-sites.test.tsx "useSiteEcosystemAddress reads the handle, and asks nothing until it has an ecosystem") |
| adh-sites-manage-client-041 | mutations, address-save | `saveAddress.mutateAsync({ handle: "acme-guides" })` | one PUT to `/api/ecosystem/sites/eco_1/address` with `{ handle: "acme-guides" }`; resolves the address as saved ("saveAddress PUTs the handle and answers the address as saved") |
| adh-sites-manage-client-042 | public-meta-answer | `fetchPublicSiteMeta("acme", "status")` answered 200 with a site whose `address` is `{ ecosystem: "acme-docs", site: "status", path: "/acme-docs/sites/status" }`; then a site with no `address` | the first resolves with `address` equal to that object; the second with `address: null` (public-site-meta.test.ts "maps a 200 to the site's title, description, visibility, state and address", "answers a null address when the backend sends none") |
| adh-sites-manage-client-043 | owner-site-pick | `ownerSiteAt` over a list holding `docs` under `acme-docs` and under `acme`, asked as `acme` (either order, and as `Acme`, and a row whose address names `Acme` asked as `acme`); then over a list holding it only under `acme-docs`; then a row with no `address`; then a slug not held and an undefined list | the `acme` row with `movedTo: null`; the `acme-docs` row with `movedTo: "/acme-docs/sites/docs"`; the row with `movedTo: null`; `{ site: undefined, movedTo: null }` (owner-site-pick.test.ts "ownerSiteAt") |
| adh-sites-manage-client-044 | owner-site-pick | `ownerSitesBySlug` over `docs`@`acme-docs`, `docs`@`acme`, `status`@`acme-status`, `status`@`acme-other`, as `acme` | `docs`@`acme`, then `status`@`acme-status` (owner-site-pick.test.ts "ownerSitesBySlug") |
| adh-sites-manage-client-045 | public-meta-type, public-meta-answer | `fetchPublicSiteMeta("acme", "status")` answered 200 with a site whose `owner` is `{ kind: "customer", handle: "acme" }`; then a site with no `owner`; then one whose `owner` is `{ kind, id }` | `owner: "acme"`; `owner: null`; `owner: null` (public-site-meta.test.ts "maps a 200 to the site's title, description, visibility, state and address", "answers a null owner when the backend names no handle") |
| adh-sites-manage-client-046 | owner-site-pick | `pathElsewhere` for a row at `acme-docs`, a row at `Acme`, and a row at `acme` asked as `ACME`, each asked as `acme` unless named; then a row with no `address`; then `null` | `"/acme-docs/sites/docs"`, then `null` for every other (owner-site-pick.test.ts "pathElsewhere") |
| adh-sites-manage-client-047 | site-frame-from-list | the cache holds `managed(tenant, "eco_1", "active")` with a `status` row and no `site(tenant, "eco_1", "status")` entry; `useManagedSite("eco_1", "status", { frameFromList: true })`, then the same without the option, then with the option for a slug no list holds | the first answers the `status` row with `isPlaceholderData: true` until `fetchManagedSite` resolves, then the site with `isPlaceholderData: false`; the second and third answer no data until the read lands |
| adh-sites-manage-client-048 | site-prefetch, query-keys | `usePrefetchManagedSite("eco_1")("status")`, then `useManagedSite("eco_1", "status")` mounted while the prefetched entry is fresh; `usePrefetchManagedSite(undefined)("status")` | one GET `/api/ecosystem/sites/eco_1/status`, cached under `site(tenant, "eco_1", "status")`, and one GET of its `/data`, cached under `data(tenant, "eco_1", "status")`, and the hook answers it without a second GET; the undefined ecosystem sends nothing |
| adh-sites-manage-client-049 | site-prefetch | `usePrefetchManagedSite("eco_1")("broken")` where the site read answers 500 | one GET `/api/ecosystem/sites/eco_1/broken`, no retry, and no entry left under `site(tenant, "eco_1", "broken")` |
| adh-sites-manage-client-050 | invalidate-targeted | `clearData.mutate({ slug: "status", key: "k" })` succeeds | `data(tenant, "eco_1", "status")` is invalidated; the site's own entry, its `"logs"` entry and the ecosystem's list are not |
| adh-sites-manage-client-051 | invalidate-targeted | `saveAddress.mutate({ handle: "acme-guides" })` succeeds | every site entry of the ecosystem (`site(tenant, "eco_1", "status")` and another slug's) is invalidated, none of their `"data"` entries is, and the list refetches |
| adh-sites-manage-client-052 | feed-cache | `managedSiteFeedCache(client, tenant, { ecosystemId: "eco_1", slug: "status" })` while `site(...)` and `data(...)` hold fresh entries: `site.read()`, `data.read()`, then `data.fetch()`, then `dataChanged()` | the two reads answer from the entries with no request; the fetch sends one GET of `/data` and its answer is now the `data(...)` entry; `dataChanged()` leaves the entry stale and sends no request |
| adh-sites-manage-client-053 | feed-cache | The data slot's `fetch()` with `/data` held open, `dataChanged()`, then `/data` answers (test: "a fresh read that began before the change does not write its older answer over it"); and the same with no change (test: "a fresh read with no change meanwhile writes its answer back") | the first returns the answer and leaves the `data(...)` entry invalidated, with its old value; the second writes the answer to the entry and leaves it fresh |
| adh-sites-manage-client-054 | feed-cache | The data slot's `read()` on an empty entry with `/data` held open, `dataChanged()`, then `/data` answers (test: "a cached read that began before the change leaves the entry marked stale") | the `data(...)` entry is invalidated after the read lands |
| adh-sites-manage-client-055 | put-data, encode-segments | `putManagedSiteData("eco_1", "status", "a/b", { done: 3, total: 9 })`, then `putManagedSiteData("eco_1", "status", "notes", "# Notes", "markdown")` (manage-client.test.ts "putManagedSiteData puts the whole value at the encoded data key" and "sends the markdown format with a Markdown value") | PUT `/api/ecosystem/sites/eco_1/status/data/a%2Fb` with body `{ value: { done: 3, total: 9 } }`; PUT `/api/ecosystem/sites/eco_1/status/data/notes` with body `{ value: "# Notes", format: "markdown" }` |
## Edge Cases

- A list page without a `sites` field adds no rows; a page without `nextCursor` ends the read like `nextCursor: null`.
- A list with many pages makes one request per page, in sequence; there is no upper bound on the number of pages.
- A failure on any page rejects the whole list; the rows already read are discarded.
- `state` and `cursor` left undefined are not sent; `withV1Query` drops them.
- An ecosystem id, slug, handle, data key or file id holding `/`, a space or another reserved character is encoded, so it stays one segment.
- `isSitesFeatureOff` checks status and code together: a 403 `feature_not_enabled` or a 404 with another code is not the guard.
- A create body may carry a `templateKey`, a `document`, both or neither; the client sends what it is given and the backend decides.
- An upload that fails, is refused or is aborted sends no clean-up request: the server discards the pending file and its object, so nothing is left holding one of the site's file slots.
- An upload to a path that already holds a file replaces it: the answer is a 200 rather than a 201, and the stored file has a new `id`.
- A file's name is placed under `/files/` as it is. The backend refuses a path it cannot use (`invalid_file_path`), a file over its limit (`file_too_large`), a site over its quota (`quota_exceeded`) or file count (`too_many_files`), and a site that is not active (`site_not_active`); `siteRefusalCode` reads each code for the caller.
- `authedUpload` reports `body.size` as the total when the browser cannot compute the event's total, and refreshes a token that has expired, or expires within a minute, before it sends, so an expired session does not send the body twice.
- The files read uses the site reader's call, which reads an unavailable storage service (503 `storage_unavailable`) as no files.
- A site asked for by an old address (the workspace's handle, or a handle its ecosystem gave up) is answered with the address it has now, which names another ecosystem than the one asked; the client does not follow it, and the caller redirects to `address.path`.
- A site slug is unique within its ecosystem, not across a workspace's ecosystems, so a workspace's handle can answer two sites of the same slug; read a site by its own `address.ecosystem`.
- `address` is a reserved site slug, because `/api/ecosystem/sites/<ecosystemId>/address` is the address route.
- A hook given an undefined argument stays disabled.
- A mutation made before the ecosystem is known throws before any request, and react-query reports that as the mutation's error.
- A successful write invalidates only the current tenant's reads it changed: a state change re-reads the site's record and the lists, not its data, logs or files; a cleared key re-reads only that site's data.
- A new address changes every site's `address` at once, so it invalidates every site record of the ecosystem, found by the key's shape (five segments), rather than one.
- A stream event that changes a key marks the cached data stale without re-reading it, so a burst of events never sends a burst of reads; an open Data topic re-reads on its next mount or focus.
- The two list hooks and the single-site hook refetch every 30 seconds while mounted, so a state change made by the backend's sweep shows without a reload; the files read refetches every 10 minutes, inside its URLs' 15-minute life, so an open card's thumbnails never answer 403; the settings read does not poll.
- The toolkit query client sets a 5-minute `staleTime`, so a plain `refetchOnWindowFocus: true` would skip the focus re-read for five minutes after a fetch; the list, site and files hooks use `'always'`.
- A delete answered `204 No Content` is a success; `authedJson` would throw on it, so the three deletes use `authedRequest`.
- A successful write settles before the invalidation's refetches finish; a refetch that fails afterwards does not turn the write into a failure.
- After a delete, or a rename of the slug, the old slug's site, data, logs and files entries are removed rather than invalidated, so no read refetches a site that no longer answers at that slug.
- A site's files entry is keyed `files(tenant, ecosystemId, slug)`, which is the site's key plus `"files"`, so removing the old slug's site key takes it too and the invalidation never refetches the old slug's files into a 404.
- The owner list's signed-in state is read once per call: a list read signed out follows every page through `publicJson`, even if a token arrives midway, and the hook's next read (under the signed-in key) re-reads the signed-in list.
- On the server `isSiteReaderSignedIn()` is false (no `window`), so a `fetchOwnerSites` made there with the default reads the anonymous twin.
- Signed out, the owner list holds only the owner's active public sites; signed in, it can also hold inactive sites of ecosystems the caller manages, and the caller filters what it shows.
- `fetchPublicSiteMeta` answers `null` for a site that exists but is not public, even when the visitor could see it signed in: the server read carries no viewer identity, and the page body reads the site again in the browser as the visitor.
- `API_BACKEND_URL` with surrounding spaces or a trailing slash (`" https://x/ "`) is trimmed, so the request path never doubles the slash.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `ecosystemId` | `string` | required | The ecosystem whose sites a manager call addresses; the hooks take `string \| undefined` and stay off until it is given |
| `slug` | `string` | required | The site within the ecosystem |
| `frameFromList` | `boolean` | `false` | `useManagedSite` only: answer from a cached list row, flagged `isPlaceholderData`, until the site's own read lands |
| `owner` | `string` | required | The owner handle whose visitor list to read |
| `handle` | `string` | required | `saveSiteEcosystemAddress` and the `saveAddress` mutation only: the ecosystem's new handle in its sites' addresses |
| `signedIn` | `boolean` | `isSiteReaderSignedIn()` | `fetchOwnerSites` only: read the signed-in list (`true`) or the anonymous twin (`false`) |
| `state` | `"active" \| "inactive" \| "archived"` | none | `fetchManagedSites` and `useManagedSites` only: list one state |
| `name` | `string` | `file.name` | `uploadManagedSiteFile` only: the file name placed under `/files/` |
| `onProgress` | `(loaded: number, total: number) => void` | none | `uploadManagedSiteFile` only: follows the PUT |
| `signal` | `AbortSignal` | none | `uploadManagedSiteFile` only: aborts the PUT |

`fetchPublicSiteMeta(owner, slug)` reads `API_BACKEND_URL` from the server's environment (each Vercel project, and `.env.local` locally, e.g. `http://localhost:8080`).

Fixed values in source: the metadata read's revalidate period (30 seconds); the page size (200, `SITES_PAGE_LIMIT`, the backend's maximum); the refetch period of the lists and the open site (30 seconds, `SITES_LIST_REFETCH_MS`); and the refetch period of a site's files (10 minutes, `SITE_FILES_REFETCH_MS`, so a change another client made shows; a file's content address does not expire). The browser routes reach the backend through the hub's `/api/:path*` rewrite; the server metadata read calls the backend directly at `API_BACKEND_URL`, without the `/api` prefix; the upload goes through the same rewrite. The hub's proxy must accept a body as large as the backend's file size cap (`proxyClientMaxBodySize` in the hub's `site/site.json`).

## Deep Linking

Not applicable: this client defines no app URL; it calls backend API routes.

## Localization

Not applicable: the client renders no text. Its one message of its own, "No ecosystem for this site yet", is an English literal carried on a thrown error; the upload's errors are `authedUpload`'s.

## Accessibility Options

Not applicable: this client renders no UI.

## Feature Flags

Not applicable: the client reads no flag. `isSitesFeatureOff` recognises the backend's feature guard in an error; the guard itself is the backend's.

## Analytics

Not applicable: the client emits no events.

## Privacy

- **Data collected**: None. The client collects nothing of its own; a file a manager uploads is sent where the manager chose to put it.
- **Storage**: The reads are held in memory in the toolkit's react-query cache, keyed by tenant; nothing is written to storage by this client.
- **Transmission**: Every call but the signed-out owner list and the server metadata read is an authenticated request to the backend's Sites routes, through `authedJson`, `authedRequest` or, for the upload, `authedUpload`; every call but the upload is made with `cache: "no-store"` so no response is kept by the browser's HTTP cache. The upload's PUT carries the bearer to the hub's upload route, so a file's bytes pass through the hub's `/api` proxy to the backend, which stores them; nothing is sent to a storage origin from the browser. A listed file carries no URL: its bytes are read by `id` from the content route, with the bearer unless the site is public and active. The signed-out owner list goes through `publicJson` with no bearer, and the server metadata read calls the backend from the server with no credential, so neither carries any identity.
- **Retention**: Not applicable. Deleting a site, a data document or a file is the backend's act; the client only asks for it.

## Logging

Not applicable: the client contains no logging call; failures reach the caller as rejected promises and react-query errors.

## Platform Notes

- **SwiftUI**: Write the calls as `async throws` functions on a `SitesClient` over `URLSession` with `URLRequest.cachePolicy = .reloadIgnoringLocalCacheData`, encoding segments with `addingPercentEncoding(withAllowedCharacters: CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/")))`, and a `while let cursor` loop for every page. Do the upload as one PUT to the upload route with `URLSession.upload(for:fromFile:)`, with the bearer as every other call carries it, following progress through `URLSessionTaskDelegate.urlSession(_:task:didSendBodyData:totalBytesSent:totalBytesExpectedToSend:)`, and cancel it through the surrounding `Task`. Expose the reads from an `@Observable` store keyed by account, with a `Task` that re-reads the lists and the open site every 30 seconds while a view is on screen (`.task` with `Task.sleep(for: .seconds(30))`) and on `scenePhase` becoming active; each write reloads every list, and a delete or slug rename first drops the old slug's cached site, data, logs and files. Treat any 2xx, a 204 with no body included, as a delete's success.
- **Compose**: Write the calls as `suspend` functions on a Retrofit or Ktor client, with path parameters left to Retrofit's default `@Path` encoding, and a loop over `nextCursor`. Do the upload as one PUT to the upload route on the same authenticated client, wrapping the `RequestBody` to report bytes written, and cancel it with the coroutine. Expose the reads as `StateFlow`s from a `ViewModel` keyed by account (or `Flow`s through a cache such as Store), re-read every 30 seconds with a `repeatOnLifecycle(STARTED)` loop, the open site included; each write triggers a refresh of every Sites flow, and a delete or slug rename first evicts the old slug's site, data, logs and files. Declare the deletes as returning `Unit` (Retrofit `Response<Unit>`) so a 204 is a success.
- **React/Web**: Source is TypeScript at `packages/web/packages/data/src/adh-sites/manage-client.ts`, `use-managed-sites.ts` and `wire.ts` (the address types `AdhSiteAddress` and `AdhSiteEcosystemAddress` live there), exported from `@adh-sdk/data/adh-sites`, `public-site-meta.ts`, exported alone as `@adh-sdk/data/adh-sites/server` (its own `package.json` export and `tsup` entry). Calls use `authedJson`, `authedRequest` (the three deletes), `publicJson` (the signed-out owner list) and `authedUpload` (the upload), the last two imported straight from `@adh-sdk/auth/client`, and `withV1Query` from `@adh-sdk/auth/client` via `../http`, and `httpStatus` from `../http`. `authedUpload` uses `XMLHttpRequest` because `fetch` reports no upload progress, and because XHR sends `Content-Length` from the Blob where a streamed `fetch` body is chunked. Hooks use `@tanstack/react-query` `useQuery` and `useMutation` with the client passed as the second argument, from `useToolkitQueryClient` (`../query`) and `useTenantId` (`../tenant`); `useManagedSiteFiles` reads `fetchSiteFiles` from `./site-client`. That client's 5-minute `staleTime` is why the list, site and files hooks pass `refetchOnWindowFocus: 'always'`; mutations `void` their `invalidateQueries` so the write settles first, and `removeQueries` on `adhSitesKeys.site(...)` drops a gone slug's data, logs and files entries by prefix. `frameFromList` is a `placeholderData` function that reads `client.getQueriesData` over the ecosystem's `managed` prefix, and `usePrefetchManagedSite` `void`s `prefetchQueryQuietly` (`../query/prefetch-quietly`) on the site key, so react-query's own freshness decides whether it reads and a failed guess is neither retried nor kept. `fetchPublicSiteMeta` passes `{ next: { revalidate: 30 } }` cast to `RequestInit`, so the package needs no Next types. Tests are Vitest with `fetch` stubbed by `vi.stubGlobal` (and `API_BACKEND_URL` by `vi.stubEnv`), and a fake `XMLHttpRequest` in `manage-client-upload.test.ts`.
- **AppKit / UIKit**: Share the same `URLSession` client as SwiftUI, with a `Timer` (or `DispatchSourceTimer`) re-reading the lists and the open site every 30 seconds while the window or view controller is visible, and a `NotificationCenter` post after each write that every Sites view observes to reload; a delete or slug rename first drops the old slug's cached entries, and a 204 delete is a success.
- **WinUI 3**: Write the calls as `async Task<T>` methods on a `SitesClient` over `HttpClient`, with `HttpRequestMessage` headers `CacheControl = new CacheControlHeaderValue { NoStore = true }`, segments encoded with `Uri.EscapeDataString`, and a `do … while (cursor != null)` loop for every page, deserialising with `System.Text.Json` `JsonSerializer.DeserializeAsync`. Do the upload as one PUT to the upload route on the same authenticated `HttpClient`, with a `StreamContent` over a stream that reports bytes read, and a `CancellationToken`. Expose the reads from a view model (CommunityToolkit.Mvvm `ObservableObject` with `[ObservableProperty]` collections), keyed by the signed-in account, with a `DispatcherQueueTimer` at 30 seconds re-reading the lists and the open site while the page is loaded and on `Window.Activated`; each write's `AsyncRelayCommand` sends a `WeakReferenceMessenger` message that every Sites view model handles by reloading, after a delete or slug rename first drops the old slug's cached entries. Check `IsSuccessStatusCode` without reading a body for the deletes, so a 204 is a success.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/adh-sites/manage-client.ts` | confirmed (3.1.0) |
| web | `packages/web/packages/data/src/adh-sites/use-managed-sites.ts` | confirmed (3.1.0) |
| web | `packages/web/packages/data/src/adh-sites/wire.ts` | confirmed (3.1.0) |
| web | `packages/web/packages/data/src/adh-sites/public-site-meta.ts` | confirmed (3.1.0) |
| web | `packages/web/packages/data/src/adh-sites/owner-site-pick.ts` | confirmed (3.1.0) |

## Design Decisions

- **Decision**: The list calls follow the cursor to the end and return every site.
  **Rationale**: The Sites pages count and filter the whole list (live against archived, active against inactive) and an ecosystem's sites are few, so one complete list is simpler than paging in the interface.
  **Approved**: pending

- **Decision**: Every query key starts with `["adh-sites", tenant]`, and each write invalidates only the reads it changed, through the prefixes `managedAll`, `ownerAll` and a site's own key (exactly).
  **Rationale**: Invalidating `["adh-sites"]` on every write re-read every open site's data, logs and files for a change to one record (phase 6 of the Sites redesign). Each write's reach is small and known: a record sits in the ecosystem's lists and, through its title, state and visibility, in the owner lists; settings, data and files stand alone. Keying by tenant keeps one account's sites from reading as fresh for another.
  **Approved**: pending

- **Decision**: The two lists and the open site refetch every 30 seconds and on every window focus (`'always'`); the settings read does not poll.
  **Rationale**: The backend's sweep moves sites between states on a timer, and both the lists and an open site show that; the list polls use other keys, so the site needs its own. `'always'` is needed because the toolkit client's 5-minute `staleTime` would otherwise skip the focus re-read. The settings read refreshes through the writes' invalidation.
  **Approved**: pending

- **Decision**: A site's files read refetches every 10 minutes and on every window focus (`'always'`).
  **Rationale**: A file's content address does not expire, so the re-read is not about URLs: it is what shows a file another client (the CLI, an agent, a second tab) uploaded, replaced or deleted while the list was open. The toolkit client's 5-minute `staleTime` with a focused tab would never re-read on its own.
  **Approved**: pending

- **Decision**: The bodiless deletes go through `authedRequest`, not `authedJson`.
  **Rationale**: The backend may answer a delete with `204 No Content`, and `authedJson` throws on a 204 because it has no body to parse; `authedRequest` resolves on any 2xx.
  **Approved**: pending

- **Decision**: A write's invalidation is fired, not awaited, and a delete or slug rename removes the old slug's entries before it.
  **Rationale**: react-query holds a write pending until a promise returned from `onSuccess` settles, so a returned invalidation would keep every write busy until every read it invalidated had re-read. Entries under a slug that no longer exists would refetch into a 404, so they are dropped instead.
  **Approved**: pending

- **Decision**: A manager's live site feed reads its site and data through this cache (`managedSiteFeedCache`), on the keys `useManagedSite` and the Data topic read.
  **Rationale**: Opening a site otherwise read it twice (the frame's read and the feed's) and could not use a hover's prefetch; through the cache, a fresh entry serves the first paint and the feed's own fresh reads land where the panes read. It is a function of the client and tenant so the feed stays free of React and a test can hand it any client.
  **Approved**: pending

- **Decision**: A write made before the ecosystem is known throws instead of sending.
  **Rationale**: A request to an empty ecosystem segment would address the wrong route; failing in the client surfaces the mistake as the mutation's error.
  **Approved**: pending

- **Decision**: `isSitesFeatureOff` matches status and code together.
  **Rationale**: A 404 is also an unknown site and a 403 is also a refused caller; only the backend's guard codes mean Sites is off for the ecosystem.
  **Approved**: pending

- **Decision**: A site's address comes from the backend (`address.path`) and names the site's ecosystem; the client never builds one from the workspace slug.
  **Rationale**: The first segment of `/<handle>/sites/<slug>` is the ecosystem's handle, which is the workspace's own slug only for a workspace's own ecosystem, and a handle can change; only the backend knows the current one, and a slug is unique only within its ecosystem.
  **Approved**: pending

- **Decision**: The ecosystem's handle has its own read, write, hook and mutation (`fetchSiteEcosystemAddress`, `saveSiteEcosystemAddress`, `useSiteEcosystemAddress`, `saveAddress`) under `adhSitesKeys.address`.
  **Rationale**: The handle belongs to the ecosystem, not to a site: one write moves every site's address, and the same invalidation as every other write refreshes each list and site that carries it.
  **Approved**: pending

- **Decision**: A file upload is one PUT of the bytes through the hub to the backend (adh-sites-storage phase 7), which writes them to storage and answers the stored file.
  **Rationale**: The browser never talks to the storage origin, so storage needs no CORS rule and no presigned URL leaves the backend, and one request replaces the start, PUT and complete. The cost is that the bytes pass through the hub's proxy and the backend, so each must accept a body as large as the file size cap.
  **Approved**: pending

- **Decision**: A failed, refused or aborted upload sends no clean-up request; the error is rethrown as it came.
  **Rationale**: The server sees the request fail and discards the pending file and its object itself, so the client has nothing to tidy and no second request that could fail.
  **Approved**: pending

- **Decision**: Signed out, the owner list reads the backend's anonymous twin through `publicJson`, and the hook keys the list by whether the reader is signed in.
  **Rationale**: The signed-in route refuses a caller with no token, and a visitor's page must still list the owner's public sites. Sending no bearer keeps the anonymous answer free of any identity. With the signed-in state in the key, a sign-in reads the wider list at once instead of serving the anonymous rows as fresh for the cache's `staleTime`.
  **Approved**: pending

- **Decision**: The metadata read for a public site page is a server-only entry that is always anonymous and throws on anything but a 2xx or a 404.
  **Rationale**: A server component in the fleet holds no viewer identity, and an anonymous answer is safe to cache and share, so a site that is not public reads as `null` there and the page body reads it as the visitor in the browser. Keeping it out of the client barrel keeps a server `fetch` with Next's `revalidate` out of client bundles. Throwing on other failures, as `fetchPublicPrincipal` does, keeps "we could not ask" apart from "there is nothing there", and the page decides what each means.
  **Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | security |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | passed | security |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | passed | performance |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |

The plain calls are separate from the react-query hooks, and neither renders anything. Vitest covers every call's method, path, body and pagination, the owner list's signed-out and signed-in twins and its key, the server metadata read's URL, revalidate, answers and throws, the feature-guard test, the upload's one PUT (route, headers, content type, API base, progress, abort, and refusals with no clean-up request), and the refusal code; `authedUpload`'s own behavior is tested in `@adh-sdk/auth`. A hook suite covers the reads' polling and focus re-reads and the writes' invalidation and old-slug drop, but the keys, the enabling, the no-ecosystem refusal, the files read and the `create`, `uploadFile` and `deleteFile` mutations have no test of their own, so unit-test coverage is partial. Errors are never swallowed: every refusal rejects with the status-carrying error `authedJson`, `publicJson`, `authedRequest` or `authedUpload` throws, and the metadata read throws on anything but a 2xx or a 404, and `isSitesFeatureOff` and `siteRefusalCode` read it by status and code. Every argument placed in a path is encoded. Requests go through the authenticated client to the backend over the hub's rewrite with `cache: "no-store"`; the upload's PUT goes the same way, with the bearer. The lists follow the backend's cursor at its maximum page size, and the cache is keyed by tenant, polled for the lists and the open site, and invalidated as a whole on every write.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 3.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 3.1.0 | 2026-12-14 | Mike Fullerton | putManagedSiteData and the putData mutation: write one data key's whole value |
| 3.0.0 | 2026-12-07 | Mike Fullerton | Phase 7: the upload is one authedUpload PUT through the hub with no clean-up; putPresigned, the start and complete calls and their requirements are gone; files are read by id from a content address that does not expire |
| 2.2.0 | 2026-12-03 | Mike Fullerton | Writes invalidate only the reads they changed; managedAll, ownerAll, data and logs keys; managedSiteFeedCache for the site feed; the prefetch warms the data too |
| 2.1.0 | 2026-12-03 | Mike Fullerton | useManagedSite takes frameFromList, answering from a cached list row as placeholder data (site-frame-from-list), and usePrefetchManagedSite warms a site's entry (site-prefetch). Vectors 047 and 048; forget-old-slug names SiteDataPane, which replaced SiteDataSection. |
| 2.0.0 | 2026-12-02 | Mike Fullerton | Site address types, ecosystem address handle read/save, hook, mutation and key; public meta carries address |
| 1.3.0 | 2026-12-01 | Mike Fullerton | Phase 10: the signed-out owner list through publicJson at /api/public/sites, the signed-in state in the owner key, and fetchPublicSiteMeta as the server-only ./adh-sites/server entry (vectors 029-034) |
| 1.2.0 | 2026-12-01 | Mike Fullerton | Phase 9: create, validate, the file calls (deleteManagedSiteFile through authedRequest), putPresigned, the files hook and the create, uploadFile and deleteFile mutations; claims wire.ts and presigned-put.ts |
| 1.1.1 | 2026-12-01 | Mike Fullerton | Point vectors 014-015 at the new hook tests; the hooks now have partial test coverage |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Review fixes: 204 deletes through authedRequest, open site polls, focus refetch 'always', voided invalidation, old-slug entries removed |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial ingredient for the ADH Sites phase 8 manager client |
