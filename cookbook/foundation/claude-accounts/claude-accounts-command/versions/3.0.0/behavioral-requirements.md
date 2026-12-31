
### Target and independence

- **target-shape**: The library MUST be a framework target named `AgenticDeveloperHubSDKClaudeAccountsCLI` whose sources are `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/`.
- **target-dependencies**: The target MUST depend on the engine target `AgenticDeveloperHubSDKClaudeAccounts` and on the foundation framework `AgenticDeveloperHubSDK-macOS`, and on no Core, DaemonKit or Stenographer target; its sources MUST NOT import `AgenticDeveloperHubSDKCore`.
- **abstractr-tier**: The library MUST sit in the abstractr tier `apple-claudeaccountscli`, which depends on `apple-claudeaccounts` and `apple-adt`.
- **no-foreign-types**: The library source MUST NOT name `CLICommand`, `CLIContext`, `CLIWriter`, `StenoDaemonError` or any other DaemonKit or Stenographer type.
- **no-steno-literal**: The library source MUST NOT contain the literal `steno`; every place the reference code spelled it comes from a `ClaudeCommandProgram` field.
- **ported-pieces**: The library MUST hold the command (`ClaudeCommand.swift`), the presentation (`ClaudeAccountsPresentation.swift`), the terminal (`ClaudeTerminal.swift`), the shell-init (`ClaudeShellInit.swift`), the transport protocol (`ClaudeAccountsTransport.swift`), the output helpers (`ClaudeCLIOutput.swift`) and the in-process transport (`ClaudeInProcessTransport.swift`).

### Program parameters and entry point

- **program-fields**: `ClaudeCommandProgram` MUST carry seven fields: `name`, `shellFunction`, `commandWords`, `shellInitVariable`, `clearedVariable`, `appName` and `accountFingerprintsPath`. `accountFingerprintsPath` MUST be a required initializer parameter with no default, so every host names its fingerprints file or nil where it builds its program: a host that publishes a file and forgot to pass it would otherwise lose the pinned token's account without a compile error.
- **program-steno-values**: The `steno claude` program MUST have `name` `steno claude`, `shellFunction` `steno`, `commandWords` `["claude"]`, `shellInitVariable` `STENO_SHELL_INIT`, `clearedVariable` `STENO_CLAUDE_CLEARED` and `appName` `Stenographer`.
- **program-standalone-values**: The `claude-accounts` program MUST have `name` `claude-accounts`, `shellFunction` `claude-accounts`, `commandWords` `[]`, and `appName` nil.
- **program-built-by-caller**: The library MUST NOT define the `steno claude` program value; the caller builds it.
- **appname-meaning**: `appName` MUST name what launches for relayed work and what `doctor` checks; nil MUST mean in-process, with no daemon line and no app line in `doctor`.
- **entry-point**: `ClaudeCommandRun.run(arguments:program:transport:terminal:stdout:stderr:now:loopInterval:)` MUST be `async` and MUST return an `Int32` exit code.
- **entry-never-exits**: The entry point MUST NOT call `exit`.
- **entry-takes-everything**: The entry point MUST take its program name, transport, terminal, output sinks, clock and loop interval from its parameters and MUST read none of them from a global.
- **loop-interval-default**: `loopInterval` MUST be optional. When the caller gives none it MUST be 60 seconds for a program with an `appName`, whose daemon answers from its cache, and 300 seconds for one without, because each pass there sends real probes; 300 seconds is the daemon's own measuring interval.
- **output-type**: `ClaudeOutput` MUST wrap one `@Sendable (String) -> Void` and MUST be what `stdout` and `stderr` are.
- **token-lifetime**: A token fetched for `use`, `token` or running as an account MUST be requested with `minimumLifetime` 1800 seconds (`terminalTokenLifetime`, 30 minutes).

### Subcommand dispatch

