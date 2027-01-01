
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `vault` | `any ClaudeAccountVault` | `ClaudeKeychainVault()` | The saved-account store |
| `liveLogin` | `any ClaudeLiveLogin` | `ClaudeMachineLogin()` | Claude Code's login on this Mac |
| `refresher` | `any ClaudeCredentialRefresher` | `ClaudeOAuthRefresher()` | The token endpoint |
| `lock` | `any ClaudeCredentialLocking` | `ClaudeCredentialLock()` | The cross-process lock |
| `lockTimeout` | `Duration` | `.seconds(30)` | How long a switch or refresh waits for the lock |
| `now` | `@Sendable () -> Date` | `Date.init` | The clock for the `fresh` rule |
| `renew` (per call) | optional closure | `nil` | The host's renewal for `switchTo`; nil means the engine renews |

