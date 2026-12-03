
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
