
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `token` | String | required | The bearer token of the credential being measured. |
| `userAgent` | String | required | The product the request names. |
| `send` | asynchronous function from `URLRequest` to body and `URLResponse` | an ephemeral `URLSession` | The network step; a test's stand-in. |
| `now` | Double, epoch seconds | required | The instant a burn rate is computed at. |
| `ClaudeQuotaBurnRate.minimumElapsedShare` | Double | 0.01 | The share of a window that must have elapsed before it has a rate. |
| `ClaudeQuotaBurnRate.fiveHourWindowSeconds`, `sevenDayWindowSeconds` | Int | 18000, 604800 | The window widths. |

The request's address, headers, model and timeout are fixed; no caller changes them. The clock, the vault, the live login, the refresher and the lock are the engine's own seams.

