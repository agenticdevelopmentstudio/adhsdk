
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `ecosystemId` | `string` | required | The ecosystem whose sites a manager call addresses; the hooks take `string \| undefined` and stay off until it is given |
| `slug` | `string` | required | The site within the ecosystem |
| `frameFromList` | `boolean` | `false` | `useManagedSite` only: answer from a cached list row, flagged `isPlaceholderData`, until the site's own read lands |
| `owner` | `string` | required | The owner handle whose visitor list to read |
| `handle` | `string` | required | `saveSiteEcosystemAddress` and the `saveAddress` mutation only: the ecosystem's new handle in its sites' addresses |
| `signedIn` | `boolean` | `isSiteReaderSignedIn()` | `fetchOwnerSites` only: read the signed-in list (`true`) or the anonymous twin (`false`) |
| `state` | `"active" \| "inactive" \| "archived"` | none | `fetchManagedSites` and `useManagedSites` only: list one state |
| `name` | `string` | `file.name` | `uploadManagedSiteFile` only: the file name placed under `/files/` |
| `onProgress` | `(loaded: number, total: number) => void` | none | `uploadManagedSiteFile` only: follows the PUT |
| `signal` | `AbortSignal` | none | `uploadManagedSiteFile` only: aborts the PUT |

`fetchPublicSiteMeta(owner, slug)` reads `API_BACKEND_URL` from the server's environment (each Vercel project, and `.env.local` locally, e.g. `http://localhost:8080`).

Fixed values in source: the metadata read's revalidate period (30 seconds); the page size (200, `SITES_PAGE_LIMIT`, the backend's maximum); the refetch period of the lists and the open site (30 seconds, `SITES_LIST_REFETCH_MS`); and the refetch period of a site's files (10 minutes, `SITE_FILES_REFETCH_MS`, so a change another client made shows; a file's content address does not expire). The browser routes reach the backend through the hub's `/api/:path*` rewrite; the server metadata read calls the backend directly at `API_BACKEND_URL`, without the `/api` prefix; the upload goes through the same rewrite. The hub's proxy must accept a body as large as the backend's file size cap (`proxyClientMaxBodySize` in the hub's `site/site.json`).

