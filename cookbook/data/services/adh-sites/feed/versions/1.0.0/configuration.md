
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `target` | `AdhSiteTarget` or null | required | A manager (`ecosystemId`, `slug`) or a visitor (`owner`, `slug`); `useSiteFeed(null)` reads nothing |
| `signedIn` | `boolean` | `isSiteReaderSignedIn()` | `subscribeToSiteFeed` only: which visitor route and stream to use; `useSiteFeed` reads it itself |
| `cache` | `SiteFeedCache` or null | `null` | `subscribeToSiteFeed` only: the manager's cached reads; ignored for a visitor |
| `onChange` | `() => void` | required | `subscribeToSiteFeed` only: called after each coalesced publish |
| `SITE_FEED_COALESCE_MS` | number | 150 | The window over which changes are published as one |
| `SITE_FEED_TAIL_LINES` | number | 500 | Lines read per stream on the first load and on a resync |
| `SITE_FEED_MAX_LINES` | number | 1000 | Lines kept per stream; also the `limit` of a read after a seq |
| `SITE_FEED_FILE_REFRESH_MS` | number | 600000 | The file list's refetch period while files exist |
| `SITE_FEED_RETRY_MS` | number | 2000 | The wait before the first retry of a failed first load |
| `SITE_FEED_RETRY_MAX_MS` | number | 60000 | The longest wait between first-load retries |

Injected dependencies: the stream transport `connectSse` (its default poll cadence, `DEFAULT_SSE_POLL_INTERVAL_MS`, 20 seconds, is used because the feed passes none), the site reads in `site-client.ts`, the toolkit query client and tenant id (`useToolkitQueryClient`, `useTenantId`) for `useSiteFeed`'s cache, and `isNotFound` from `../http`.

