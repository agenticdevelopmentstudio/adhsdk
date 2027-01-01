---
title: "Claude Quota Probe"
type: ingredient
language: en
license: MIT
summary: "The one request that measures a saved Claude credential's quota, how its reply becomes a reading or an error, and the burn rate of each quota window; shared by the daemon and claude-accounts."
platforms:
  - swift
  - macos
tags:
  - foundation
  - claude-accounts
  - quota
  - burn-rate
depends-on:
  - 50bc989e-11ef-4580-883c-364e294583db
  - 94bac7a5-3fc6-463d-86d1-7c59350cd7cb
related:
  - 762008bf-160b-4b64-abc5-c317a382ce90
  - 3f1efb26-3dfb-4e6c-bbbc-32609151ce78
  - ea580796-8b16-4832-b11d-ad3cae991ecd
  - d457c4d4-005c-4fcb-a3a6-3e1680bcb561
references: []
approved-by: ""
approved-date: ""
id: ae480b9d-6aa4-4f83-a338-ef3c2fae49f9
version: 2.0.0
status: draft
created: 2026-12-30
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---

# Claude Quota Probe

## Overview

One request that measures a saved Claude credential's quota, one reading of its reply, and one burn-rate formula. Anthropic reports a subscription's 5-hour and 7-day usage only in the `anthropic-ratelimit-unified-*` headers of a real completion, so the probe asks for one token of output and reads the headers.

Two callers use it, and neither has a copy of its own:

- **The daemon** (`AccountQuotaProbe`, in the database recipe [adhsdk.ingredient.data.storage.database](cookbook:ea580796-8b16-4832-b11d-ad3cae991ecd)). It keeps its cache, its network retry, its last-good-reading rule and its synchronous send on its own queue.
- **`claude-accounts usage`**, through `ClaudeInProcessTransport` ([adhsdk.ingredient.foundation.claude-accounts.claude-accounts-command](cookbook:762008bf-160b-4b64-abc5-c317a382ce90)). It measures in its own process, with Stenographer neither installed nor running.

There are three pieces:

- `ClaudeQuotaProbe`: builds the request, judges the reply, and words a failure.
- `ClaudeQuotaBurnRate`: the burn-rate function, its window widths and its 1 percent threshold.
- `ClaudeQuotaMeasurer`: gets a working token for each saved credential and probes each one once, for the standalone tool. The daemon does not use it.

The reading itself is `AccountQuotaReadingDTO`, and its header parsing belongs to Status Line DTOs ([adhsdk.ingredient.foundation.sessions.wire.status-line-dt-os](cookbook:94bac7a5-3fc6-463d-86d1-7c59350cd7cb)). Refreshing a saved login belongs to the engine ([adhsdk.ingredient.foundation.claude-accounts.claude-account-engine](cookbook:50bc989e-11ef-4580-883c-364e294583db)).

## Behavioral Requirements

### Home

- **shared-home**: `ClaudeQuotaProbe` and `ClaudeQuotaBurnRate` MUST be declared in the foundation framework `AgenticDeveloperHubSDK`, under `SDK/Sources/ClaudeAccounts/`. The accounts command library links that framework directly, and the database framework reaches it through Core.
- **shared-single-copy**: Any other non-test source MUST NOT build the probe request, map its 401 and 403, or compute a burn rate. The daemon's `AccountQuotaProbe` MUST call `ClaudeQuotaProbe` for all of its request building and reply judging.
- **measurer-home**: `ClaudeQuotaMeasurer` MUST be declared in the command library `AgenticDeveloperHubSDKClaudeAccountsCLI`, because only the standalone tool measures this way.

### Functions

- **shared-signatures**: The shared functions MUST be:
  - `ClaudeQuotaProbe.request(token: String, userAgent: String) -> URLRequest`
  - `ClaudeQuotaProbe.headers(from: URLResponse, token: String) throws -> [String: String]`
  - `ClaudeQuotaProbe.isRefusal(_: Error) -> Bool`, true only for the error that `headers(from:token:)` throws for a 401 or 403, so the daemon's last-good-reading rule names no domain or status of its own
  - `ClaudeQuotaProbe.errorText(for: Error, token: String) -> String`
  - `ClaudeQuotaBurnRate.rate(pct: Double?, resetsAt: Int?, windowSeconds: Int, now: Double) -> Double?`

### Request

