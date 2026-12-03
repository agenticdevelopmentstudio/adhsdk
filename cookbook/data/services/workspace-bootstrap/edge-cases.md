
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
- **`~home` then the resolved slug**: The answer for `~home` is also filed under the slug it resolved to, so `/<slug>` after `/home` reads it from cache; a direct `/<slug>` answer is not filed under `~home`.
- **No token, or a tenant-less token**: With no access token the start sends nothing and resolves `null`; a token with no tenant claim uses a `null` tenant segment, as the hooks' keys do.
- **Extra wire properties**: A wire workspace row carrying properties beyond the declared ones passes through `fromV1`, which camelizes them (and maps a numeric `created` or `updated` to `createdAt` or `updatedAt`); a wire `object` type tag is dropped.
- **Object tag**: Every body carries a top-level `object: "workspace_bootstrap"`, which the gateway stamps on this route as on any other single object. The wire type declares it as an optional `object` so the spec's key-coverage check sees it; the mapping ignores it and the mapped shape has no such field.
- **Unknown ecosystem-type or tier strings**: Values of `state`, `subscription_tier` and similar fields are passed through unvalidated.

