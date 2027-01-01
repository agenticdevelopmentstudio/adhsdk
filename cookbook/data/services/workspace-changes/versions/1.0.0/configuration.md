
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `tenantId` | string or null | none (required) | The tenant segment of every `resource-list`, `resource-item`, bootstrap and ecosystem key; the hook reads it with `useTenantId()` |
| `slug` | string | none (required) | The workspace's slug as the URL names it, never `~home` |
| `client` | `QueryClient` | the toolkit query client (`getToolkitQueryClient()`; the hook uses `useToolkitQueryClient()`) | The cache that is invalidated and that the `staleTime` is pinned on |
| `extra` | `WorkspaceChangeExtra` | none | A host's own query keys per kind, invalidated by prefix with that kind and pinned with the rest; the hook compares it by JSON value |
| `WORKSPACE_PUSHED_STALE_MS` | milliseconds | 1,800,000 (30 minutes) | `staleTime` of an entry a live watch of its workspace matches and that was fetched after its stream's latest `ready`, while the stream is open; fixed in source |
| `TOOLKIT_STALE_MS` | milliseconds | 300,000 (five minutes) | `staleTime` of every other pinned entry when neither a prior default on its prefix nor the client's default names one; imported from the query module, and the toolkit client's own default |
| `WORKSPACE_ECOSYSTEM_LIST_SEGMENTS` | string list | `ecosystems`, `products`, `games` | Route segments whose resource lists hold the workspace's ecosystems, in the default route shape |
| `pollOnInterval` | boolean | `false` (fixed by this module) | Passed to the shared stream helper so the interval tick only retries the stream |
| Poll interval | milliseconds | 20,000 | The shared helper's `DEFAULT_SSE_POLL_INTERVAL_MS`, the cadence at which the fallback retries the stream |
| Access token | string | the signed-in session | Read by the shared stream helper; this module never reads it |

