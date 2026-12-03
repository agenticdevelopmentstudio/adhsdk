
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

