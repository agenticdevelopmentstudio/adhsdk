---
id: 79098ad4-9f25-402b-86a5-0b4ffb9a5258
title: "Workspace Bootstrap"
type: ingredient
version: 1.3.1
status: review
language: en
created: 2026-12-03
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Client for the one request a workspace page reads before it can draw: the wire shapes, the pure mapping to camelCase, and the nulls a caller must not seed from."
platforms:
  - typescript
  - web
tags:
  - data
  - workspace
  - http
  - serialization
depends-on:
  - 92720f75-89b0-484f-8c0c-403fadc40179
  - 3ea9329e-5acc-4c43-b5ce-bb8c50570104
related:
  - 14a8624d-5527-47e5-9513-1727910a5f47
  - 0fcd16c1-a8da-4184-b63f-97b68ed6378d
references:
  - packages/web/packages/data/src/workspace-bootstrap.ts (adhsdk)
  - packages/web/packages/data/src/__tests__/workspace-bootstrap.test.ts (adhsdk)
approved-by: ""
approved-date: ""
---

# Workspace Bootstrap

## Overview

A workspace page used to load as a waterfall: the workspace list, the user's preferences, the default ecosystem, the hub-data ecosystem, then the default ecosystem's features, their availability and the catalog. The backend route `GET /v1/workspaces/{slug}/bootstrap` answers all of them at once. This component is the client for that route. It has three parts:

- the **wire types** (`WorkspaceBootstrapRowWire`, `WorkspaceBootstrapWire`), written by hand and held to the backend spec by a type-level test in the API types package, because the data package may not import that package;
- the **mapped types** (`WorkspaceBootstrapRow`, `WorkspaceBootstrap`) a caller reads;
- two functions: `toWorkspaceBootstrap`, a pure mapping from the wire body to the mapped shape, and `fetchWorkspaceBootstrap`, one authenticated GET that applies it;
- the **seed and start** (`workspace-bootstrap-seed.ts`): `seedWorkspaceBootstrap`, which writes a bootstrap into the keys the hooks read without overwriting a fresher entry, and `startWorkspaceBootstrap`, which fetches it once on the toolkit query client (two callers inside 30 seconds share the request), seeds it and never throws. `HOME_WORKSPACE` (`"~home"`) is the reserved selector for the workspace `/home` would open, and `workspaceBootstrapKey` the cache key an answer lives under.

Each mapped field corresponds to the query a hook already reads, so a caller can seed those query caches from one bootstrap and the hooks never ask. The fetch module itself seeds nothing and holds no cache, state or subscription; the seed module writes to the toolkit query client (`getToolkitQueryClient()`), the one client every one of those hooks reads. Every key it writes comes from the builder its hook reads through (`WORKSPACE_ROWS_QUERY_KEY`, `resourceItemQueryKey` with `WORKSPACE_PREFS_CACHE_KEY` and `WORKSPACE_PREFS_ID`, `workspaceDefaultEcosystemKey`, `workspaceHubEcosystemKey`, `ecosystemFeatureKeys`), all of which belong to other modules. The case mapping is the shared `fromV1` helper ([adhsdk.ingredient.data.services.v1-case](cookbook:92720f75-89b0-484f-8c0c-403fadc40179)) and the request is the shared `authedJson` ([adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)). It has no visual surface.

## Behavioral Requirements

