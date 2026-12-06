
The two error messages are English sentences hardcoded in the error type, with the path, the seconds waited and the `strerror` text interpolated; the source has no localization table.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `timedOut` | Timed out after Ns waiting for the Claude accounts lock at <path> — another process is changing saved accounts. | `.timedOut(path:waited:)` |
| `unavailable` | Couldn't open the Claude accounts lock at <path>: <strerror>. | `.unavailable(path:reason:)` |

