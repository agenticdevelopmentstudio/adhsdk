
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `program` | `ClaudeCommandProgram` | none (caller builds it) | Program name, shell function, command words, shell-init and cleared variables, the app name or nil, and the fingerprints file path or nil. |
| `transport` | `any ClaudeAccountsTransport` | none | Where requests go: a daemon connection (Stenographer) or `ClaudeInProcessTransport(engine:)`. |
| `terminal` | `any ClaudeTerminal` | none | The terminal the run reads from and execs from; a scripted fake in tests. |
| `stdout`, `stderr` | `ClaudeOutput` | none | The sinks for output. |
| `now` | `Date` | none | The instant used for table durations and expiry arithmetic. |
| `loopInterval` | optional `Duration` | 60 seconds with an `appName`, 300 seconds without | The wait between `usage --loop` passes. |
| `terminalTokenLifetime` | `TimeInterval` | 1800 | Seconds of life a handed-out token must have. |
| `CLAUDE_CODE_OAUTH_TOKEN` | environment | unset | The pin, read by the terminal. |
| the program's `shellInitVariable` and `clearedVariable` | environment | unset | The wrapper flag and the cleared-shell pid. |
| `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` | environment | unset | Unset by `use` and by launch because Claude Code prefers them to the OAuth token. |