- **request-method**: `fetchWorkspaceBootstrap` MUST make exactly one call to the shared request layer, a GET with no request body (the layer itself may repeat that GET once after a 401 token refresh).
- **request-path**: The request path MUST be `/api/v1/workspaces/<slug>/bootstrap`, where `<slug>` is the argument percent-encoded as a single path segment.
- **request-authenticated**: The request MUST be made through the shared authenticated JSON request (`authedJson`), so its credentials, base URL and error behavior are that layer's.
- **request-no-extras**: The request MUST NOT carry a query string, an idempotency key or a client-side timeout.
- **result-mapped**: `fetchWorkspaceBootstrap` MUST resolve to `toWorkspaceBootstrap` applied to the response body.
- **error-propagates**: A failed request, including a 404 for a workspace the caller cannot see and a 401, MUST reject the returned promise with the error `authedJson` throws, unchanged and without a retry of its own (the shared layer refreshes the token and repeats the GET once on a 401 before it throws).
- **mapping-pure**: `toWorkspaceBootstrap` MUST be a pure function of its argument, with no network or cache access, so a test can pin the mapping without a fetch.
- **row-case**: `toWorkspaceBootstrap` MUST map each workspace row (`workspace` and every entry of `workspaces`) through `fromV1`, so `default_ecosystem_id` becomes `defaultEcosystemId` and `hub_ecosystem_id` becomes `hubEcosystemId`.
- **row-null-ecosystems**: A mapped workspace row's `defaultEcosystemId` and `hubEcosystemId` MUST each be `null` when the wire row omits them or carries `null`.
- **row-expandable-ecosystems**: The spec types each row's two ecosystem ids, and the body's `hub_ecosystem_id`, as expandable (`anyOf [id, EcosystemObject, null]`), so the wire types declare them `V1Id | null`. The mapping MUST read each through `v1Id`, so a mapped id is always the id string, never an expanded object.
- **workspace-single**: `workspace` MUST be the mapped row the server sent as `workspace`; the mapping MUST NOT search `workspaces` for it.
- **workspaces-order**: `workspaces` MUST keep the order of the wire array and the same number of rows.
- **prefs-slug**: `prefs` MUST be `{ slug }` when the wire `prefs.slug` is not `undefined`, and `{}` otherwise, including when `prefs` itself is absent.
- **default-ecosystem-mapped**: `defaultEcosystem` MUST be `{ id, canManage }` taken from the wire `default_ecosystem`, and `null` when that field is `null` or absent.
- **can-manage-default-true**: `canManage` MUST be `false` only when the wire `can_manage` is exactly `false`; any other value, a missing one included, MUST yield `true`.
- **hub-ecosystem-id**: `hubEcosystemId` MUST be the id of the wire `hub_ecosystem_id` (read through `v1Id`), and `null` when it is `null` or absent.
- **features-null-passthrough**: `features` MUST be `null` when the wire `features` is `null` or absent, and otherwise each row mapped by `toProvisionedFeature` in order. An empty wire array MUST map to an empty array, not `null`.
- **features-row-mapping**: Each provisioned row MUST map `feature_key` to `featureKey`, `provisioned_at` to `provisionedAt` and `provisioned_by` to `provisionedBy` (`null` when absent), and MUST map `updated` to `updatedAt` as an ISO timestamp when `updated` is a number and unchanged when it is a string.
- **unavailable-null-passthrough**: `unavailableFeatures` MUST be `null` when the wire `unavailable_features` is `null` or absent, and otherwise a new array of `{ key, reason }` objects in order, carrying no other wire property.
- **null-means-not-read**: A `null` `features` or `unavailableFeatures` MUST be treated by the contract as "the server did not read them" (a team, no default ecosystem, or a caller who may not read its features), and a caller MUST NOT seed a cache from it.
- **catalog-mapped**: `catalog` MUST be every wire catalog row mapped by `toCatalogFeature`, in order, as a non-null array.
- **catalog-optional-keys**: A mapped catalog entry MUST carry `featureSite`, `comingSoon`, `requiresFeatures`, `allowedIn`, `automaticIn`, `includedWith` and `setEntries` only when the wire row supplies a value for them (`setEntries` only when the wire `set_entries` carries a permission or a non-empty limits list), and MUST always carry `key`, `label`, `description` and `subscriptionTier`.
- **no-input-mutation**: `toWorkspaceBootstrap` MUST NOT modify the wire body it is given.
- **wire-types-handwritten**: The wire types MUST be declared in this module rather than imported from the API types package, which the package-boundary check (`tools/check_boundaries.py`) refuses; their agreement with the backend spec is held by the API types package's `data-workspace-bootstrap-wire.test-d.ts`.
- **exports**: The package index MUST export `fetchWorkspaceBootstrap`, `toWorkspaceBootstrap`, `HOME_WORKSPACE`, `seedWorkspaceBootstrap`, `startWorkspaceBootstrap`, `workspaceBootstrapKey`, `writeWorkspaceBootstrap`, `WorkspaceServerSeed`, `useServerSeedWorkspaces` and the types `WorkspaceBootstrap`, `WorkspaceBootstrapRow`, `WorkspaceBootstrapRowWire`, `WorkspaceBootstrapWire`, `WorkspaceServerSeedData` and `WorkspaceServerSeedProps`. The server entry `@adh-sdk/data/server` MUST export `fetchWorkspaceBootstrapWire` and the types `FetchWorkspaceBootstrapWireOptions`, `WorkspaceBootstrapWire` and `WorkspaceBootstrapRowWire`.
- **no-shared-state**: The fetch module MUST keep no module-level state, so concurrent `fetchWorkspaceBootstrap` calls for the same or different slugs are independent; sharing a request is the start's job, through the query client.
- **seeding-key-contract**: The caches a caller seeds from a bootstrap MUST use the same keys the hooks read (`ecosystemFeatureKeys.catalog`, `ecosystemFeatureKeys.provisioned(id)`, `ecosystemFeatureKeys.availability(id)`, `workspaceDefaultEcosystemKey` and `workspaceHubEcosystemKey`), or the seed lands in an entry nobody reads; the key builders' test pins those keys. `features` and `unavailableFeatures` are the workspace's DEFAULT ecosystem's, as the backend reads them for the workspace's `defaultEcosystemId`, so a caller MUST seed them under `ecosystemFeatureKeys.provisioned(defaultEcosystem.id)` and `ecosystemFeatureKeys.availability(defaultEcosystem.id)`, never under `hubEcosystemId`, which can name a different ecosystem.
- **home-selector**: `HOME_WORKSPACE` MUST be the string `"~home"`, the backend's reserved selector for the workspace `/home` would open; the answer's `workspace.slug` names the workspace it resolved to.
- **write-no-session-check**: `writeWorkspaceBootstrap(client, tenantId, b, startedAt, requestedSlug?)` MUST write every key **seed-keys** names, under the same rules, with NO session check, and MUST also file `b` itself under `workspaceBootstrapKey(tenantId, b.workspace.slug)`, so a later start for that slug joins it inside the stale window.
- **write-requested-slug**: When `requestedSlug` is given, not empty, and differs from `b.workspace.slug`, it MUST also file `b` under `workspaceBootstrapKey(tenantId, requestedSlug)` and, unless `requestedSlug` is `HOME_WORKSPACE`, the default-ecosystem and hub-ecosystem answers under that slug's keys, under the same rules, so hooks reading with the slug a URL named find the seed. `seedWorkspaceBootstrap` MUST be its session check (**seed-session-match**) followed by `writeWorkspaceBootstrap`.
- **seed-keys**: `seedWorkspaceBootstrap(client, tenantId, b, startedAt, subject?)` MUST write `b.workspaces` under `WORKSPACE_ROWS_QUERY_KEY`, `b.prefs` under `resourceItemQueryKey(tenantId, WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID)`, `b.defaultEcosystem` under `workspaceDefaultEcosystemKey(tenantId, b.workspace.slug)` and `b.hubEcosystemId` under `workspaceHubEcosystemKey(tenantId, b.workspace.slug)`, each built by the builder its hook reads through.
- **seed-row-shape**: The workspace rows MUST be seeded as `{ slug, name, type }` only, the shape `workspacesApi.listAll()` returns for `useWorkspaces`, without the bootstrap row's ecosystem ids.
- **seed-features-default-ecosystem**: When `b.defaultEcosystem` is not `null`, the seed MUST write `b.features` under `ecosystemFeatureKeys.provisioned(b.defaultEcosystem.id)`, `b.unavailableFeatures` under `ecosystemFeatureKeys.availability(b.defaultEcosystem.id)` and `b.catalog` under `ecosystemFeatureKeys.catalog`; when it is `null`, it MUST write none of the three.
- **seed-null-nothing**: A `null` `features` or `unavailableFeatures` MUST leave its key untouched.
- **seed-fresher-wins**: A key MUST be written only when it holds no data or its `dataUpdatedAt` is earlier than `startedAt`, and MUST be written with `updatedAt: startedAt`, so a write made while the bootstrap was in flight is kept.
- **seed-session-match**: The seed MUST write nothing, to any key, unless the current access token's tenant (`tenantIdFromToken(readAccessToken())` at seed time) equals `tenantId` and, when `subject` is given, the current token's subject (`readTokenSubject()`) equals `subject`. Not every seeded key names the tenant (`WORKSPACE_ROWS_QUERY_KEY`, the catalog) and none names the user, while the toolkit client is process-wide, so an answer for a session that has ended must not reach the next one.
- **start-session-match**: The start MUST capture the tenant and the token subject when it is called and pass both to the seed; when the session no longer matches them as the answer arrives, it MUST seed nothing (the `~home` resolved-slug entry included), MUST NOT leave the answer cached under `workspaceBootstrapKey`, and MUST resolve `null`.
- **start-one-request**: `startWorkspaceBootstrap(slugOrHome)` MUST read through the toolkit client's `fetchQuery` on `workspaceBootstrapKey(tenantId, slugOrHome)` (`["workspace-bootstrap", tenantId, slugOrHome]`, the tenant from the current access token) with a 30-second stale time and no retry, so a call made while another is in flight, or within 30 seconds of it, sends no second request.
- **start-seeds**: On success the start MUST seed the toolkit client once per request, with `startedAt` taken when the request began, and resolve to the bootstrap.
- **start-home-resolved**: Asked for `HOME_WORKSPACE`, the start MUST also store the answer under `workspaceBootstrapKey(tenantId, b.workspace.slug)`, under the same fresher-wins rule.
- **start-never-throws**: The start MUST resolve `null`, never reject, when the request fails, and MUST resolve `null` without a request when there is no access token.

