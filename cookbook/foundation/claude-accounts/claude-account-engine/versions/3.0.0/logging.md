
The engine logs through the SDK's logger, as `ClaudeAuthStore` does today, with account names public and no secret.

| Event | Level | Message |
|-------|-------|---------|
| Renewer unreached | error | `accounts: renewer unreachable; installing <name> as saved` |
| Renewal not stored | error | `accounts: renewed <name> but couldn't store it (<error>); installing it anyway` |
| Renewal failed, token untouched | error | `accounts: couldn't renew <name> (<reason>); installing it as saved` |
| Sync skipped, whose login unsure | error | `accounts: left <item key> out of step with Claude Code's login: <reason>` |
| Sync skipped, partial read | error | `accounts: left <item key> out of step with Claude Code's login, not every saved account could be read: <error>` |

