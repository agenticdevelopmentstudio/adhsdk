
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `program` | `ClaudeCommandProgram` | none (caller builds it) | Program name, shell function, command words, shell-init and cleared variables, the app name or nil, the fingerprints file path or nil, and whether it offers unattended use. |
| `transport` | `any ClaudeAccountsTransport` | none | Where requests go: a daemon connection (Stenographer) or `ClaudeInProcessTransport(engine:)`. |
| `terminal` | `any ClaudeTerminal` | none | The terminal the run reads from and execs from; a scripted fake in tests. |
| `stdout`, `stderr` | `ClaudeOutput` | none | The sinks for output. |
| `now` | `Date` | none | The instant used for table durations and expiry arithmetic. |
| `loopInterval` | optional `Duration` | 60 seconds with an `appName`, 300 seconds without | The wait between `usage --loop` passes. |
| `terminalTokenLifetime` | `TimeInterval` | 1800 | Seconds of life a handed-out token must have. |
| `programCheck` | `ClaudeProgramCheck` | the real check over the process's `PATH` | Finds the `claude` to start and says whether it is Anthropic's. |
| `PATH` | environment | unset | Searched once per start for `claude`. |
| `CLAUDE_CODE_OAUTH_TOKEN` | environment | unset | The pin, read by the terminal; set for a started `claude`. |
| `CLAUDE_ACCOUNTS_STARTED_AS` | environment | unset | Set for a started `claude`: the fingerprint of its token and the account's name. |
| the program's `shellInitVariable` and `clearedVariable` | environment | unset | The wrapper flag and the cleared-shell pid. |
| `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` | environment | unset | Unset by `use` and by launch because Claude Code prefers them to the OAuth token. |
| `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX`, `CLAUDE_CODE_USE_FOUNDRY`, `CLAUDE_CODE_USE_MANTLE`, `CLAUDE_CODE_USE_ANTHROPIC_AWS`, `CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD` | environment | unset | Unset by `use` and by launch for the same reason (`start-outranking`). |
| `CLAUDE_CODE_SIMPLE` | environment | unset | Unset by `use` and by launch because it turns the OAuth token off (`start-outranking`). |
| The gateway, hand-over, host app and account label names of `outranking-list` (engine recipe) | environment | unset | Unset by `use` and by launch because each would make `claude` use, or claim, another account (`start-outranking`). |
| `BUN_OPTIONS`, `NODE_OPTIONS` | environment | unset | Unset by launch, so the caller's code is not loaded into the checked `claude` (`start-runtime-options`). |