### Server read (`@adh-sdk/data/server`)

- **server-fetch-request**: `fetchWorkspaceBootstrapWire({ baseUrl, token, slug, timeoutMs })` MUST send one GET to `<baseUrl with any trailing slash dropped>/v1/workspaces/<slug percent-encoded>/bootstrap`, with `Authorization: Bearer <token>` and `Accept: application/json`, `cache: "no-store"`, `redirect: "manual"`, and a signal that aborts after `timeoutMs`.
- **server-fetch-null**: It MUST resolve `null`, never reject, when `baseUrl`, `token` or `slug` is empty (sending nothing), when the answer is anything but a 200 (a redirect included), when the body is not a JSON object (an array, `null`, or not JSON), when it is a JSON object without the bootstrap's shape (server-fetch-shape), and on a network error or a timeout. The caller draws the page the old way on `null`.
- **server-fetch-shape**: `isWorkspaceBootstrapWire(body)`, exported from `@adh-sdk/data/server`, MUST accept a body only when `workspace` and every entry of the `workspaces` array are rows (an object with string `slug`, `name` and `type`, and each ecosystem id a string, an object with a string `id`, or null), `prefs` is an object or absent, `default_ecosystem` is an object with a string `id` or null, `hub_ecosystem_id` is an id or null, `features` and `unavailable_features` are arrays of objects or null, and `catalog` is an array of objects; so a body it accepts maps without throwing.
- **server-fetch-wire**: It MUST resolve the raw wire body, unmapped: the mapping lives in a module marked "use client", which a server entry may not import.
- **server-entry-no-client-modules**: Neither `@adh-sdk/data/server` nor `@adh-sdk/auth/server` MUST import a module marked "use client", directly or through another module, at value level, except to render one of its components: a `.tsx` whose every binding from it is a PascalCase name used only as a JSX element tag, or an `import()` that is the whole loader of a `next/dynamic` call. `tools/check_boundaries.py`'s server-entry rule refuses any other reach, a call, a member read, a value passed on or a re-export included.

### Server seed (`WorkspaceServerSeed`)

- **server-seed-data**: What a server component hands `WorkspaceServerSeed` MUST be `{ slug, wire, tenantId, subject, fetchedAt }`: the raw bootstrap body, the session cookie's tenant and subject, and when the read began. It MUST NOT carry the token.
- **server-seed-server-write**: During a server render it MUST map the wire body and write it with `writeWorkspaceBootstrap` into the client the query cache's consumer accessor returns (the render's client, so it MUST be mounted under the cache provider), once, stamped `fetchedAt`, under `tenantId`, passing the seed's `slug` as the requested slug (**write-requested-slug**); the browser's scratch write passes it too.
- **server-seed-browser-same-subject**: In the browser it MUST apply only when `subject` is not `null` and equals the stored token's subject (`readTokenSubject()`), decided once, on its first render. Any other subject means a stale cookie, and hydrating it would put one account's rows into another's cache.
- **server-seed-browser-hydrate**: When it applies in the browser, it MUST write the same keys into a scratch client, dehydrate that once, and render a `HydrationBoundary` on the toolkit client: a key the browser does not hold lands during render, and a key it holds is replaced only when the seed's `fetchedAt` is newer.
- **server-seed-mismatch-nothing**: When it does not apply, it MUST write nothing, provide neither the session hint nor the rows, and render its children bare.
- **server-seed-unmappable**: A seed whose wire body the mapping throws on MUST NOT apply, on the server or in the browser: it writes nothing and renders its children bare, rather than the render throwing.
- **server-seed-hint**: When it applies, it MUST provide the session hint `{ tenantId, subject }` (`SessionHintContext`), which the tenant-id read state falls back to during a server render, so the server render keys its reads under the same tenant the browser will. The browser never reads the hint: it keys by the stored token, whose subject is the seed's whenever the seed applied.
- **server-seed-rows**: `useServerSeedWorkspaces()` MUST return the applied seed's workspace rows as `{ slug, name, type }`, in order, and `null` with no applied seed above it, so a gate can draw the same rows on the server and in the browser's first render. In the browser it MUST check, at every render, that the stored token's subject is still the seed's, and return `null` once it is not (a sign-out, or another user signing in).
## Appearance

Not applicable — this is a data client with no visual surface, not a visual component.

## States

Not applicable — this is a data client with no visual surface, not a visual component. It holds no runtime state: each call is one request that resolves or rejects.

## Accessibility