- **request-line**: The probe MUST be a `POST` to `https://api.anthropic.com/v1/messages` with a timeout of 15 seconds.
- **request-headers**: The request MUST carry `Authorization: Bearer <token>`, `anthropic-version: 2023-06-01`, `anthropic-beta: oauth-2025-04-20`, `Content-Type: application/json` and `User-Agent: <the caller's>`.
- **request-body**: The body MUST be the JSON object with `model` `claude-haiku-4-5`, `max_tokens` 1 and `messages` holding one `user` message whose content is `.`.
- **request-user-agent**: The function that builds the request MUST take the user agent as a parameter with no default, and every caller MUST name its product. Cloudflare answers a default client signature with 403 before the API reads the request.
- **request-user-agent-standalone**: The standalone tool's probe MUST send `<program name> (macOS)`, so `claude-accounts (macOS)`, and MUST NOT send Stenographer's. The daemon sends the one it was built with, by default `Stenographer (macOS)`.

### Reply

- **reply-refused**: Status 401 and status 403 MUST throw an `NSError` with domain `AccountQuota`, the status as its code, and the description `token invalid or expired`. No other status is a refusal.
- **reply-429-is-a-reading**: A 429 MUST be read like a 200. It is the account being out of quota, and it carries the same headers, so a 429 with a 5-hour or 7-day utilization is a reading with its percentages and status (`rejected`) and no error text.
- **reply-other-statuses**: Any other status (2xx, 400, 500, 529) MUST be read by its headers alone. With neither the 5-hour nor the 7-day utilization the reading's error text is `no usage readings in response`; with either, it is a reading.
- **reply-header-map**: The reply's headers MUST be returned as a string-to-string map with lower-cased names, ready for the header initializer of `AccountQuotaReadingDTO`.
- **reply-headers-read**: The reading MUST come from `anthropic-ratelimit-unified-<window>-utilization`, `-reset` and `-status` for the windows `5h`, `7d` and `7d_oi`, parsed as Status Line DTOs specifies.
- **reply-not-http**: A reply that is not an HTTP response MUST throw `URLError(.badServerResponse)`.
- **reply-body-unread**: The body MUST NOT be parsed, stored, logged or put in an error, whatever the status.

### Secrecy

- **secret-header-dropped**: A header whose value contains the token MUST be left out of the header map.
- **secret-error-text**: The error text of a failed probe MUST be the error's localized description with every occurrence of the token replaced by `[token]`, then shortened to the 60-character budget of `String.shortened()`. The replacement MUST come before the shortening, so a cut can never leave part of a token.
- **secret-log**: A log line about a probe MUST name the account and the error text above and nothing else of the account's. It MUST NOT hold the token, a request header or the reply's body.
- **secret-shared-text**: The daemon and the standalone tool MUST both take a failed probe's text from this one function, for the reading and for the log.

### Seam

- **seam-send**: The send step MUST be injectable as an asynchronous function from a `URLRequest` to its body and `URLResponse`, or a thrown error. A test can then feed any status, headers and body, including a body that holds the token, and can count probes. The default sends on an ephemeral `URLSession`.
- **seam-daemon-keeps-its-own**: The daemon MUST keep its existing `prober` seam, its synchronous send and its replaceable session. Between them it MUST use only the shared request builder and the shared reply function.
- **seam-errors-unwrapped**: A transport failure MUST reach the caller as it was thrown, so its domain stays `NSURLErrorDomain` and the daemon's network retry still sees it.

### Getting a token to probe with

These rules are the standalone measurement's. Each saved credential is prepared before any probe is sent.

