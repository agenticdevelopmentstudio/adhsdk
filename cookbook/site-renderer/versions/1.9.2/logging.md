
Subsystem: `@adh-sdk/site-renderer` | Category: console

| Event | Level | Message |
|-------|-------|---------|
| Adapter throws a non-shape error | error | `site element "<name>" could not be drawn` with the error |
| Component throws while rendering | error | `site element "<name>" could not be drawn` with the error and component stack |

The renderer writes to `console.error` only; it uses no logging library. The sync tool prints `wrote:`, `would change:`, `up to date` and its errors to the standard streams.

