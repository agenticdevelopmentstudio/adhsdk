
The shared functions and the standalone measurer log nothing: the standalone tool's failures are in the readings it prints, and the engine logs its own. The daemon logs a failed probe through its own logger, under the rule in `secret-log`:

| Event | Level | Message |
|-------|-------|---------|
| A probe failed | warning | `account-quota probe failed for <account>: <error text>` |
| The live login's copy has expired and its last reading is kept | info | `account-quota: <account>'s live login copy has expired; keeping its last reading until Claude Code refreshes it` |

