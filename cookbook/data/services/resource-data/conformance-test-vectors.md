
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
