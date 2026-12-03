---
id: 79098ad4-9f25-402b-86a5-0b4ffb9a5258
title: "Workspace Bootstrap"
type: ingredient
version: 1.0.4
status: review
language: en
created: 2026-12-03
modified: 2026-12-03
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
- two functions: `toWorkspaceBootstrap`, a pure mapping from the wire body to the mapped shape, and `fetchWorkspaceBootstrap`, one authenticated GET that applies it.

Each mapped field corresponds to the query a hook already reads, so a caller can seed those query caches from one bootstrap and the hooks never ask. The component itself seeds nothing: it holds no cache, no state and no subscription. The cache keys it is meant to line up with are built by `ecosystemFeatureKeys`, `workspaceDefaultEcosystemKey` and `workspaceHubEcosystemKey`, which belong to other modules. The case mapping is the shared `fromV1` helper ([adhsdk.ingredient.data.services.v1-case](cookbook:92720f75-89b0-484f-8c0c-403fadc40179)) and the request is the shared `authedJson` ([adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)). It has no visual surface.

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
- **workspace-single**: `workspace` MUST be the mapped row the server sent as `workspace`; the mapping MUST NOT search `workspaces` for it.
- **workspaces-order**: `workspaces` MUST keep the order of the wire array and the same number of rows.
- **prefs-slug**: `prefs` MUST be `{ slug }` when the wire `prefs.slug` is not `undefined`, and `{}` otherwise, including when `prefs` itself is absent.
- **default-ecosystem-mapped**: `defaultEcosystem` MUST be `{ id, canManage }` taken from the wire `default_ecosystem`, and `null` when that field is `null` or absent.
- **can-manage-default-true**: `canManage` MUST be `false` only when the wire `can_manage` is exactly `false`; any other value, a missing one included, MUST yield `true`.
- **hub-ecosystem-id**: `hubEcosystemId` MUST be the wire `hub_ecosystem_id`, and `null` when it is `null` or absent.
- **features-null-passthrough**: `features` MUST be `null` when the wire `features` is `null` or absent, and otherwise each row mapped by `toProvisionedFeature` in order. An empty wire array MUST map to an empty array, not `null`.
- **features-row-mapping**: Each provisioned row MUST map `feature_key` to `featureKey`, `provisioned_at` to `provisionedAt` and `provisioned_by` to `provisionedBy` (`null` when absent), and MUST map `updated` to `updatedAt` as an ISO timestamp when `updated` is a number and unchanged when it is a string.
- **unavailable-null-passthrough**: `unavailableFeatures` MUST be `null` when the wire `unavailable_features` is `null` or absent, and otherwise a new array of `{ key, reason }` objects in order, carrying no other wire property.
- **null-means-not-read**: A `null` `features` or `unavailableFeatures` MUST be treated by the contract as "the server did not read them" (a team, no default ecosystem, or a caller who may not read its features), and a caller MUST NOT seed a cache from it.
- **catalog-mapped**: `catalog` MUST be every wire catalog row mapped by `toCatalogFeature`, in order, as a non-null array.
- **catalog-optional-keys**: A mapped catalog entry MUST carry `featureSite`, `comingSoon`, `requiresFeatures`, `allowedIn`, `automaticIn`, `includedWith` and `setEntries` only when the wire row supplies a value for them (`setEntries` only when the wire `set_entries` carries a permission or a non-empty limits list), and MUST always carry `key`, `label`, `description` and `subscriptionTier`.
- **no-input-mutation**: `toWorkspaceBootstrap` MUST NOT modify the wire body it is given.
- **wire-types-handwritten**: The wire types MUST be declared in this module rather than imported from the API types package, which the package-boundary check (`tools/check_boundaries.py`) refuses; their agreement with the backend spec is held by the API types package's `data-workspace-bootstrap-wire.test-d.ts`.
- **exports**: The package index MUST export `fetchWorkspaceBootstrap`, `toWorkspaceBootstrap` and the types `WorkspaceBootstrap`, `WorkspaceBootstrapRow`, `WorkspaceBootstrapRowWire` and `WorkspaceBootstrapWire`.
- **no-shared-state**: The component MUST keep no module-level state, so concurrent calls for the same or different slugs are independent.
- **seeding-key-contract**: The caches a caller seeds from a bootstrap MUST use the same keys the hooks read (`ecosystemFeatureKeys.catalog`, `ecosystemFeatureKeys.provisioned(id)`, `ecosystemFeatureKeys.availability(id)`, `workspaceDefaultEcosystemKey` and `workspaceHubEcosystemKey`), or the seed lands in an entry nobody reads; the key builders' test pins those keys. `features` and `unavailableFeatures` are the workspace's DEFAULT ecosystem's, as the backend reads them for the workspace's `defaultEcosystemId`, so a caller MUST seed them under `ecosystemFeatureKeys.provisioned(defaultEcosystem.id)` and `ecosystemFeatureKeys.availability(defaultEcosystem.id)`, never under `hubEcosystemId`, which can name a different ecosystem.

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