- **token-setup**: A setup token MUST be probed with as saved.
- **token-saved-login**: A saved login that is not the current machine login MUST be prepared with the engine's `refreshReporting(itemKey:ensuringLifetime:)` and a lifetime of 0, and probed with the access token of the record it returns. There MUST be no second refresh path.
- **token-refresh-only-expired**: That call refreshes only a login whose access token has expired. A login with any time left, or with no recorded expiry, MUST NOT be refreshed. A refreshed pair is stored by the engine before it releases the credentials lock.
- **token-refresh-unstored**: When the engine refreshed a login but could not store the new pair, the measurement MUST keep the engine's rule: the engine logs the error and returns the fresh pair, and that pair is probed with. The old refresh token is already spent, so the pair is never dropped. The reading stays a complete one, with no error text.
- **token-refresh-unstored-reported**: The user MUST be told of that loss, because the saved login is dead once the process ends. The measurement MUST name the credentials it happened to, and `usage` MUST answer the token status of each as `spent`, with the detail `refreshed, but the new login couldn't be stored; log in as <account> with claude and save it again`. The JSON has it in the status's `state` and `detail`, and the table draws the two in its TOKEN column.
- **token-refresh-failed**: When the refresh fails, that credential's reading MUST carry no percentage and an error text: a `ClaudeOAuthRefreshError`'s `shortText` (such as `login spent elsewhere — save it again`), or any other engine or lock error's description shortened. Those texts are fixed wording, an HTTP status, an item key or the system's transport description, and MUST NOT be built from the refresh request or the token endpoint's reply. No probe is sent for it, the saved record is left as the engine left it, and the refresh is not tried again in this measurement.
- **token-current-decided-by-engine**: Whether a saved login is the current machine login MUST be the engine's answer (`machine-login-match` in the engine recipe), by the account named or by the token held, and MUST NOT be judged from the name alone.
- **token-current-unknown**: When the engine cannot tell, the login MUST NOT be refreshed. One whose saved access token has time left, or no recorded expiry, is probed with it as saved. An expired one MUST get the error text `can't tell if Claude Code uses this login; not refreshed`, and no probe is sent for it.
- **token-current-login**: The saved login that is the current machine login MUST be probed with the access token read from Claude Code's own live item, never with the saved copy, which goes stale whenever Claude Code refreshes.
- **token-current-read-only**: Measuring the current machine login MUST NOT refresh it, spend its refresh token, or write to the live item or the saved record. Only Claude Code refreshes it.
- **token-current-same-login**: The live token MUST be read under one hold of the credentials lock that also confirms the saved record is still the current login, so a switch in between cannot put one account's numbers under another's name. A record that is no longer current is prepared as `token-saved-login` says.
- **token-current-expired**: When the live login's own access token has expired, its reading MUST carry the error text `login expired; Claude Code renews it when it next runs` and no percentage, and no probe is sent for it. A live login with no recorded expiry, or one that expires at this very second, counts as having time left, as a saved login does.
- **token-current-unreadable**: When the live item cannot be read, or holds no login, that reading MUST carry the error's description and no percentage. The saved copy MUST NOT be used instead. The description of a failed read MUST come from the keychain tool's error stream alone, never from its output, because its output is the login itself.
- **token-none**: A saved record with no token in it MUST give the error text `no saved token`, and MUST send no request.

### Measuring saved credentials

- **measure-once-each**: One measurement MUST send exactly one probe for each saved credential that has a working token, and MUST NOT retry within the call. An account with both a login and a setup token is two credentials: two probes, each with its own token, and two readings.
- **measure-reading-each**: Every saved credential it was given MUST have exactly one reading, whether it was probed or not.
- **measure-kind**: Each reading MUST carry the account name and the credential kind of the credential it measured: `oauth` or `long-lived`.
- **measure-order**: Readings MUST come back in the order of the saved listing, whatever order the probes finish in.
- **measure-concurrent**: The probes of one measurement SHOULD run at the same time, so slow accounts cost at most one probe timeout between them.
- **measure-isolated-failure**: A failed refresh or probe MUST become that credential's reading, with its error text and no percentage, and MUST NOT stop or change another credential's.
- **measure-outside-the-lock**: The credentials lock MUST be held for a read or a refresh and MUST NOT be held while a probe is on the network. Every credential is prepared, and the lock is released, before the first probe is sent.
- **measure-one-instant**: A measurement MUST read the injected clock once, after every credential has its result, whether or not any probe was sent. That instant MUST be both the document's `measuredAt` and the `now` of every burn rate in it, so the rates can be recomputed from the document.
- **measure-nothing-saved**: With no saved credentials a measurement MUST send nothing and return no readings and a nil `measuredAt`: no round ran.
- **measure-self-contained**: The standalone measurement MUST use no daemon, XPC service or local HTTP endpoint, and MUST read no Stenographer file.
- **measure-only-caller**: Only the `usage` command measures. Listing, `which`, `doctor`, resolving a name, handing out a token and starting `claude` MUST NOT probe, and MUST NOT refresh a login because of this design. The refreshes `token`, a start and `switch` already make are unchanged.

### Burn rate