Not applicable — this is a data client with no visual surface, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| workspace-bootstrap-001 | request-method, request-path, request-no-extras | `fetchWorkspaceBootstrap("a b")` with a successful response (test "GETs the encoded slug's bootstrap") | One request to `/api/v1/workspaces/a%20b/bootstrap`; its method is GET (or unset, which fetch treats as GET); the URL has no query string and the request has no body |
| workspace-bootstrap-002 | result-mapped, row-case, row-null-ecosystems | Wire `workspace` `{ slug: "acme", name: "Acme", type: "organization", default_ecosystem_id: "eco-1", hub_ecosystem_id: "hub-1" }` (test "maps every field to the shape the hooks cache") | `workspace` equals `{ slug: "acme", name: "Acme", type: "organization", defaultEcosystemId: "eco-1", hubEcosystemId: "hub-1" }` |
| workspace-bootstrap-003 | workspaces-order, row-null-ecosystems | Wire `workspaces` `me` (`eco-0`, hub `null`) then `acme` (`eco-1`, `hub-1`) | `workspaces` is `me`, `acme` in that order, with `[slug, defaultEcosystemId, hubEcosystemId]` of `["me", "eco-0", null]` and `["acme", "eco-1", "hub-1"]` |
| workspace-bootstrap-004 | prefs-slug, default-ecosystem-mapped, can-manage-default-true, hub-ecosystem-id | Wire `prefs: { slug: "acme" }`, `default_ecosystem: { id: "eco-1", can_manage: false }`, `hub_ecosystem_id: "hub-1"` | `prefs` is `{ slug: "acme" }`, `defaultEcosystem` is `{ id: "eco-1", canManage: false }`, `hubEcosystemId` is `"hub-1"` |
| workspace-bootstrap-005 | features-row-mapping, features-null-passthrough | Wire `features` of one row `{ feature_key: "storage", state: "active", provisioned_at: "2026-01-01T00:00:00.000Z", provisioned_by: "u-1", updated: 0 }` | `features` is one entry `{ featureKey: "storage", state: "active", provisionedAt: "2026-01-01T00:00:00.000Z", provisionedBy: "u-1", updatedAt: new Date(0).toISOString() }` |
| workspace-bootstrap-006 | unavailable-null-passthrough | Wire `unavailable_features: [{ key: "organizations", reason: "Not here." }]` | `unavailableFeatures` equals `[{ key: "organizations", reason: "Not here." }]` |
| workspace-bootstrap-007 | catalog-mapped, catalog-optional-keys | Wire catalog row `{ key: "storage", label: "Storage", description: "Files.", subscription_tier: "Free", feature_site: true }` | `catalog` equals `[{ key: "storage", label: "Storage", description: "Files.", subscriptionTier: "Free", featureSite: true }]`, with no other keys |
| workspace-bootstrap-008 | prefs-slug, default-ecosystem-mapped, hub-ecosystem-id, features-null-passthrough, unavailable-null-passthrough, null-means-not-read | Wire with `prefs: {}`, `default_ecosystem: null`, `hub_ecosystem_id: null`, `features: null`, `unavailable_features: null` (test "keeps the nulls a caller must not seed from") | `prefs` is `{}`; `defaultEcosystem`, `hubEcosystemId`, `features` and `unavailableFeatures` are each `null` |
| workspace-bootstrap-009 | can-manage-default-true | Wire `default_ecosystem: { id: "eco-1" }` with no `can_manage` (derived from the source expression `can_manage !== false`; no test asserts it) | `defaultEcosystem` is `{ id: "eco-1", canManage: true }` |
| workspace-bootstrap-010 | features-null-passthrough | Wire `features: []` (derived from the source, which tests truthiness of the array; no test asserts it) | `features` is `[]`, not `null` |
| workspace-bootstrap-011 | row-null-ecosystems | Wire row with `default_ecosystem_id` and `hub_ecosystem_id` omitted (derived from the source's `?? null`; no test asserts it) | The mapped row has `defaultEcosystemId: null` and `hubEcosystemId: null` |
| workspace-bootstrap-012 | error-propagates | `fetchWorkspaceBootstrap("missing")` where the backend answers 404 (derived from the doc comment on `fetchWorkspaceBootstrap`; no test asserts it) | The promise rejects with the error `authedJson` throws; no mapped value is returned |
| workspace-bootstrap-013 | seeding-key-contract | `ecosystemFeatureKeys.catalog`, `.provisioned("eco-1")`, `.availability("eco-1")` (test "are the keys the feature hooks read") | `["eco-features", "catalog"]`, `["eco-features", "eco-1"]`, `["eco-features", "eco-1", "availability"]` |
| workspace-bootstrap-014 | seeding-key-contract | `workspaceDefaultEcosystemKey("t-1", "acme")`, `workspaceDefaultEcosystemKey("t-1", undefined)`, `workspaceHubEcosystemKey(null, "acme")`, `workspaceHubEcosystemKey("t-1", undefined)` (test "are the keys the workspace ecosystem hooks read") | `["workspace-default-ecosystem", "t-1", "acme"]`, `["workspace-default-ecosystem", "t-1", null]`, `["workspace-hub-ecosystem", null, "acme"]`, `["workspace-hub-ecosystem", "t-1", null]` |
| workspace-bootstrap-015 | features-row-mapping | Wire `features` of one row `{ feature_key: "notes", state: "active", provisioned_at: "2026-01-02T00:00:00.000Z", updated: 0 }` with no `provisioned_by` (test "maps a feature row with no provisioned_by to provisionedBy null, never undefined") | `features` is `[{ featureKey: "notes", state: "active", provisionedAt: "2026-01-02T00:00:00.000Z", provisionedBy: null, updatedAt: "1970-01-01T00:00:00.000Z" }]`; `provisionedBy` is `null`, never `undefined` |
| workspace-bootstrap-016 | seed-keys, seed-row-shape, seed-features-default-ecosystem, seed-fresher-wins | The full bootstrap seeded into an empty client for tenant `t-1` at `startedAt` 1000 | Rows `[{ slug: "me", name: "Me", type: "individual" }, { slug: "acme", name: "Acme", type: "organization" }]`; prefs `{ slug: "acme" }`; default ecosystem `{ id: "eco-1", canManage: false }` and hub `"hub-1"` under slug `acme`; features, availability and catalog under `eco-1`; every key's `dataUpdatedAt` is 1000 |
| workspace-bootstrap-017 | seed-fresher-wins | Prefs written at 2000 and the hub key at 500, then a seed at 1000 | Prefs keep the value written at 2000; the hub key holds `"hub-1"` stamped 1000 |
| workspace-bootstrap-018 | seed-null-nothing | A seed with `features` and `unavailableFeatures` `null` | No provisioned or availability entry exists; the catalog is seeded |
| workspace-bootstrap-019 | seed-features-default-ecosystem | A seed with `defaultEcosystem` `null` | The default-ecosystem key holds `null`; no provisioned, availability or catalog entry exists |
| workspace-bootstrap-020 | start-one-request, start-seeds | Two concurrent `startWorkspaceBootstrap("acme")` calls, signed in | One request; both resolve to the bootstrap; the toolkit client holds the hub key |
| workspace-bootstrap-021 | start-never-throws | `startWorkspaceBootstrap("acme")` answered 500 | Resolves `null` after one request; nothing is seeded |
| workspace-bootstrap-022 | home-selector, start-home-resolved, start-one-request | `startWorkspaceBootstrap("~home")` resolving to `acme`, then `startWorkspaceBootstrap("acme")` | One request, to `/api/v1/workspaces/~home/bootstrap`; the answer is under both the `~home` and the `acme` key; the second call is answered from cache |
| workspace-bootstrap-023 | start-never-throws | `startWorkspaceBootstrap("acme")` with no access token | Resolves `null`; no request |
| workspace-bootstrap-024 | seed-session-match | A seed for tenant `t-1` while the current token's tenant is `t-other` | No key from vector 016 has an entry |
| workspace-bootstrap-025 | seed-session-match | Signed in as tenant `t-1`, subject `user-b`: a seed for subject `user-a`, then one for `user-b` | The first writes no key; the second seeds the rows |
| workspace-bootstrap-026 | start-session-match, start-never-throws | `startWorkspaceBootstrap("acme")` as `user-a`; `user-b` (same tenant) signs in before the answer arrives | Resolves `null`; no key from vector 016 has an entry and nothing is cached under `workspaceBootstrapKey("t-1", "acme")` |

Vectors 016 to 026 are written in `workspace-bootstrap-seed.test.ts` and have not been run yet.

The SHOULD-level statements in this recipe: there are none, so no SHOULD vector is omitted. Vectors 009 to 012 are derived from the source and are not asserted by `workspace-bootstrap.test.ts`; the requirements `mapping-pure`, `no-input-mutation`, `wire-types-handwritten`, `exports`, `no-shared-state` and `request-authenticated` are structural and are verified by reading the module and its package index rather than by a numbered vector.
| workspace-bootstrap-027 | write-no-session-check | `writeWorkspaceBootstrap` of the full bootstrap for tenant `t-1` at 1000, nobody signed in (test "writes every key with NO session check, plus the answer under its slug's bootstrap key") | Every key from vector 016 is stamped 1000, and `workspaceBootstrapKey("t-1", "acme")` holds the bootstrap |
| workspace-bootstrap-028 | write-no-session-check, seed-fresher-wins | The hub key written at 2000, then `writeWorkspaceBootstrap` at 1000 (test "leaves an entry at least as new as startedAt alone") | The hub key keeps the value written at 2000 |
| workspace-bootstrap-029 | server-fetch-request | `fetchWorkspaceBootstrapWire({ baseUrl: "https://api.example/", token: "tok", slug: "a b", timeoutMs })` answered 200 with a body (tests "GETs the bootstrap with the Bearer, no-store, a manual redirect and a timeout signal", "encodes the slug and tolerates a trailing slash on the base URL") | One GET to `https://api.example/v1/workspaces/a%20b/bootstrap` with the Bearer, `Accept: application/json`, `cache: "no-store"`, `redirect: "manual"` and a signal; resolves the body unmapped |
| workspace-bootstrap-030 | server-fetch-null | Answers 401, 403, 404, 500 and 503, and a redirect (tests "answers null on a %i", "answers null on a redirect rather than following it") | Each resolves `null` |
| workspace-bootstrap-031 | server-fetch-null | A timeout, a network error, and a body that is not a JSON object (tests "answers null on a timeout", "answers null on a network error", "answers null on a body that is not a JSON object") | Each resolves `null`; none rejects |
| workspace-bootstrap-032 | server-fetch-null | An empty base URL, token or slug (test "sends nothing without a base URL, a token or a slug") | Resolves `null`; no request |
| workspace-bootstrap-033 | server-seed-server-write | A server render of `WorkspaceServerSeed` (fetched at 1,700,000,000,000) under the cache provider, with a probe reading the consumer accessor (test "writes every key into the render's client, stamped fetchedAt") | Every key from vector 016, and the bootstrap key, is stamped 1,700,000,000,000 |
| workspace-bootstrap-034 | server-seed-server-write, server-seed-hint, server-seed-rows | The same, with readers of the tenant id, the every-row read state, `useServerSeedWorkspaces` and the default-ecosystem query (test "the hooks read the seeded answers under the seed's tenant, and the rows are lent") | Renders `tenant=t-1;rows=me,acme;lent=me,acme;eco=eco-1:false` |
| workspace-bootstrap-035 | server-seed-data | A server render of `WorkspaceServerSeed` around `<p>page</p>` (test "never puts the token in the markup: it was never given one") | The markup is exactly `<p>page</p>` |
| workspace-bootstrap-036 | server-seed-browser-same-subject, server-seed-browser-hydrate, server-seed-hint, server-seed-rows | In the browser, signed in as `t-1`/`user-a`, render the seed for `user-a` (test "hydrates every key onto the toolkit client when the stored user is the seed's") | Every key on the toolkit client is stamped `fetchedAt`; the rows, default ecosystem and hub are the seed's; the probe reads the rows and tenant `t-1` |
| workspace-bootstrap-037 | server-seed-browser-hydrate | The toolkit client holds the rows newer than the seed and the hub key older; render the seed (test "leaves an existing newer entry alone, and replaces an older one") | The newer rows stay; the hub key becomes `hub-1` |
| workspace-bootstrap-038 | server-seed-browser-same-subject, server-seed-mismatch-nothing | Signed in as `t-2`/`user-b`, render the seed for `user-a`; and with nobody signed in (tests "writes nothing, and lends no hint, when the stored user is not the seed's", "writes nothing when no one is signed in in this tab") | No key has an entry; the probe reads no rows and tenant `t-2` |
| workspace-bootstrap-039 | server-seed-mismatch-nothing | Signed in as another user, render the seed around `<p>inside</p>` (test "renders its children either way") | `inside` is in the document |
| workspace-bootstrap-040 | server-seed-rows, server-seed-hint | In the browser, signed in as `t-1`/`user-a`, render the seed for `user-a`; remove the stored tokens and re-render; then sign in as `t-2`/`user-b` and re-render (test "stops lending the rows and the tenant once the seed's user signs out, or another signs in") | The probe reads the rows and `t-1`; then no rows and no tenant; then no rows and `t-2` |
| workspace-bootstrap-041 | server-fetch-null, server-fetch-shape | A 200 whose JSON object lacks the workspace row, has a slug-less row, a non-array or non-row `workspaces`, a null `catalog`, a string `features`, a non-object in `unavailable_features`, a default ecosystem with a numeric id, or array `prefs`; and `isWorkspaceBootstrapWire` on a body with null feature lists, a null default ecosystem and an expanded hub id (tests "answers null on a JSON object with …", "accepts null feature lists, a null default ecosystem and an expanded ecosystem id") | `null` for each; `true`, and the server entry exports the same function |
| workspace-bootstrap-042 | server-seed-unmappable | Render the seed whose wire has a null `workspaces` in the browser signed in as its user, and one whose `catalog` is missing on the server (tests "renders its children bare, writing nothing, when the seed's wire does not map", in both files) | The children render; no key has an entry; in the browser the probe reads no rows and the token's tenant |
| workspace-bootstrap-043 | write-requested-slug | `writeWorkspaceBootstrap` of the `acme` answer with requested slug `Acme`; with `~home`; with `acme` (tests "also files the answer and the per-slug ecosystem keys under a requested slug that differs", "files only the answer under the home selector, and nothing extra for the same slug") | `Acme`'s bootstrap, default-ecosystem and hub keys hold the answer, and `acme`'s still do; under `~home` only the bootstrap key; for `acme` no extra entry |
| workspace-bootstrap-044 | server-seed-server-write, write-requested-slug | A server render of the `acme` seed handed slug `Acme`, reading the default ecosystem for `Acme` (test "files the answer under the slug the request named when the answer resolved to another") | Renders `eco=eco-1;hub=hub-1;filed=1700000000000` |
## Edge Cases

- **Null and empty collections**: A wire `features` or `unavailable_features` of `null` or absent MUST map to `null`; an empty array MUST map to an empty array. A caller treats `null` as "not read" and an empty array as "read, and none".
- **Absent prefs**: A missing `prefs` object or a `prefs` without `slug` MUST map to `{}` (the `prefs?.slug` access tolerates a missing object).
- **Absent default ecosystem**: A `null` or absent `default_ecosystem` MUST map to `null`; no `canManage` is invented.
- **Missing required wire fields**: `workspace`, `workspaces` and `catalog` are required by the wire type and are read without a guard. If the backend omits `workspaces` or `catalog`, `toWorkspaceBootstrap` throws a `TypeError` from the `.map` call; if it omits `workspace` (or sends `null`), `fromV1` returns it unchanged and `toBootstrapRow` throws a `TypeError` reading `defaultEcosystemId` of it. Nothing validates the body, which is a fact of the source and the backend's contract to honor.
- **Slug needing encoding**: A slug containing a space, slash or other reserved character MUST be percent-encoded as one path segment (`a b` becomes `a%20b`), so it cannot add path segments.
- **Empty slug**: An empty `slug` argument is not checked and produces `/api/v1/workspaces//bootstrap`; the backend decides the response.
- **Unknown workspace or signed-out caller**: A 404 (no such workspace for this caller) and a 401 MUST reject the promise as every `authedJson` read does (after the shared layer's one token refresh and repeat on a 401); this component adds no handling.
- **Network failure and timeout**: A network error rejects with whatever `authedJson` raises. The component sets no timeout, no cancellation signal and no retry; a stalled request stays pending until the underlying fetch ends.
- **Offline**: The component has no offline path and no cache; a call made while offline rejects like any other network failure.
- **Concurrent calls**: Each `fetchWorkspaceBootstrap` call issues its own request. `startWorkspaceBootstrap` is the de-duplicating entry point: calls for the same tenant and slug (or `~home`) inside the 30-second stale window share one request through the query client.
- **A write during the request**: A key written after the bootstrap request began (a prefs PUT, an invalidation's refetch) is newer than `startedAt`, so the seed leaves it alone.
- **The session changes during the request**: An answer that arrives after a sign-out and another account's sign-in (another tenant, or another user in the same tenant) is for a session that has ended. It seeds nothing, is not cached under the bootstrap key, and the start resolves `null`; the new session's hooks read for themselves.
- **`~home` then the resolved slug**: The answer for `~home` is also filed under the slug it resolved to, so `/<slug>` after `/home` reads it from cache; a direct `/<slug>` answer is not filed under `~home`.
- **No token, or a tenant-less token**: With no access token the start sends nothing and resolves `null`; a token with no tenant claim uses a `null` tenant segment, as the hooks' keys do.
- **Extra wire properties**: A wire workspace row carrying properties beyond the declared ones passes through `fromV1`, which camelizes them (and maps a numeric `created` or `updated` to `createdAt` or `updatedAt`); a wire `object` type tag is dropped.
- **Object tag**: Every body carries a top-level `object: "workspace_bootstrap"`, which the gateway stamps on this route as on any other single object. The wire type declares it as an optional `object` so the spec's key-coverage check sees it; the mapping ignores it and the mapped shape has no such field.
- **Unknown ecosystem-type or tier strings**: Values of `state`, `subscription_tier` and similar fields are passed through unvalidated.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `slug` | string | none (required) | The workspace whose bootstrap to read; the only argument of `fetchWorkspaceBootstrap` |
| API base URL | string | the shared auth client's configured base | Resolved by `authedJson` from the shared auth client (`configureApiBase`); this component hard-codes only the path `/api/v1/workspaces/<slug>/bootstrap` |
| Credentials | access token | the signed-in session | Supplied by the shared authenticated request layer, not by this component |
| Bootstrap stale time | milliseconds | 30000 | How long `startWorkspaceBootstrap` treats an answer as fresh; fixed in source |
## Deep Linking

Not applicable: the component is a request client; it parses no URLs and registers no routes. (The `slug` it takes is the one a bare `/<slug>` page resolves, per the comment on `workspace`.)

## Localization

Not applicable: the component defines no user-facing strings. The `reason` text on `unavailableFeatures` is passed through from the backend unchanged.

## Accessibility Options

Not applicable: the component has no visual surface, so Reduce Motion, Increase Contrast and Differentiate Without Color do not apply.

## Feature Flags

Not applicable: the source reads no flag. A caller decides whether to use the bootstrap instead of the individual queries.

## Analytics

Not applicable: the source emits no analytics event.

## Privacy

- **Data collected**: None by this component. It reads the caller's workspace list (slug, name, type, ecosystem ids), workspace preference slug, feature rows and the feature catalog from the backend.
- **Storage**: None. The mapped result is returned to the caller and not stored here.
- **Transmission**: One authenticated GET to the backend; the slug travels in the path, and credentials travel as the shared auth layer sends them.
- **Retention**: None in this component; retention is the caller's cache policy.

## Logging

Not applicable: the source makes no log call.

## Platform Notes

- **SwiftUI**: Port the request as an `async throws` function over `URLSession` with the app's authenticated request layer; percent-encode the slug with `addingPercentEncoding` using the path-segment allowed set (`urlPathAllowed` leaves `/` unescaped, so remove it). Decode with `Codable` structs using `convertFromSnakeCase`, with `Optional` fields where the wire is nullable, and map the `canManage` default and the `features` null-versus-empty distinction explicitly because `Codable` treats a missing and a `null` key the same. Seed the app's observable store from the result.
- **Compose**: Use a suspend function over OkHttp or Ktor with kotlinx.serialization data classes (`@SerialName` for snake_case, nullable types with `null` defaults). Encode the slug with `Uri.encode`. Keep `features` and `unavailableFeatures` as `List?` so `null` stays distinct from an empty list, and populate the app's cache or `StateFlow` from the result.
- **React/Web**: The source platform. The module is `packages/web/packages/data/src/workspace-bootstrap.ts`, with its test in `packages/web/packages/data/src/__tests__/workspace-bootstrap.test.ts`. It uses `authedJson` from the package's `http` module, `enc` (`encodeURIComponent`) from `client-helpers`, and `fromV1` from `v1-case`; the catalog and feature mappers are imported from `ecosystems/ecosystem-features`. The mapper is exported separately so tests need no fetch. The seed and start live in `packages/web/packages/data/src/workspace-bootstrap-seed.ts` (test `__tests__/workspace-bootstrap-seed.test.ts`), on TanStack Query's `fetchQuery`, `getQueryState` and `setQueryData(key, value, { updatedAt })`. Wire types are hand-written because the package boundary forbids importing the API types package.
- **AppKit / UIKit**: The same as SwiftUI for the request and decoding: `URLSession` data task or `async` call with `Codable`, no UI-framework dependency. Call it from a controller or a store object and update the view layer from the result on the main actor.
- **WinUI 3**: Write a static or injected client class with `async Task<WorkspaceBootstrap> FetchWorkspaceBootstrapAsync(string slug, CancellationToken ct = default)` over a shared `HttpClient` (typically from `IHttpClientFactory`, with the bearer token added by a `DelegatingHandler`). Build the URL with `Uri.EscapeDataString(slug)`. Deserialize with `System.Text.Json` into records using `JsonNamingPolicy.SnakeCaseLower` (.NET 8 and later) or `[JsonPropertyName]`; declare `features` and `unavailable_features` as nullable `List<T>?` so `null` stays distinct from empty, and `can_manage` as `bool?` so the `!= false` default can be reproduced. Make the pure mapper a separate static method for unit tests. Call `response.EnsureSuccessStatusCode()` or map 401 and 404 to typed exceptions, since `HttpClient` does not throw on a status by itself, unlike `authedJson`. Unlike the source, a `CancellationToken` is available at no cost and SHOULD be threaded through. Consume the result in a view-model (`INotifyPropertyChanged`, `ObservableCollection<WorkspaceBootstrapRow>` for `workspaces`) and seed whatever cache the app uses; store anything persisted with `Windows.Storage.ApplicationData`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/workspace-bootstrap.ts` | confirmed (1.0.0) |
| web | `packages/web/packages/data/src/workspace-bootstrap-seed.ts` | planned |
| web | `packages/web/packages/data/src/server/workspace-bootstrap.ts` | unverified |
| web | `packages/web/packages/data/src/workspace-server-seed.tsx` | unverified |

## Design Decisions

**Decision**: One request replaces the load waterfall, and every mapped field lines up with a query a hook already reads.
**Rationale**: The module's header comment records that a workspace load otherwise reads the workspace list, preferences, default ecosystem, hub-data ecosystem, features, availability and catalog in sequence. Matching each field to an existing query lets a caller seed those caches so the hooks never ask.
**Approved**: pending

**Decision**: `features` and `unavailableFeatures` stay `null` when the server did not read them, rather than becoming empty arrays.
**Rationale**: The doc comment on `WorkspaceBootstrap` says a team, a workspace with no default ecosystem, or a caller who may not read its features gets `null`, and that a caller seeds nothing from a `null` so the hook asks for itself. An empty array would seed a false "none".
**Approved**: pending

**Decision**: `canManage` defaults to `true` unless the wire value is exactly `false`.
**Rationale**: The mapping writes `can_manage !== false`, so an older or partial body that omits the flag grants the permission in the mapped shape. The backend still enforces the permission; this default only affects what a caller may show. The source states no reason for the choice.
**Approved**: pending

**Decision**: The wire types are hand-written in this module instead of imported from the API types package.
**Rationale**: The header comment says `tools/check_boundaries.py` refuses that import from this package; the types are instead held to the spec by the API types package's `data-workspace-bootstrap-wire.test-d.ts`, which imports the other way round.
**Approved**: pending

**Decision**: The mapping is a separate pure function from the fetch.
**Rationale**: The doc comment on `toWorkspaceBootstrap` says it is pure "so a test can pin the mapping without a fetch".
**Approved**: pending

**Decision**: The component does no validation, retry, timeout or de-duplication.
**Rationale**: The source applies the wire body as given and relies on `authedJson` for transport and errors. A body missing a required field (`workspaces`, `catalog`) throws a `TypeError` rather than a described error; the backend owns the response shape, and the type-level wire test guards drift.
**Approved**: pending

**Decision**: The seed runs inside the query function, and `startedAt` is taken there.
**Rationale**: A caller that joins a request in flight neither seeds a second time nor moves the clock that decides which keys are fresher than the bootstrap.
**Approved**: pending

**Decision**: The seed never overwrites a key holding data newer than the request's start.
**Rationale**: A prefs PUT or an invalidation's refetch that lands while the bootstrap is in flight carries newer data than the bootstrap's snapshot; overwriting it would roll the cache back.
**Approved**: pending

**Decision**: `writeWorkspaceBootstrap` is the seed without its session check, and the seed calls it.
**Rationale**: On the server there is no token in storage to check against; the session is the cookie's, which the server component already read. Splitting the write out lets the server seed reuse every key rule without a second copy, and filing the answer under its resolved slug's bootstrap key inside the write replaces the start's own `~home` filing. (workspace-load-perf phase 7.)
**Approved**: pending

**Decision**: The server reads the bootstrap with `fetch` straight to the backend, on its own entry `@adh-sdk/data/server`, and hands the browser the wire body unmapped.
**Rationale**: The browser client goes through `authedJson`, which reads storage and refreshes tokens: neither exists on the server. The mapping helpers sit in modules marked "use client", which a server module receives as client references, so the mapping runs in `WorkspaceServerSeed` instead. The read never throws, so a slow or failed backend costs the page its head start and nothing more.
**Approved**: pending

**Decision**: In the browser the seed hydrates through a `HydrationBoundary` from a scratch client, and only for the same subject.
**Rationale**: Writing straight into the browser singleton during render would notify its subscribers mid-render and could roll back an entry the browser already holds newer (an IndexedDB restore). The boundary adds new keys during render and replaces an existing one only when the seed is newer, in an effect. Checking the subject guards against a cookie that outlived a sign-out whose DELETE failed.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-set-connection-and-read-timeouts ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | Access Patterns |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Access Patterns |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes: the module holds only the wire types, the pure mapping and the one fetch; transport, case mapping and the feature and catalog row mappers come from `http`, `v1-case` and `ecosystems/ecosystem-features`, and the cache keys it must agree with are built in the hook modules. `must-unit-test-business-logic` is partial: `workspace-bootstrap.test.ts` covers the request path, the full mapping, the null cases and the key builders, but no test asserts the `canManage` default, an empty array versus `null`, omitted ecosystem ids, or an error status. `should-return-typed-errors` is partial: failures reach the caller through the rejected promise, but a malformed body surfaces as a bare `TypeError` rather than a described error. `must-set-connection-and-read-timeouts` and `should-back-off-with-full-jitter` fail: the component sets neither, and the request layer it calls is not part of this component's sources. `must-require-tls-1-2-minimum` is partial: the component sends an authenticated GET on a relative `/api` path and leaves scheme and certificate handling to the shared request layer. `should-collect-only-what-is-needed` passes: the component reads one route and keeps nothing.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.3.0 | 2026-12-03 | Mike Fullerton | writeWorkspaceBootstrap (the seed without its session check, also filing the answer under its slug's bootstrap key); the server read fetchWorkspaceBootstrapWire on @adh-sdk/data/server (never throws, raw wire); WorkspaceServerSeed (server write into the render's client, same-subject HydrationBoundary in the browser, session hint, useServerSeedWorkspaces); vectors 027-039. Review fixes: the browser never keys by the session hint, and useServerSeedWorkspaces answers null once the stored subject is no longer the seed's (vector 040); fetchWorkspaceBootstrapWire checks the body's shape with the exported isWorkspaceBootstrapWire and answers null for a wrong one, and a seed whose wire does not map renders its children bare (vectors 041-042); writeWorkspaceBootstrap takes an optional requestedSlug and the server seed passes its slug, so an answer that resolved to another slug is also filed where the page's hooks read (vectors 043-044); WorkspaceServerSeed declares its ReactElement return type. server-entry-no-client-modules allows rendering a client component, the one reach the boundary checker now permits. Its end-to-end flow (a server-seeded workspace page) is covered by the hub's Playwright suite, not here: no adhsdk app mounts the seed. |
| 1.2.0 | 2026-12-03 | Mike Fullerton | The ecosystem ids are expandable in the spec; the wire types say V1Id and the mapping reads them through v1Id |
| 1.1.0 | 2026-12-03 | Mike Fullerton | Seed and start: HOME_WORKSPACE (~home), seedWorkspaceBootstrap writes each field into the key its hook reads (fresher entries kept, nulls seed nothing), startWorkspaceBootstrap shares one request on the toolkit client, files a ~home answer under its resolved slug and never throws; an answer for a session that has since changed (tenant or token subject) seeds and caches nothing; vectors 016-026. |
| 1.0.4 | 2026-12-03 | Mike Fullerton | Vector workspace-bootstrap-001 also asserts request-no-extras: no query string and no body. |
| 1.0.3 | 2026-12-03 | Mike Fullerton | Vector workspace-bootstrap-015: a feature row with no provisioned_by maps to provisionedBy null, with its test. |
| 1.0.2 | 2026-12-03 | Mike Fullerton | Record the gateway object stamp workspace_bootstrap on the body, declared optional on the wire type and ignored by the mapping. |
| 1.0.1 | 2026-12-03 | Mike Fullerton | State that features and unavailableFeatures are the default ecosystem's and are seeded under ecosystemFeatureKeys.provisioned/availability(defaultEcosystem.id). |
| 1.0.0 |  |  | Initial recipe: the workspace bootstrap client, its wire and mapped types, and the pure mapping. |