The SHOULD-level statements in this recipe: there are none, so no SHOULD vector is omitted. Vectors 009 to 012 are derived from the source and are not asserted by `workspace-bootstrap.test.ts`; the requirements `mapping-pure`, `no-input-mutation`, `wire-types-handwritten`, `exports`, `no-shared-state` and `request-authenticated` are structural and are verified by reading the module and its package index rather than by a numbered vector.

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
- **Concurrent calls**: Each call issues its own request. There is no de-duplication, so two calls for the same slug send two requests, and each result is independent. Single-threaded JavaScript and the absence of module state mean no ordering rule is needed.
- **Extra wire properties**: A wire workspace row carrying properties beyond the declared ones passes through `fromV1`, which camelizes them (and maps a numeric `created` or `updated` to `createdAt` or `updatedAt`); a wire `object` type tag is dropped.
- **Object tag**: Every body carries a top-level `object: "workspace_bootstrap"`, which the gateway stamps on this route as on any other single object. The wire type declares it as an optional `object` so the spec's key-coverage check sees it; the mapping ignores it and the mapped shape has no such field.
- **Unknown ecosystem-type or tier strings**: Values of `state`, `subscription_tier` and similar fields are passed through unvalidated.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `slug` | string | none (required) | The workspace whose bootstrap to read; the only argument of `fetchWorkspaceBootstrap` |
| API base URL | string | the shared auth client's configured base | Resolved by `authedJson` from the shared auth client (`configureApiBase`); this component hard-codes only the path `/api/v1/workspaces/<slug>/bootstrap` |
| Credentials | access token | the signed-in session | Supplied by the shared authenticated request layer, not by this component |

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
- **React/Web**: The source platform. The module is `packages/web/packages/data/src/workspace-bootstrap.ts`, with its test in `packages/web/packages/data/src/__tests__/workspace-bootstrap.test.ts`. It uses `authedJson` from the package's `http` module, `enc` (`encodeURIComponent`) from `client-helpers`, and `fromV1` from `v1-case`; the catalog and feature mappers are imported from `ecosystems/ecosystem-features`. The mapper is exported separately so tests need no fetch. Wire types are hand-written because the package boundary forbids importing the API types package.
- **AppKit / UIKit**: The same as SwiftUI for the request and decoding: `URLSession` data task or `async` call with `Codable`, no UI-framework dependency. Call it from a controller or a store object and update the view layer from the result on the main actor.
- **WinUI 3**: Write a static or injected client class with `async Task<WorkspaceBootstrap> FetchWorkspaceBootstrapAsync(string slug, CancellationToken ct = default)` over a shared `HttpClient` (typically from `IHttpClientFactory`, with the bearer token added by a `DelegatingHandler`). Build the URL with `Uri.EscapeDataString(slug)`. Deserialize with `System.Text.Json` into records using `JsonNamingPolicy.SnakeCaseLower` (.NET 8 and later) or `[JsonPropertyName]`; declare `features` and `unavailable_features` as nullable `List<T>?` so `null` stays distinct from empty, and `can_manage` as `bool?` so the `!= false` default can be reproduced. Make the pure mapper a separate static method for unit tests. Call `response.EnsureSuccessStatusCode()` or map 401 and 404 to typed exceptions, since `HttpClient` does not throw on a status by itself, unlike `authedJson`. Unlike the source, a `CancellationToken` is available at no cost and SHOULD be threaded through. Consume the result in a view-model (`INotifyPropertyChanged`, `ObservableCollection<WorkspaceBootstrapRow>` for `workspaces`) and seed whatever cache the app uses; store anything persisted with `Windows.Storage.ApplicationData`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/workspace-bootstrap.ts` | confirmed (1.0.0) |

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

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | partial | Best Practices |
| [adc.check.access-patterns.timeout-configuration](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dc15eb62-a72c-5b09-b9e7-c1bed983f499) | failed | Access Patterns |
| [adc.check.access-patterns.retry-with-backoff](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/bcb17bfe-d2d6-53f3-b2af-06b7eea3da61) | failed | Access Patterns |
| [adc.check.security.secure-transport](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0a75f61f-9508-506e-b92e-0f5b29a91c95) | partial | Security |
| [adc.check.privacy-and-data.data-minimization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/991d2adb-3f9a-524d-8218-529592614159) | passed | Privacy and Data |

`separation-of-concerns` passes: the module holds only the wire types, the pure mapping and the one fetch; transport, case mapping and the feature and catalog row mappers come from `http`, `v1-case` and `ecosystems/ecosystem-features`, and the cache keys it must agree with are built in the hook modules. `unit-test-coverage` is partial: `workspace-bootstrap.test.ts` covers the request path, the full mapping, the null cases and the key builders, but no test asserts the `canManage` default, an empty array versus `null`, omitted ecosystem ids, or an error status. `explicit-error-handling` is partial: failures reach the caller through the rejected promise, but a malformed body surfaces as a bare `TypeError` rather than a described error. `timeout-configuration` and `retry-with-backoff` fail: the component sets neither, and the request layer it calls is not part of this component's sources. `secure-transport` is partial: the component sends an authenticated GET on a relative `/api` path and leaves scheme and certificate handling to the shared request layer. `data-minimization` passes: the component reads one route and keeps nothing.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.4 | 2026-12-03 | Mike Fullerton | Vector workspace-bootstrap-001 also asserts request-no-extras: no query string and no body. |
| 1.0.3 | 2026-12-03 | Mike Fullerton | Vector workspace-bootstrap-015: a feature row with no provisioned_by maps to provisionedBy null, with its test. |
| 1.0.2 | 2026-12-03 | Mike Fullerton | Record the gateway object stamp workspace_bootstrap on the body, declared optional on the wire type and ignored by the mapping. |
| 1.0.1 | 2026-12-03 | Mike Fullerton | State that features and unavailableFeatures are the default ecosystem's and are seeded under ecosystemFeatureKeys.provisioned/availability(defaultEcosystem.id). |
| 1.0.0 |  |  | Initial recipe: the workspace bootstrap client, its wire and mapped types, and the pure mapping. |