- **burn-formula**: The burn rate of a window MUST be the share of quota used divided by the share of the window elapsed: `max(pct, 0) / 100 / elapsed`, where `elapsed = (windowSeconds - (resetsAt - now)) / windowSeconds`. 1.0 uses up the quota exactly at the reset.
- **burn-windows**: The 5-hour window MUST be 18000 seconds wide and the 7-day window 604800 seconds. Each window's rate MUST be computed alone, so one can be present while the other is absent. The Fable bucket (`7d_oi`) has no rate, because it is a sub-limit and not a window.
- **burn-minimum-elapsed**: The rate MUST be absent while `elapsed` is below 0.01, and present at exactly 0.01. This threshold MUST have one definition, in `ClaudeQuotaBurnRate`; Core's `UsageQuotaRowDTO.minimumProjectionElapsed` and its two window widths MUST take their values from there.
- **burn-after-reset**: The rate MUST be absent when `elapsed` is above 1, meaning the reset has passed. A reset equal to `now` is `elapsed` 1 and MUST give a rate.
- **burn-far-reset**: A reset more than one window width away makes `elapsed` negative and MUST give no rate.
- **burn-missing-input**: The rate MUST be absent when the percentage or the reset is absent, when the percentage is not finite, when the window width is not above 0, or when the result is not finite.
- **burn-raw-percent**: The rate MUST be computed from the percentage as read, not from a rounded one. A percentage above 100 MUST NOT be capped, a negative one counts as 0, and 0 percent used MUST give 0.0 and not an absent rate.
- **burn-no-trap**: The arithmetic MUST be done in floating point, so a reset at the edge of the integer range gives no rate instead of an overflow.
- **burn-injected-now**: The function MUST take `now` as a parameter, in epoch seconds, and MUST NOT read a clock.

## Appearance

Not applicable: the probe is a request, a reply reader and a formula, not a visual component.

## States

Not a visual component. One credential's measurement ends in one of these states:

| State | Reading |
|-------|---------|
| Measured | Percentages, resets and statuses of the windows the reply carried, and each window's burn rate when it has one; no error text |
| Out of quota (429) | The same as measured, with the status `rejected` |
| Refused (401, 403) | Error text `token invalid or expired`, no percentage, no burn rate |
| Answered without windows | Error text `no usage readings in response`, no percentage, no burn rate |
| Not reached | The transport error's text, no percentage, no burn rate |
| Refresh failed | The refresh error's text; no probe sent |
| Refreshed, not stored | The same as measured; the token status says `spent` and what to do |
| Not known to be another login, expired | Error text `can't tell if Claude Code uses this login; not refreshed`; no probe sent |
| Current login expired | Error text `login expired; Claude Code renews it when it next runs`; no probe sent |
| No token | Error text `no saved token`; no probe sent |

## Accessibility

Not applicable: the probe has no user interface. Its readings are drawn by the command's table and by Stenographer's Usage window.

## Conformance Test Vectors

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

## Edge Cases

- **Null and empty input**: no saved credentials sends nothing (`measure-nothing-saved`). A saved record with no token sends nothing and says so (`token-none`).
- **Partial replies**: a window with a percentage and no reset, or no status, MUST keep the percentage and leave the missing field absent. Without a reset it has no burn rate.
- **Malformed headers**: a utilization that is not a finite number gives no percentage, and a reset in milliseconds is converted, both as Status Line DTOs specifies. A malformed value MUST NOT stop the other window's reading.
- **Boundary values**: exactly 1 percent elapsed and a reset equal to `now` MUST both give a rate; one second before the first, or one second after the second, gives none. A login whose access token expires at this very second counts as having time left, as the engine's lifetime rule says.
- **Over quota**: a utilization of 1.05 MUST read 105 percent, and its rate is not capped.
- **A token that dies between preparing and probing**: the probe answers 401 and the reading says `token invalid or expired`. The next `usage` refreshes it.
- **A 403 that is not about the token**: Cloudflare can answer 403 before the API sees the request. It reads `token invalid or expired` like any 403, as the daemon has always said; naming the user agent is what keeps it from happening.
- **Offline or disconnected state**: every reading carries the transport or refresh error's text, the measurement MUST still complete, and `measuredAt` is set because a round ran.
- **Lock not available**: a lock that times out while one login is being prepared is that credential's error text. A lock that refuses the listing itself refuses the whole `usage`, as the command recipe says.
- **Concurrent access**: two `usage` runs each send their own probes. Two that find the same expired login refresh it once: the engine re-reads the record under the lock, so the second finds the new pair.
- **Cancellation**: a cancelled measurement's unfinished probes end as failed readings. A refresh that already answered is stored by the engine first.
- **An old reading**: a stored rate belongs to the instant it was measured. A view that draws a pace between measurements MUST call the shared function with its own `now`, because the elapsed share moves while the stored rate does not.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `token` | String | required | The bearer token of the credential being measured. |
| `userAgent` | String | required | The product the request names. |
| `send` | asynchronous function from `URLRequest` to body and `URLResponse` | an ephemeral `URLSession` | The network step; a test's stand-in. |
| `now` | Double, epoch seconds | required | The instant a burn rate is computed at. |
| `ClaudeQuotaBurnRate.minimumElapsedShare` | Double | 0.01 | The share of a window that must have elapsed before it has a rate. |
| `ClaudeQuotaBurnRate.fiveHourWindowSeconds`, `sevenDayWindowSeconds` | Int | 18000, 604800 | The window widths. |