- **dispatch**: The first argument MUST select the subcommand: `usage`, `list`, `which`, `use`, `clear`, `token`, `save`, `save-login`, `switch`, `forget`, `doctor`, `shell-init`, or `help`, `--help`, `-h`.
- **no-arguments**: With no arguments the command MUST behave as `usage` with no arguments.
- **help-output**: `help`, `--help` and `-h` MUST write the help text to stdout and return 0.
- **help-text**: The help text MUST be the reference text with `steno claude` replaced by the program name and the shell-init line replaced by the program's own: it begins `usage: <name> [command]`, lists each subcommand with the reference descriptions, and ends with the legend `👈 this terminal's account   🔑 the machine-wide login`.
- **unknown-option**: A first argument beginning with `-` that is not a help flag MUST write `unknown option <arg>`, a blank line and the help text to stderr and return 2.
- **launch-fallthrough**: Any other first argument MUST be treated as an account name to run `claude` as once, with the remaining arguments passed through.
- **usage-error-shape**: A usage error MUST write the message, a blank line and the help text to stderr and return 2.
- **shell-init-output**: `shell-init` MUST write the shell script to stdout and return 0.

### Reads

- **usage-fetch**: `usage` MUST send a `usage` request, with `remeasure` true only when `--remeasure` was given, and it is cleared after the first fetch that succeeds (a failed fetch in a loop keeps it); otherwise `remeasure` is omitted.
- **usage-name-filter**: `usage <name>` MUST resolve the name through `accountStates()` first, then send `usage` with `account` set to the exact account name, and show only the tokens and quotas of that account, keeping `measuredAt`. An account with both a login and a setup token keeps both rows and both readings. A name that does not resolve MUST fail before the measuring request is sent, so no account is probed for a mistyped name.
- **usage-only-measures**: `usage` (and no arguments, which is `usage`) MUST be the only command that sends a measuring `usage` request. A daemon transport's `accountStates()` also travels as a plain `usage` request, which the daemon answers from its cache. `use`, `token`, running as an account and `doctor` MUST read the accounts through `accountStates()`; `list`, `switch` and `forget` send `saved`; `which`, `clear`, `save`, `save-login`, `shell-init`, `help` and an unknown option ask for no account states. None of them probes, and none refreshes a login because of measuring.
- **usage-partial-failure**: A reading with an error text MUST NOT make `usage` fail: it prints every reading and returns 0, even when every reading failed.
- **usage-json**: `usage --json` MUST print the (filtered) accounts as JSON instead of the table: snake_case `tokens`, `quotas` and `measured_at`, with `five_hour_burn_rate` and `seven_day_burn_rate` in a reading that has them. An absent value's key is omitted, never null or 0.
- **usage-loop**: `usage --loop` MUST clear the screen with `ESC[H ESC[2J` before each table (not before JSON output), sleep for `loopInterval` after each pass, and repeat until the task is cancelled. Each pass measures once.
- **usage-loop-survives-failure**: In a loop a failed fetch MUST print its reason, wait `loopInterval` and ask again; without `--loop` a failed fetch MUST return 1.
- **list**: `list` MUST send a `saved` request, print the saved table (or JSON with `--json`) and return 0; a failed fetch MUST return 1.
- **which-pinned**: `which` with a pinned token MUST print `👈 this terminal: <name>`; when a lookup ran and no saved account holds the token, `👈 this terminal: a token no saved account recognizes`; and when no lookup could run, `👈 this terminal: a token whose account is unknown`.
- **which-unpinned**: `which` with no pinned token MUST print `🔑 the machine-wide login: <email>`, or `Not logged in — no terminal token and no machine-wide login.` when the login is empty.

### Secret-bearing commands

- **terminal-gate**: `use`, `token` and running as an account MUST write `<name> will only <what> for someone at a terminal, and this has none.` to stderr, return 1 and send no request when the terminal has no controlling terminal; `<what>` is `hand out a saved account's token` for `use` and `token` and `run claude as a saved account` for the launch.
- **use-needs-wrapper**: `use` MUST write the instruction to load shell-init to stderr, return 2 and send no request when stdout is a terminal.
- **use-prints-token**: `use` with stdout not a terminal MUST print only the token and a newline to stdout.
- **clear-needs-wrapper**: `clear` MUST write the shell-init instruction and `or run: unset CLAUDE_CODE_OAUTH_TOKEN` to stderr and return 2.
- **token-confirms**: `token` MUST ask `Print the <kind> token for <account>? [y/N] ` (the kind's title in lowercase) at the terminal before fetching, and when declined MUST write `Not printed.` to stderr, return 1 and fetch no token.
- **pick-from-list**: With no name, `use` and `token` MUST list the candidates on stderr as `  N) <account> (<kind>)` and read a number with the prompt `Account [1-N]: `; no candidates MUST write `No saved accounts to choose from.` and an unusable answer `No account chosen.`, each returning 1.
- **kind-flag**: `--login` MUST select the OAuth kind and `--token` the long-lived kind; both together MUST write `Pick one of --login and --token.` and return 2.
- **launch**: Running as an account MUST write `Running claude as <account> (<kind>).` to stderr, then replace the process with `claude` carrying that token, and return 1 with the exec error if it returns.
- **launch-unknown-name**: A launch name matching no account MUST write `unknown command or account "<name>"` and the help text, returning 2; a name matching some account but not resolving (ambiguous) MUST print the resolution failure and return 1.

### Writes

- **save**: `save <name>` MUST read the token with echo off at the prompt ``Paste the `claude setup-token` token for <name>: `` when stdin is a terminal and from stdin otherwise, and send `save_token`.
- **save-empty**: An empty or missing token MUST write `No token given.` to stderr and return 1 without a request.
- **save-login**: `save-login` MUST send `save_login`.
- **switch**: `switch <name>` MUST resolve the name among saved logins only, then send `switch` with the exact account name.
- **forget**: `forget <name> [--login|--token]` MUST resolve the name, send `forget` with the exact account name, and pass the credential kind only when the user named one.
- **forget-confirms-fragment**: `forget` with a name that is not the exact account name MUST ask `Forget <account>? It can't be undone.` and, when declined, write `Nothing forgotten — give the full name to forget without asking.` and return 1.
- **write-reply**: A successful write MUST print the response message, or `Done.` when it has none, and return 0.
- **missing-name-usage**: `save`, `switch` and `forget` with no name MUST be usage errors reading `usage: <name> save <name>`, `usage: <name> switch <name>` and `usage: <name> forget <name> [--login|--token]`.

### Resolution and presentation

- **resolve-rules**: Name resolution MUST prefer an exact account name; otherwise accept a case-insensitive substring that exactly one account contains; and when the account has both kinds saved and no kind is given, prefer the setup token.
- **resolve-failures**: Resolution MUST fail with `No saved account matches "<typed>".` for no match, `"<typed>" matches N accounts: <a>, <b>. Be more specific.` for several, and `<account> has no <kind> credential saved.` (the kind's title in lowercase) when the named kind is absent.
- **usage-table**: The usage table MUST have a header row `ACCOUNT`, `KIND`, `5-HOUR`, `7-DAY`, `TOKEN` padded to 34, 11, 17 and 17 columns, one row per saved credential, and a `Measured <duration> ago.` line when `measuredAt` is set.
- **usage-table-empty**: With no tokens the usage table MUST read `No saved accounts. Save one with` the program's `save <name>` and `save-login` commands.
- **saved-table**: The saved table MUST have columns `ACCOUNT`, `KIND`, `KEYCHAIN`, `SAVED` (padded 34, 11, 10) and read `No saved accounts.` when empty.
- **markers**: A row MUST be marked `👈 ` when it is this terminal's account, `🔑 ` when the terminal is unpinned and it is the machine-wide OAuth login, and three spaces otherwise.
- **token-state-text**: A usable or refreshed token MUST read `ok, <compact> left` (`ok` with no expiry seconds, `expired` at or below 0), an unknown state `ok (no expiry)`, and any other state its name with underscores as spaces plus ` — <detail>`.
- **window-text**: A quota window MUST read `<n>%` with ` ↻<compact>` while its reset is in the future, `—` with no reading, and `error` for a missing reading with an error text; only the 5-HOUR column is given the error text, so a missing 7-DAY reading always reads `—`.
- **compact-format**: A compact duration MUST be `<d>d<h>h` from one day, `<h>h<m>m` from one hour, and `<m>m` with a minimum of 1.
- **output-helpers**: `ClaudeCLIOutput.swift` MUST provide `padRight` (truncate to width minus one plus `…`, then pad), `formatDuration` (`Ns`, `Nm Ns`, `Nh Nm`) and `printJSONData` (pretty, sorted keys, unescaped slashes, ISO 8601 dates, snake-case keys, `{}` on encode failure).

### Doctor

- **doctor-checks**: `doctor` MUST print one `✓` or `✗` line per check and return 0 only when every check passed, else 1.
- **doctor-daemon-lines**: When `appName` is not nil, `doctor` MUST ask `accountStates()` and, on success, print `✓ daemon answers`; the trust line `the daemon trusts this steno (<trust>)` (`<trust>` is `callerTrust`, `unknown` when absent; a `✗` only when it is `rejected`); the app line, `the <appName> app is connected to switch, save and forget` (`✓`) when `custodianConnected` is true and `the <appName> app isn't connected — switch, save and forget will launch it` (`✗`) otherwise; and `<N> saved credential` (plural `s` unless N is 1) ` held by the daemon` (`✓` only when N is above 0). On failure it MUST print the failure's message as the only daemon line, marked `✗`. The reference trust line holds the word `steno`, which the library may not hold; the design names no field for it (see Edge Cases).
- **doctor-in-process**: When `appName` is nil, `doctor` MUST ask `accountStates()`, which probes and refreshes nothing, and print no daemon line and no app line: on success `✓ the saved accounts answer` and `<N> saved credential` (plural `s` unless N is 1; `✓` only when N is above 0), and on failure the failure's message as one `✗` line.
- **doctor-shell**: `doctor` MUST report whether shell-init is loaded (``shell-init is loaded — `use` and `clear` work here`` as a `✓` line, or `shell-init isn't loaded — open a new terminal, or run eval` followed by the program's shell-init command as a `✗` line), then print `  this terminal: <account|an unrecognized token|a token whose account is unknown|not pinned>` and `  machine-wide login: <email|none>`.

### Terminal

- **terminal-protocol**: `ClaudeTerminal` MUST expose `stdinIsTTY`, `stdoutIsTTY`, `hasControllingTerminal`, `pinnedToken`, `hasShellWrapper`, `machineLogin`, `accountName(forToken:)`, `readLine`, `confirm`, `readSecret`, `readStdin` and `execClaude`.
- **terminal-account-name**: `ProcessTerminal.accountName(forToken:)` MUST look the token up in the fingerprints file at the program's `accountFingerprintsPath`, and MUST return the empty string when that path is nil; the library names no default path.
- **pinned-owner**: The command MUST name a pinned token's account from the terminal's `accountName(forToken:)` first, then from the transport's `owner(ofToken:)`. A miss MUST be unrecognized when the program names a fingerprints file or the transport looked, and unknown only when the program has no fingerprints path and the transport answers `.unknown`. `which`, `doctor` and the 👈 marker in `usage` and `list` MUST all use this one lookup, so the standalone `claude-accounts`, which has no fingerprints file, names the pinned account.
- **terminal-tty-reads**: `readLine` MUST read from `/dev/tty` after writing its prompt to stderr, so a picker works while stdout is captured by the shell function.
- **terminal-confirm**: `confirm` MUST return true only for `y` or `yes` (any case) typed at a controlling terminal.
- **terminal-secret**: `readSecret` MUST read with echo off and clear its buffer afterwards.
- **terminal-pinned-token**: `pinnedToken` MUST be `CLAUDE_CODE_OAUTH_TOKEN` from the process's own environment, else the nearest ancestor's, but when the program's `clearedVariable` holds a pid, MUST NOT read that process or any above it.
- **terminal-wrapper-flag**: `hasShellWrapper` MUST be true only when the program's `shellInitVariable` is `1` in the environment.
- **terminal-exec**: `execClaude` MUST set `CLAUDE_CODE_OAUTH_TOKEN`, unset `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN`, and exec `claude`.

### Shell-init

- **shell-function**: The script MUST define a shell function named `shellFunction` that handles `<commandWords> use` and `<commandWords> clear` and passes everything else through to the real binary.
- **shell-use**: For `use` the function MUST capture the token from the real binary's stdout, export `CLAUDE_CODE_OAUTH_TOKEN`, unset `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` and the cleared variable, and run `which`.
- **shell-clear**: For `clear` the function MUST unset `CLAUDE_CODE_OAUTH_TOKEN`, export the cleared variable as the shell's pid (`$$`) and run `which`.
- **shell-marker-not-exported**: The shell-init variable MUST be set to `1` only on each call the function makes and MUST NOT be exported.
- **shell-no-steno**: The `claude-accounts` script MUST contain no `steno`.

### Transport

- **transport-protocol**: `ClaudeAccountsTransport` MUST be a `Sendable` protocol whose `send` takes a `ClaudeAccountsWire.ClaudeAccountRequestDTO` and returns `Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>` (Core's `Sessions` aliases name the same types), asynchronously, and whose `owner(ofToken:) async -> ClaudeTokenOwner` says which saved account holds a token.
- **transport-owner-default**: `owner(ofToken:)` MUST default to `.unknown`, so a transport that never sees the saved tokens (a daemon relay) needs no change. `ClaudeTokenOwner` MUST be `.account(name)`, `.unrecognized` (a lookup ran and no saved account holds the token) or `.unknown` (no lookup could run).
- **transport-account-states**: `ClaudeAccountsTransport` MUST also have `accountStates() async`, with the same result type as `send`: the `usage` reply for a caller that needs the saved accounts and not a measurement. It MUST default to sending a plain `usage` request, so a daemon transport needs no change and the daemon keeps answering from its cache under its own rule.
- **transport-error-unreachable**: `ClaudeAccountsTransportError.unreachable(reason, service:)` MUST read `cannot reach <service>: <reason>`.
- **transport-error-refused**: `ClaudeAccountsTransportError.refused(reason)` MUST read as its reason.
- **transport-error-exit**: A transport failure MUST write its message and a newline to stderr and return 1.
- **service-name**: Stenographer MUST pass `the Stenographer daemon` as the service so the unreachable text is unchanged.
- **named-instance-refusal**: The named-instance refusal sentence MUST be `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)` in Core, specified by the request-DTO recipe, not a member of this library.
- **fetch-failures**: A `usage` reply with no accounts MUST write `The daemon sent no accounts.`, and a `token` reply with no or empty token `The daemon sent no token for <account>.`, each returning 1 from the command.

### In-process transport

`ClaudeInProcessTransport(engine:)` answers every `ClaudeAccountOperation` from the engine (`adhsdk.ingredient.foundation.claude-accounts.claude-account-engine`), with quota readings from its own probe ([adhsdk.ingredient.foundation.claude-accounts.claude-quota-probe](cookbook:ae480b9d-6aa4-4f83-a338-ef3c2fae49f9)), with the wording of `ClaudeAccountCustodian` and of the daemon's `ClaudeAccountService`. It starts no daemon and no app. Each engine or vault error is a refusal carrying the error's description; none crashes.

- **inproc-saved**: `saved` MUST answer `saved: [summary]`, each built field for field as `ClaudeAccountCustodian.summary` builds it: `name`, `credentialKind` (the kind raw value), `itemKey`, `addedAt`, `expiresAt`, `refreshExpiresAt`, `isCurrentLogin`, `location` (the location raw value).
- **inproc-saved-error**: A vault error in `saved` MUST be a refusal with its description, never an empty list.
- **inproc-switch-no-name**: `switch` with no account MUST be refused `No account named.`
- **inproc-switch-success**: `switch` MUST answer `Claude Code is now logged in as <name>.`, and the same sentence when the account is already current.
- **inproc-switch-failure**: A failed `switch` MUST be refused with the error's description.
- **inproc-save-token-invalid**: `save_token` with no account, no token or an empty token MUST be refused `Saving a token needs an account name and a token.`
- **inproc-save-token-success**: `save_token` MUST answer `Saved a setup token for <name>.`, replacing an existing token of that name.
- **inproc-save-login-success**: `save_login` MUST answer `Saved the machine-wide login (<email>).`
- **inproc-save-login-none**: `save_login` with no machine-wide login MUST be refused with `ClaudeCredentialBlobError.noLogin`'s description.
- **inproc-forget-no-name**: `forget` with no account MUST be refused `No account named.`
- **inproc-forget-gone**: `forget` matching no saved record MUST answer `<name> is already forgotten.`, including when a kind is given that the account lacks.
- **inproc-forget-ambiguous**: `forget` matching both kinds with no kind given MUST be refused `<name> has both a login and a setup token saved — say which: --login or --token.`
- **inproc-forget-success**: `forget` MUST answer `Forgot <itemKey>.`
- **inproc-token-no-item**: `token` with no `itemKey` MUST be refused `No saved credential named.`
- **inproc-token-machine-login**: `token` for the machine-wide login MUST be refused with the daemon's `machineLoginReason` sentence in which `steno claude` is replaced by the program name, and MUST never hand the login's token out.
- **inproc-token-unavailable**: `token` for an unknown item, or one whose refresh failed, MUST be refused ``<itemKey> has no token with N minutes of life left, and refreshing it failed — see `<program> usage` for its state.``, N being the requested lifetime in minutes, rounded.
- **inproc-token-valid**: `token` for a saved token with enough life MUST answer it as `token`, refreshing under the lock first when it has less than `minimumLifetime` left.
- **inproc-usage**: `usage` MUST measure on every call, with or without `remeasure`, and answer `accounts` with one token status and one quota reading per saved record, both in the saved listing's order, `measuredAt` set to the measurement's instant, `custodianConnected: true` and `callerTrust: "in-process"`. With no saved records it MUST answer empty `tokens` and `quotas` and a nil `measuredAt`, and send no probe.
- **inproc-usage-account**: A `usage` request that names an `account` MUST measure and answer only that account's records. A name no record has is an empty answer, not a refusal.
- **inproc-usage-refresh**: `usage` MUST refresh an expired saved login through the engine before probing it, and MUST measure the current machine login with Claude Code's live token and never refresh it, by the rules under "Getting a token to probe with" in the quota-probe recipe.
- **inproc-usage-tokens-after**: The token statuses MUST describe the records as they are after the refreshes, so a login `usage` just refreshed reads `usable`. When that second listing fails, the first one MUST be used. The current login's status is still judged from its saved record, so it can read `expired` beside a good reading.
- **inproc-account-states**: `accountStates()` MUST answer as `usage` does but with `quotas: []` and `measuredAt: nil`, from the listing alone: no probe, no refresh and no read of the live token.
- **inproc-probe-seam**: The transport's initializer MUST take the probe's send step, defaulting to the real one, so a test counts probes and feeds replies without a network.
- **inproc-usage-states**: A token status MUST be `unknown` for a setup token or a record with no expiry, `expired` when the expiry is past, and otherwise `usable` with `secondsRemaining`.
- **inproc-usage-error**: A vault or lock failure in the listing MUST refuse `usage` and `accountStates()` with its description, and no probe is sent. A failure that belongs to one account's refresh or probe MUST be that account's reading and not a refusal.
- **inproc-owner**: `ClaudeInProcessTransport.owner(ofToken:)` MUST answer from `engine.accountName(holdingToken:)`: `.account(name)` when a saved record's revealable token is the token, `.unrecognized` when none is, and `.unknown` when the engine throws (the lock or the vault refused). It reads no fingerprints file.
- **inproc-refresh**: `refresh` MUST refresh the item under the lock and answer `Refreshed <itemKey>.`
- **inproc-undecodable**: A request that fails to decode in `send(encoded:)` MUST be refused `The request didn't decode — is the caller older or newer than this library?`

