
The backend route `GET /v1/workspaces/{slug}/changes` is a server-sent-event stream that wakes an open workspace when its row, members, access, ecosystems, provisioned features or flags change. This component turns each wake into invalidations of exactly the cache keys that data lives under. The wake carries kinds and ecosystem ids, never rows: every key it names is re-read through the ordinary REST route that already serves it, under the access checks that route already makes.

It has five parts, all in one module:

- the **vocabulary and wire shape**: `WORKSPACE_CHANGE_KINDS` (`workspace`, `members`, `access`, `ecosystems`, `features`, `flags`), the type `WorkspaceChangeKind`, and the payload type `WorkspaceChangesEvent`, written by hand because the data package may not import the API types package (a type-level test in that package holds the kinds to the spec);
- the **kind-to-key table**: `workspaceChangeFilters` maps one kind and a `WorkspaceChangeContext` to the list of `invalidateQueries` filters it makes stale, and `parseWorkspaceChange` reads one `changed` payload;
- the **invalidation**: `invalidateWorkspaceChanges` applies the table (plus the host's `extra` keys) to a query client, fire-and-forget;
- the **pinned freshness**: while a watch is open the pushed keys get a `staleTime` of `WORKSPACE_PUSHED_STALE_MS` (30 minutes) instead of the client's five minutes, through `workspacePushedPrefixes` and `workspacePushedStaleTime`, which reads a count of open watches;
- the **watch**: `watchWorkspaceChanges` opens the stream for one workspace and returns a handle, and the React hook `useWorkspaceChanges` keeps one watch open for the mounted workspace.

Several keys in the table are built in feature packages that sit above this one, so they are named as strings in `WORKSPACE_CHANGE_FEATURE_KEYS`; a test in each of those packages checks the name against the key the package builds. A host's own keys never appear here and arrive through `extra`. The transport is the shared stream helper (`connectSse`), the cache is the toolkit query client ([adhsdk.ingredient.data.services.query-cache](cookbook:0fcd16c1-a8da-4184-b63f-97b68ed6378d)), and the bootstrap key it invalidates belongs to [adhsdk.ingredient.data.services.workspace-bootstrap](cookbook:79098ad4-9f25-402b-86a5-0b4ffb9a5258). It has no visual surface.

