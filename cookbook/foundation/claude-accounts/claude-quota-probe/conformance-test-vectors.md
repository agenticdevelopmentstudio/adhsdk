
Stand-in tokens and stand-in accounts only. No vector reaches the network or a real keychain item. Burn rates are compared within 1e-9, because the shares are not exact in binary. A window's headers are written without their `anthropic-ratelimit-unified-` prefix.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| claude-quota-probe-001 | request-line, request-headers, request-body, request-user-agent | Build the request for token `stand-in-token` and user agent `claude-accounts (macOS)` | `POST https://api.anthropic.com/v1/messages`, timeout 15, the five headers as specified, and the body's `model`, `max_tokens` 1 and one `user` message `.` |
| claude-quota-probe-002 | reply-429-is-a-reading, reply-headers-read, burn-windows | Status 429 with `5h-utilization` `1.0`, `5h-status` `rejected`, `7d-utilization` `0.4` and resets 9000 s and 302400 s away | `fiveHourPct` 100, `fiveHourStatus` `rejected`, `sevenDayPct` 40, burn rates 2.0 and 0.8, no error text |
| claude-quota-probe-003 | reply-refused | Status 401, then status 403 | Each throws domain `AccountQuota` with that code; the reading's error text is `token invalid or expired` and no percentage is set |
| claude-quota-probe-004 | reply-other-statuses | Statuses 200, 429, 500 and 529 with no rate-limit header | Error text `no usage readings in response`, no percentage |
| claude-quota-probe-005 | reply-other-statuses | Only the `5h` headers; then only the `7d` headers | That window's fields are set and the other's absent; no error text |
| claude-quota-probe-006 | reply-header-map | Mixed-case names: `Anthropic-Ratelimit-Unified-5h-Utilization: 0.5` | `fiveHourPct` 50 |
| claude-quota-probe-007 | reply-not-http | A plain `URLResponse` | Throws `URLError(.badServerResponse)` |
| claude-quota-probe-008 | reply-body-unread, secret-error-text | Statuses 401, 403, 500 and a 200 without headers, each with a body holding `stand-in-token` | No error text and no output contains `stand-in-token` |
| claude-quota-probe-009 | secret-error-text | A thrown error whose description is 50 characters, then `stand-in-token`, then more text | The error text holds neither the token nor any part of it, and is at most 60 characters |
| claude-quota-probe-010 | secret-header-dropped | `5h-status` holding `stand-in-token`, with a good `5h-utilization` | `fiveHourStatus` absent; `fiveHourPct` set |
| claude-quota-probe-011 | seam-errors-unwrapped, measure-isolated-failure | Three credentials; the second's send throws `URLError(.timedOut)` | Three readings; the second has error text and no percentage; the others are complete; the thrown error's domain is `NSURLErrorDomain` |
| claude-quota-probe-012 | measure-once-each, measure-reading-each, measure-kind, token-setup | One account with a login and a setup token, each with its own headers | Two sends, one per token; two readings, `oauth` and `long-lived`, each with its own numbers |
| claude-quota-probe-013 | measure-order, measure-concurrent | Three credentials whose sends finish in reverse order | Readings in listing order, each matched to its own token |
| claude-quota-probe-014 | token-none | A login record with no saved credential | Error text `no saved token`; no send for it |
| claude-quota-probe-015 | measure-nothing-saved | No saved credentials | No send, no readings, `measuredAt` nil |
| claude-quota-probe-016 | measure-outside-the-lock | A lock that records its holds, an expired saved login, and a send that checks the lock | The lock is held during the refresher's call and free during every send |
| claude-quota-probe-017 | measure-one-instant | A clock that moves on every read | `measuredAt` equals the instant from which both burn rates recompute |
| claude-quota-probe-018 | request-user-agent-standalone | Measure under the `claude-accounts` program | Every request's `User-Agent` is `claude-accounts (macOS)` |
| claude-quota-probe-019 | token-saved-login, token-refresh-only-expired | An expired saved login that is not the current login | One refresher call, the new pair stored, one probe with the new access token, a reading with percentages |
| claude-quota-probe-020 | token-refresh-only-expired | Saved logins with 1 second left, with 5 hours left and with no expiry | No refresher call; each is probed with its saved access token |
| claude-quota-probe-021 | token-refresh-unstored, token-refresh-unstored-reported | An expired saved login whose refresh succeeds and whose save throws, beside a setup token | One probe with the fresh access token; a reading with percentages and no error text; the engine logged the failed save; that login's status is `spent` with the detail, in the JSON and in the table, and the setup token's is unchanged |
| claude-quota-probe-022 | token-refresh-failed, measure-isolated-failure | An expired saved login whose refresh fails, beside a setup token | The login's reading has the refresh error's `shortText` and no percentage, one refresher call and no probe; the setup token's reading is complete |
| claude-quota-probe-023 | token-current-login, token-current-read-only | The current login, with an expired saved copy and a live item that has time left | One probe with the live access token; no refresher call; no write to the vault or the live item |
| claude-quota-probe-024 | token-current-expired | The current login, with an expired live item | Error text `login expired; Claude Code renews it when it next runs`, no percentage, no probe, no refresher call; the other readings are complete |
| claude-quota-probe-025 | token-current-unreadable | The current login, with a live read that throws, then one that finds no login | Error text and no percentage each time; the saved copy's token is never sent |
| claude-quota-probe-026 | token-current-expired | The current login, with a live item that has no recorded expiry, then one that expires at `now` | One probe each time, with the live access token |
| claude-quota-probe-027 | measure-one-instant | Only an expired current login and a record with no token | Two readings with error text, no probe, and `measuredAt` set |
| claude-quota-probe-028 | token-current-same-login | A switch to another account between the listing and the live read | No reading carries the other account's numbers |
| claude-quota-probe-029 | burn-formula | 50 percent, reset 9000 s away, width 18000 | 1.0 |
| claude-quota-probe-030 | burn-formula | 30 percent, reset 16200 s away, width 18000 | 3.0 |
| claude-quota-probe-031 | burn-minimum-elapsed | Width 18000, reset 17821 s away; then 17820 s away | Absent; then present |
| claude-quota-probe-032 | burn-after-reset | Reset 1 s ago; then reset equal to `now` with 80 percent | Absent; then 0.8 |
| claude-quota-probe-033 | burn-far-reset | Width 18000, reset 18001 s away | Absent |
| claude-quota-probe-034 | burn-missing-input | No percentage; no reset; NaN percentage; width 0 | Absent each time |
| claude-quota-probe-035 | burn-raw-percent | At half the window: 0, 120 and -5 percent | 0.0, 2.4 and 0.0 |
| claude-quota-probe-036 | burn-windows | 50 percent, reset 302400 s away, width 604800 | 1.0 |
| claude-quota-probe-037 | burn-no-trap, burn-injected-now | Reset `Int.max`; reset `Int.min`; `now` 1800000000 | Absent each time; no trap |
| claude-quota-probe-038 | burn-formula, burn-minimum-elapsed | Values worked from the formula of Stenographer's `UsageWidgetPresentation.burnRate`, `now` 1800000000: 62.5 percent, reset 1800007200, width 18000; 12 percent, reset 1800518400, width 604800; 3 percent, reset 1800604700, width 604800 | 1.0416666667; 0.84; absent |
| claude-quota-probe-039 | shared-home, shared-single-copy, measurer-home, shared-signatures | Search the non-test sources for the probe's model name and its `AccountQuota` refusal | The model name as a probe body and the refusal are each built in one file, in the foundation framework |
| claude-quota-probe-040 | secret-log, secret-shared-text, seam-daemon-keeps-its-own | A daemon round whose injected header source throws an error holding the stand-in token | The reading's error text and the logged text are both the shared function's and hold no token |
| claude-quota-probe-041 | measure-only-caller, measure-self-contained | Every command but `usage` over a counting send and refresher; then `usage` with no daemon running | No send and no added refresh; then complete readings |
| claude-quota-probe-042 | token-current-decided-by-engine, token-current-read-only | An expired saved login that holds the live item's refresh token, while `~/.claude.json` names no account; the live item expired, then with time left | No refresher call and no write; the expired text, then a reading measured with the live token |
| claude-quota-probe-043 | token-current-unknown | `~/.claude.json` cannot be read and the live item holds another login: a saved login with time left, an expired one and a setup token | No refresher call; the first and the last are measured with their saved tokens; the expired one has the error text and no probe |

