
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `ecosystemId` | `string` | required | The ecosystem whose sites a manager call addresses; the hooks take `string \| undefined` and stay off until it is given |
| `slug` | `string` | required | The site within the ecosystem |
| `owner` | `string` | required | The owner handle whose visitor list to read |
| `state` | `"active" \| "inactive" \| "archived"` | none | `fetchManagedSites` and `useManagedSites` only: list one state |
| `name` | `string` | `file.name` | `uploadManagedSiteFile` only: the file name placed under `/files/` |
| `onProgress` | `(loaded: number, total: number) => void` | none | `uploadManagedSiteFile` and `putPresigned`: follows the PUT |
| `signal` | `AbortSignal` | none | `uploadManagedSiteFile` and `putPresigned`: aborts the PUT |

Fixed values in source: the page size (200, `SITES_PAGE_LIMIT`, the backend's maximum) the refetch period of the lists and the open site (30 seconds, `SITES_LIST_REFETCH_MS`), and the refetch period of a site's files (10 minutes, `SITE_FILES_REFETCH_MS`, inside the 15 minutes a presigned GET lives, the backend's `SITE_FILE_URL_TTL_SECONDS`). The routes reach the backend through the hub's `/api/:path*` rewrite; the presigned URL is the storage origin's and is used as the backend gave it.

