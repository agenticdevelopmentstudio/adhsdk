
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `slug` | string | none (required) | The workspace whose bootstrap to read; the only argument of `fetchWorkspaceBootstrap` |
| API base URL | string | the shared auth client's configured base | Resolved by `authedJson` from the shared auth client (`configureApiBase`); this component hard-codes only the path `/api/v1/workspaces/<slug>/bootstrap` |
| Credentials | access token | the signed-in session | Supplied by the shared authenticated request layer, not by this component |
| Bootstrap stale time | milliseconds | 30000 | How long `startWorkspaceBootstrap` treats an answer as fresh; fixed in source |
