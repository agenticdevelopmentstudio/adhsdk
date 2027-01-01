
The engine logs through the SDK's logger, as `ClaudeAuthStore` does today, with account names public and no secret.

| Event | Level | Message |
|-------|-------|---------|
| Renewer unreached | error | `accounts: renewer unreachable; installing <name> as saved` |
| Renewal not stored | error | `accounts: renewed <name> but couldn't store it (<error>); installing it anyway` |
| Renewal failed, token untouched | error | `accounts: couldn't renew <name> (<reason>); installing it as saved` |

