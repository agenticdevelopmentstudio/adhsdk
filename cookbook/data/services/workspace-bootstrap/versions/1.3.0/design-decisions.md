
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
