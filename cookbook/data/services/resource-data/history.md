
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.4.1 | 2026-12-03 | Mike Fullerton | prefetchQueryQuietly(client, options) is the one quiet-prefetch body, exported for any query a pane reads: never throws, removes the entry only while still in error, retry false unless given; the resource warmers sit on it and the feature first-read warmers use it instead of local copies. |
| 1.4.0 | 2026-12-03 | Mike Fullerton | Key builders are public (resourceListQueryKey(tenantId, cacheKey), resourceItemQueryKey(tenantId, cacheKey, id)); prefetchResourceList and prefetchResourceItem warm an entry outside React with the read states' options, skipping fresh data, sharing one quiet-prefetch path with the hover prefetch; vectors 093-101. |
| 1.3.0 | 2026-11-25 | Mike Fullerton | Workspace client follows the branch: workspacesApi.listAll reads through v1List (fromV1, slug cursor) under its own workspace-rows key, notifyWorkspacesChanged sweeps both keys and marks its own event for onWorkspacesChangedElsewhere, the slug check reads /api/v1/handles, and the hand-written WorkspaceRow is held to the spec by the adh-api-types wire-fit gate. |
| 1.2.2 | 2026-11-14 | Mike Fullerton | Conformance tests added (client-helpers, config, workspaces, ftd-storage, http, tenant, use-resource-item, use-resource-list, workspace-prefs, workspaces-changed; 85 of 85 vectors); vectors 075-077 and their two requirements corrected to the source's real /api/v1/account endpoints; unit-test-coverage now passed. |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Hub framing removed: vector ids take this spec's own name, and the ADH host's default names move to Platform Notes as the web implementation's shipped values. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Key prefixes and event name are configuration; reload-without-id restated as current behavior with pending decision; add separation-of-concerns and unit-test-coverage. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to data/services/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial recipe. |
