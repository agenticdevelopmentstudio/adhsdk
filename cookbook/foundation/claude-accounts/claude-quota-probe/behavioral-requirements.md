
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