The request's address, headers, model and timeout are fixed; no caller changes them. The clock, the vault, the live login, the refresher and the lock are the engine's own seams.

## Deep Linking

Not applicable: the probe has no screen or URL to link to.

## Localization

English literals with no localization table. They travel in a reading's `error_text`.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none) | `token invalid or expired` | A 401 or 403 |
| (none) | `no usage readings in response` | A reply with neither window (Status Line DTOs) |
| (none) | `no saved token` | A saved record with nothing to send |
| (none) | `login expired; Claude Code renews it when it next runs` | The current machine login's live token has expired |
| (none) | `can't tell if Claude Code uses this login; not refreshed` | An expired saved login that may be the current machine login |
| (none) | `refreshed, but the new login couldn't be stored; log in as <account> with claude and save it again` | A token status's detail, after a refresh that could not be stored |
| (none) | `[token]` | Stands in for a token found in an error's description |
| (engine) | the refresh error's `shortText`, or the engine error's description | A refresh or a live read that failed |
| (system) | the error's localized description | A transport failure; the system localizes it |

## Accessibility Options

Not applicable: the probe has no visual output, so Reduce Motion, Increase Contrast and Differentiate Without Color do not touch it.

## Feature Flags

Not applicable: the design defines no flag. A caller that does not want a probe does not measure.

## Analytics

Not applicable: the probe records no analytics event.

## Privacy

- **Data collected**: per credential, the account name, its kind, quota percentages, reset times and statuses.
- **Storage**: a refreshed login's new pair, which the engine writes to that account's saved keychain record. The daemon caches its readings in memory; the standalone tool prints them and exits.
- **Transmission**: one request per credential to `api.anthropic.com`, carrying that credential's token in `Authorization` and nothing else about the account. The probe spends a very small amount of the account's quota. An expired saved login's refresh token goes to the token endpoint through the engine.
- **Secrets**: an access token is held only for the request it signs. It reaches no reading, error text or log line (`secret-error-text`, `secret-header-dropped`, `secret-log`). The live login's refresh token is never used.
- **Retention**: none beyond the saved record.

## Logging

The shared functions and the standalone measurer log nothing: the standalone tool's failures are in the readings it prints, and the engine logs its own. The daemon logs a failed probe through its own logger, under the rule in `secret-log`:

| Event | Level | Message |
|-------|-------|---------|
| A probe failed | warning | `account-quota probe failed for <account>: <error text>` |
| The live login's copy has expired and its last reading is kept | info | `account-quota: <account>'s live login copy has expired; keeping its last reading until Claude Code refreshes it` |

## Platform Notes

- **SwiftUI**: Not a view. A SwiftUI usage view draws a live pace by calling the burn-rate function with its own `now` inside a `TimelineView`; it does not redraw a stored rate.
- **Compose**: Port the request builder and the burn rate as pure Kotlin functions. Send with `OkHttp` or `HttpURLConnection` behind a suspend function type, and run the probes with `coroutineScope` and `async`, awaited in listing order.
- **React/Web**: A browser page cannot hold these tokens or call this address across origins. In Node, use `fetch` with `AbortSignal.timeout(15000)`, `Object.fromEntries(response.headers)` for the lower-cased map, and `Promise.all` over probes that each catch their own failure.
- **AppKit / UIKit**: The source platform. `ClaudeQuotaProbe.swift` and `ClaudeQuotaBurnRate.swift` import only Foundation, so they build for every platform the foundation framework does. The daemon bridges `URLSession.dataTask` to its queue with a semaphore; the standalone tool uses `URLSession.data(for:)` in a task group. The live item is read through the engine's `ClaudeLiveLogin.credential()`.
- **WinUI 3**: Use one `HttpClient` with `Timeout` 15 seconds and a `HttpRequestMessage` per probe. Set `User-Agent` with `TryAddWithoutValidation`, read `response.Headers` into a dictionary with lower-cased keys, and await `Task.WhenAll` over probes that each catch their own exception. `HttpClient` does not throw for a 429 unless `EnsureSuccessStatusCode` is called, so do not call it.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/ClaudeAccounts/ClaudeQuotaProbe.swift` | confirmed (2.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/ClaudeAccounts/ClaudeQuotaBurnRate.swift` | confirmed (2.0.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/ClaudeQuotaMeasurer.swift` | confirmed (2.0.0) |

## Design Decisions

**Decision**: `usage` refreshes an expired saved login before probing it, and measures the current machine login with Claude Code's live token without ever refreshing it.
**Rationale**: A saved login's access token lasts about eight hours, so most saved logins would otherwise read as errors. The engine's refresh already holds the lock, re-reads the record and stores the new pair. The current login's refresh token is shared with Claude Code and single use, and its saved copy goes stale, so only the live item gives a true answer. The owner decided this in answer to contract question Q3.
**Approved**: yes

**Decision**: The request and the burn rate live in the foundation framework, not in the accounts engine or in Core.
**Rationale**: `project.yml` gives the command library the engine and the foundation framework, and the command recipe forbids it Core. The database framework links Core, which links the foundation framework, and does not link the engine. The foundation framework is the only one both already reach, it holds the reading type and the token refresher, and using it adds no dependency.
**Approved**: pending

**Decision**: The shared code is the request and the reply, not the send.
**Rationale**: The daemon sends synchronously on its own queue, on a session it replaces after a network loss, and its tests inject at the header map. Sharing one send would mean rewriting that. The parts that must not drift apart are the bytes sent and the meaning of the reply.
**Approved**: pending

**Decision**: The network step is injected below the reply reader.
**Rationale**: A seam that hands back only headers, like the daemon's, cannot show that a token in a reply's body stays out of the error text.
**Approved**: pending

**Decision**: An error's text is its own description with the token removed, not a fixed phrase per failure.
**Rationale**: The daemon already shows the system's description, such as `The Internet connection appears to be offline.`, and its text should not change. The replacement guards against an error from below that does hold the token.
**Approved**: pending

**Decision**: A 403 always reads `token invalid or expired`.
**Rationale**: It is the daemon's present text, and its last-good-reading rule treats 401 and 403 alike. A 403 from Cloudflare is worded wrongly, which naming the user agent prevents.
**Approved**: pending

**Decision**: One measurement uses one instant for `measuredAt` and for every burn rate.
**Rationale**: A reader can recompute each rate from the document. The probes run together and each has the same 15-second timeout, so the shared instant is close to every reply.
**Approved**: pending

**Decision**: The formula is the one Stenographer's Usage window uses, moved without a change of result.
**Rationale**: The window and `claude-accounts` must not show different paces for the same numbers. Its integer subtraction becomes floating point, which gives the same values for every real reset and does not overflow on an absurd one.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |

This is judged against the code. `should-separate-ui-logic-and-data` passes because the request, the reply, the formula and the measuring are separate, and the send is injected. `must-unit-test-business-logic` is partial: `claude-quota-probe-039` is a search of the sources and has no test; the request, the reply, the burn rate, the measurement and the daemon's round have theirs. `should-return-typed-errors` passes because every reply and failure has a defined reading. `must-leave-consistent-state-on-timeout` passes on the 15-second timeout, and `should-fail-gracefully-in-production-loudly-in-debug` because one account's failure leaves the others' readings whole. `must-not-log-pii` passes because the only text logged is the account's name and an error text with the token removed. `must-make-user-facing-strings-localizable` fails because the error texts are English literals.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-31 | Mike Fullerton | The current login is decided by the engine, a refreshed login that could not be stored is reported, and the code exists |
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-12-30 | Mike Fullerton | The shared refusal test isRefusal joins the shared functions, and a failed read of the live login is worded without the tool's output |
| 1.0.0 | 2026-12-30 | Mike Fullerton | Initial creation, written before the code exists: the shared probe request, reply, error texts and burn rate, and the standalone measurement with its refresh of expired saved logins |
