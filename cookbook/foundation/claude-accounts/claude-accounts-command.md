---
id: 762008bf-160b-4b64-abc5-c317a382ce90
title: "Claude Accounts Command"
type: ingredient
version: 3.0.0
status: review
language: en
created: 2026-12-06
modified: 2026-12-30
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Command library behind steno claude and claude-accounts: program names, exit-code entry point, transport, presentation, shell-init, in-process transport."
platforms:
  - swift
  - macos
tags:
  - foundation
  - claude-accounts
  - cli
  - commands
depends-on: []
related:
  - 3f1efb26-3dfb-4e6c-bbbc-32609151ce78
  - d457c4d4-005c-4fcb-a3a6-3e1680bcb561
  - fe798f91-076e-41fc-9713-907b744c5539
references: []
approved-by: ""
approved-date: ""
---

# Claude Accounts Command

## Overview

The command library `AgenticDeveloperHubSDKClaudeAccountsCLI`: one implementation of the saved-Claude-accounts command line, run under two program names. Stenographer's `steno claude` runs it with a daemon-and-app transport; the standalone `claude-accounts` tool runs it with an in-process transport that answers from the account engine and, for `usage`, measures each saved account's quota itself, as [adhsdk.ingredient.foundation.claude-accounts.claude-quota-probe](cookbook:ae480b9d-6aa4-4f83-a338-ef3c2fae49f9) specifies. The library parses arguments, resolves account names, prints tables, gates secret-bearing commands to a person at a terminal, pins a terminal to an account through a shell function, and returns an exit code. It never calls `exit`, never names a DaemonKit or Stenographer type, and holds no `steno` literal: everything that used to be one is a field of `ClaudeCommandProgram`, supplied by the caller. The `steno claude` value of that program is built by Stenographer (phase 2 of the account-manager contract) and, until then, by the library's tests.

The code is ported from Stenographer's `stenographer-cli/Sources/Claude/` with its wording kept byte for byte, with the program name substituted. The library depends on the engine target and on the foundation framework, not on Core. The engine is specified by `adhsdk.ingredient.foundation.claude-accounts.claude-account-engine` and its cross-process lock by `adhsdk.ingredient.foundation.claude-accounts.claude-credential-lock`. The request and response shapes it sends are specified by [adhsdk.ingredient.foundation.sessions.wire.claude-account-request-dt-os](cookbook:3f1efb26-3dfb-4e6c-bbbc-32609151ce78); the credential kinds and item-key spelling it addresses by [adhsdk.ingredient.foundation.claude-accounts.claude-credential-kind](cookbook:d457c4d4-005c-4fcb-a3a6-3e1680bcb561); and the named instance Stenographer's transport refuses for by [adhsdk.ingredient.foundation.stenographer.stenographer-instance](cookbook:fe798f91-076e-41fc-9713-907b744c5539).

This recipe is written from the phase 1 design (sections 4, 5 and 6, cases 1.4 to 1.7) and the reference code; the library's files are `ClaudeQuotaMeasurer.swift` (specified by the quota-probe recipe), `ClaudeCommand.swift`, `ClaudeCommandProgram.swift`, `ClaudeAccountsPresentation.swift`, `ClaudeTerminal.swift`, `ClaudeShellInit.swift`, `ClaudeAccountsTransport.swift`, `ClaudeCLIOutput.swift` and `ClaudeInProcessTransport.swift`.

## Behavioral Requirements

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

## Appearance

Not applicable — this is a command library that writes plain text to two output sinks, not a visual component.

## States

Not applicable — this is a command library, not a visual component. Its runtime states (one run per invocation; the `usage --loop` repeating state; the launch that never returns) are described under Behavioral Requirements.

## Accessibility

Not applicable — this is a command library, not a visual component. Its output is plain text lines to stdout and stderr with no color or cursor control other than the loop's clear-screen sequence.

## Conformance Test Vectors

Vectors named in the design's Cases table are tests under `Tests/AgenticDeveloperHubSDKClaudeAccountsTests/CLI/`; `ClaudeCommandTests` are Stenographer's `28c87fc` tests moved with only type and program-name changes.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| claude-accounts-command-001 | target-shape, target-dependencies, abstractr-tier | Read `project.yml` (`ClaudeCommandLibraryRulesTests.testLibraryTargetDependsOnNoDaemonKitOrStenographerTarget`, case 1.4.16). | The target depends on the engine and the foundation framework, on no Core, DaemonKit or Stenographer target, and no source imports Core (`testLibraryDependsOnNoCore`). |
| claude-accounts-command-002 | no-foreign-types | Scan library sources (`testLibraryNamesNoDaemonKitOrStenographerType`, cases 1.4.12 to 1.4.15). | No DaemonKit or Stenographer type is named. |
| claude-accounts-command-003 | no-steno-literal | Scan library sources (`testNoStenoLiteralInLibrarySource`, case 1.4.17). | No `steno` literal. |
| claude-accounts-command-004 | ported-pieces | Look for each ported file (`testLibraryHoldsEveryPortedPiece`, cases 1.4.2 to 1.4.5). | Presentation, terminal, shell-init and transport protocol are in the library. |
| claude-accounts-command-005 | entry-point, entry-never-exits, entry-takes-everything, program-fields, output-type | Call the entry point with fakes and the test-defined program (`testEntryPointTakesEverythingFromTheCaller`, cases 1.4.6 to 1.4.11). | Returns an `Int32`; every name and sink came from the arguments. |
| claude-accounts-command-006 | program-steno-values, help-text | Run `help` with the `steno claude` program (`testStenoHelpIsTodaysHelp`, case 1.5.1). | stdout equals Stenographer's help text at `28c87fc`, exit 0. |
| claude-accounts-command-007 | program-standalone-values, help-text, appname-meaning | Run `help` with the `claude-accounts` program (`testClaudeAccountsHelpSaysNoSteno`, cases 1.5.2 and 1.5.3). | Help reads `usage: claude-accounts [command]` and contains no `steno`. |
| claude-accounts-command-008 | missing-name-usage, usage-error-shape | `save` with no name under each program (`testMissingArgumentWithEachName`, case 1.5.8). | stderr has the usage line with that program's name, a blank line and the help; exit 2. |
| claude-accounts-command-009 | unknown-option, usage-error-shape | `--bogus` under each program (`testUnknownOptionWithEachName`, cases 1.5.6 and 1.5.7). | stderr `unknown option --bogus` then help; exit 2. |
| claude-accounts-command-010 | no-arguments | No arguments under each program (`testNoArgumentsWithEachName`, case 1.5.9). | Behaves as `usage`. |
| claude-accounts-command-011 | shell-init-output, shell-function, shell-no-steno | `shell-init` under `steno claude` and under `claude-accounts` (`testStenoShellInitIsTodays`, `testClaudeAccountsShellInitSaysNoSteno`, cases 1.5.10 to 1.5.12). | The first is today's script; the second defines `claude-accounts` and contains no `steno`. |
| claude-accounts-command-012 | shell-use, shell-clear, shell-marker-not-exported | `testTheShellFunctionOnlyExportsWhatUsePrints` (`ClaudeCommandTests`). | Script contains `STENO_SHELL_INIT=1 command steno claude use "$@"`, `export CLAUDE_CODE_OAUTH_TOKEN=`, `unset CLAUDE_CODE_OAUTH_TOKEN`, `export STENO_CLAUDE_CLEARED=$$`, both `ANTHROPIC_` names, and not `export STENO_SHELL_INIT`. |
| claude-accounts-command-013 | transport-error-unreachable, transport-error-refused, transport-error-exit | A transport failing (`testTransportErrorIsNonzeroWithAMessage`, case 1.4.18; `testRefusalsReachStderrVerbatim`). | stderr is the message and newline; exit 1; a refusal of `noCustodianReason` appears verbatim. |
| claude-accounts-command-014 | resolve-rules, resolve-failures | `testResolutionPrefersExactThenUniqueSubstringThenTheSetupToken`. | `work` resolves to `long-lived:me@work.example`; with kind oauth to `oauth:me@work.example`; `me@`, `nobody` and `home` with long-lived all fail. |
| claude-accounts-command-015 | usage-table, markers, token-state-text, window-text | `testUsageMarksThisTerminalAndShowsQuotaAndTokenState`. | Output contains `👈 me@work.example`, `42% ↻2h0m`, `spent — logged in elsewhere`; exit 0. |
| claude-accounts-command-016 | markers | `testUsageMarksTheMachineLoginWhenTheTerminalIsNotPinned`. | Output contains `🔑 me@home.example`. |
| claude-accounts-command-017 | use-prints-token, token-lifetime | `testUsePrintsOnlyTheTokenForTheWrapperToCapture`. | stdout `the-token\n`; the last request is `token` with `minimumLifetime` 1800. |
| claude-accounts-command-018 | use-needs-wrapper | `testUseAtATerminalNeverPrintsTheToken`. | Exit 2, empty stdout, stderr mentions shell-init, no request sent. |
| claude-accounts-command-019 | pick-from-list | `testUseWithNoNamePicksFromTheTerminal` (typed `3`). | stdout `home-token\n`; stderr contains `3) me@home.example`. |
| claude-accounts-command-020 | switch | `testSwitchResolvesAmongLoginsAndRelaysTheExactName`, `testSwitchIgnoresSetupTokenAccountsSharingTheFragment`. | `switch work` sends `switch` with account `me@work.example`; an unrelated setup-token account sharing the fragment is no ambiguity. |
| claude-accounts-command-021 | save, save-empty | `testSaveReadsAPipedToken` (stdin not a terminal, `piped-token`). | `save_token` request with token `piped-token`; exit 0. An empty token returns 1 with `No token given.` and no request. |
| claude-accounts-command-022 | launch-unknown-name | `testAnUnknownNameIsAnUnknownCommand`, `testAnAmbiguousLaunchNameSaysWhichAccountsItMatched`. | `nobody` exits 2 with `unknown command or account "nobody"`; `me@` exits 1 with `matches 2 accounts` and no `unknown command`. |
| claude-accounts-command-023 | token-confirms | `testTokenPrintsOnlyOnceConfirmed`. | Declined: exit 1, empty stdout, no `token` request; confirmed: exit 0, `the-token\n`. |
| claude-accounts-command-024 | terminal-gate | `testNoTokenIsHandedOutWithoutAControllingTerminal` for `use work`, `token work`, `work`. | Each exits 1, empty stdout, stderr contains `for someone at a terminal`, no request. |
| claude-accounts-command-025 | forget, forget-confirms-fragment | `testForgetConfirmsANameFoundByAFragment`. | `forget work` declined: exit 1, no `forget` request; confirmed: sends `forget` for `me@work.example`; exact name forgets without asking. |
| claude-accounts-command-026 | usage-loop, usage-loop-survives-failure | `testUsageLoopOutlivesAFailedFetch` (one failure, `loopInterval` 10 ms, cancel after two requests). | At least two requests; stderr contains `daemon restarting`. |
| claude-accounts-command-027 | usage-loop-survives-failure | `testAUsageFetchFailureWithoutLoopExitsNonZero`. | Exit 1. |
| claude-accounts-command-028 | terminal-pinned-token | `testTheWalkStopsAtTheClearedShell` (boundary equals the walk's start). | The result is nil; the boundary is never read. |
| claude-accounts-command-029 | kind-flag | `forget work --login --token`. | stderr `Pick one of --login and --token.`; exit 2; no request. |
| claude-accounts-command-030 | clear-needs-wrapper, which-pinned, which-unpinned | `clear`; then `which` unpinned with login empty. | `clear` exits 2 with the unset hint; `which` prints `Not logged in — no terminal token and no machine-wide login.` |
| claude-accounts-command-031 | doctor-daemon-lines, doctor-checks | `doctor` with an `appName` program whose transport answers `usage`. | Lines `✓ daemon answers` and the trust line print; exit 1 if any line is `✗`. |
| claude-accounts-command-032 | doctor-in-process | `doctor` with `appName` nil. | No daemon or app line is printed. |
| claude-accounts-command-033 | named-instance-refusal | The named-instance sentence for instance `dev` (the Core test moved with the sentence). | Reads `Saved Claude accounts belong to the installed Stenographer; instance 'dev' has no access to them. Unset STENOGRAPHER_INSTANCE to use them.`, and differs from `noCustodianReason`. |
| claude-accounts-command-034 | output-helpers | `padRight("abcdef", 4)`, `formatDuration(3725)`. | `abc…`; `1h 2m`. |
| claude-accounts-command-035 | inproc-saved, inproc-saved-error | `testSavedWithNone`, `testSavedWithOne`, `testSavedWithSeveralMixedKinds`, `testSavedFieldsMatchTheCustodian`; a failing vault (`testKeychainFailureIsARefusalNotACrash`). | `saved: []`, one, several summaries with every field as the custodian builds it; a vault error is a refusal, not a crash. |
| claude-accounts-command-036 | inproc-switch-no-name, inproc-switch-success, inproc-switch-failure | `testSwitchToASavedLogin`, `testSwitchToTheActiveAccountIsANoOpSuccess`, `testSwitchToAnUnsavedAccountIsRefused`, `testSwitchFieldsMatchTheCustodian`. | `Claude Code is now logged in as <name>.` both times; an unsaved account is refused with the error description; no name `No account named.` |
| claude-accounts-command-037 | inproc-save-token-invalid, inproc-save-token-success | `testSaveTokenNew`, `testSaveTokenReplaces`, `testSaveTokenEmptyIsRefused`, `testSaveTokenFieldsMatchTheCustodian`. | `Saved a setup token for <name>.`; empty token `Saving a token needs an account name and a token.` |
| claude-accounts-command-038 | inproc-save-login-success, inproc-save-login-none | `testSaveLoginWithALogin`, `testSaveLoginReplaces`, `testSaveLoginWithNoLoginIsRefused`, `testSaveLoginFieldsMatchTheCustodian`. | `Saved the machine-wide login (<email>).`; no login refused with `ClaudeCredentialBlobError.noLogin`'s description. |
| claude-accounts-command-039 | inproc-forget-gone, inproc-forget-ambiguous, inproc-forget-success, inproc-forget-no-name | `testForgetLoginOnly`, `testForgetTokenOnly`, `testForgetBothWithNoKindIsRefused`, `testForgetBothWithKindLogin`, `testForgetBothWithKindToken`, `testForgetAlreadyForgotten`, `testForgetKindTheAccountLacks`, `testForgetFieldsMatchTheCustodian`. | `Forgot <itemKey>.`; both kinds with no kind `<name> has both a login and a setup token saved — say which: --login or --token.`; gone or lacking kind `<name> is already forgotten.` |
| claude-accounts-command-040 | inproc-token-valid, inproc-token-unavailable, inproc-token-no-item, inproc-token-machine-login | `testTokenValid`, `testTokenNeedingRefreshGoesThroughTheLock`, `testTokenUnsavedIsRefused`, `testTokenFieldsMatchTheDaemon`. | A fresh token is answered; a short one is refreshed under the lock first; an unsaved item gets the `has no token with N minutes of life left` refusal naming the program's `usage` command. |
| claude-accounts-command-041 | inproc-usage, inproc-usage-states, inproc-usage-error | `testUsageForASavedAccount`, `testUsageWhenTheVaultFailsIsRefused`, `testUsageFieldsMatchTheDaemon`, with a stand-in send. | One status and one reading per record, `measuredAt` set, `custodianConnected: true`, `callerTrust: "in-process"`; a vault failure is a refusal and no probe is sent. |
| claude-accounts-command-042 | inproc-usage, launch-unknown-name | `testUsageForAnUnsavedAccountThroughTheCommand`. | The command's own refusal (`No saved account matches "<name>".`), as today. |
| claude-accounts-command-043 | inproc-refresh | A `refresh` request for a saved login with an expired token (`testTokenNeedingRefreshGoesThroughTheLock` and the refresh operation test). | `Refreshed <itemKey>.` after the engine refreshed under the lock. |
| claude-accounts-command-044 | inproc-undecodable | Undecodable bytes passed to `send(encoded:)` (`testUndecodableOperationIsADefinedRefusal`). | Refused `The request didn't decode — is the caller older or newer than this library?` |
| claude-accounts-command-045 | service-name, transport-error-unreachable | `.unreachable("down", service: "the Stenographer daemon")`. | Reads `cannot reach the Stenographer daemon: down`. |
| claude-accounts-command-046 | fetch-failures | Transport answers `usage` with no accounts; a `token` request answers an empty token. | stderr `The daemon sent no accounts.` / `The daemon sent no token for <account>.`; exit 1. |
| claude-accounts-command-047 | terminal-confirm | A confirm answered `Y`, `yes`, `n`, empty, and no controlling terminal. | True, true, false, false, false. |
| claude-accounts-command-048 | write-reply | A write whose response has a message, then one without. | Prints the message; prints `Done.`; exit 0 each. |
| claude-accounts-command-049 | usage-table-empty, saved-table | Empty accounts; empty saved list. | `No saved accounts. Save one with` the program's `save <name>` / `save-login` hint; `No saved accounts.` |
| claude-accounts-command-050 | compact-format | `compact(45)`, `compact(7800)`, `compact(356400)`. | `1m`, `2h10m`, `4d3h`. |
| claude-accounts-command-051 | terminal-account-name, program-fields | A program whose `accountFingerprintsPath` holds `token-a` → `alpha`; `.claudeAccounts`, and a program with no path (`ClaudeCommandProgramNameTests.testProcessTerminalNamesAPinnedTokenFromTheProgramsFingerprints`, `testProcessTerminalWithNoFingerprintsPathNamesNoAccount`). | `token-a` is named `alpha`, `token-b` is named `""`; with no path every token is named `""`. |
| claude-accounts-command-052 | program-fields, terminal-account-name | The `steno claude`-shaped program (name, shell function, words, variables, app `Stenographer`) built with a fingerprints path holding `pinned-token` → `me@work.example` (`ClaudeCommandProgramNameTests.testStenoShapedProgramWithAPathNamesThePinnedTokensAccount`, `testStenoFixtureNamesTheFileStenographerPublishes`). | `pinned-token` is named `me@work.example`, `another-token` `""`; the steno fixture's path is `AccountFingerprints.defaultPath`. |
| claude-accounts-command-053 | inproc-owner, transport-owner-default | An in-process transport over a fake vault holding logins `a@x.com`, `b@x.com` and setup token `t@x.com`; then a failing vault (`ClaudeInProcessTransportTests.testOwnerNamesTheLoginWhoseAccessTokenItIs`, `testOwnerNamesTheSetupTokensAccount`, `testOwnerOfATokenNoSavedAccountHoldsIsUnrecognized`, `testOwnerWhenTheVaultFailsIsUnknownNotUnrecognized`, `testOwnerReadsTheVaultUnderTheLock`). | `access-b@x.com` → `.account("b@x.com")`, `setup-t@x.com` → `.account("t@x.com")`; a stranger, a refresh token and `""` → `.unrecognized`; a failing vault → `.unknown`; the lock is taken once. |
| claude-accounts-command-054 | which-pinned, pinned-owner | `.claudeAccounts` (no fingerprints path) over an in-process transport, pinned to a saved login's access token, to a stranger, and with a failing vault (`ClaudeCommandTests.testWhichStandaloneNamesThePinnedAccountFromTheSavedTokens`, `testWhichStandaloneWithATokenNoSavedAccountHoldsSaysUnrecognized`, `testWhichStandaloneWhenTheSavedAccountsCannotBeReadSaysUnknown`). | `👈 this terminal: me@work.example`; `… a token no saved account recognizes`; `… a token whose account is unknown`. |
| claude-accounts-command-055 | which-pinned, pinned-owner | `.claudeAccounts` over a transport with no lookup; the steno program (a fingerprints path) whose file misses (`ClaudeCommandTests.testWhichWithNoFileAndNoLookupSaysUnknown`, `testWhichWithAFingerprintsFileThatMissesSaysUnrecognized`). | `… a token whose account is unknown`; `… a token no saved account recognizes`. |
| claude-accounts-command-056 | pinned-owner, program-fields | `usage` from `.claudeAccounts` pinned to a saved login; `.claudeAccounts`'s fields, help and shell-init (`ClaudeCommandTests.testUsageStandaloneMarksThePinnedAccountFromTheSavedTokens`, `testTheStandaloneProgramNamesNothingOfStenographers`). | The table marks `👈 me@work.example`; no field, help line or script line names Stenographer or `com.agenticdevelopmentstudio.stenographer`. |
| claude-accounts-command-057 | usage-only-measures, inproc-account-states, transport-account-states | An in-process transport with a counting send, a counting refresher and an expired saved login: `list`, `list --json`, `which` pinned and unpinned, `doctor`, `use`, `token` declined, `forget` declined, `save`, `save-login`, `clear`, `shell-init`, `help`, an unknown option and an unknown name. | No probe and no refresher call from any of them. |
| claude-accounts-command-058 | usage-only-measures, usage-fetch | The same transport: `usage`, no arguments, `usage --remeasure`; then starting `claude` as an account and `switch`. | One probe per saved credential for each of the first three; none for the last two, whose refreshes are the ones they made before. |
| claude-accounts-command-059 | usage-name-filter, inproc-usage-account | `usage work --json` where that account has a login and a setup token beside another account; then `usage nobody`. | Two probes, two `tokens` and two `quotas`, all of that account; the unknown name is refused, exit 1, with no probe. |
| claude-accounts-command-060 | usage-partial-failure, usage-json, window-text | `usage` and `usage --json` with every probe failing. | Exit 0; the 5-HOUR column reads `error`; each JSON reading has `error_text` and no percentage or burn-rate key. |
| claude-accounts-command-061 | usage-json | `usage --json` with 50 percent used at half of each window. | `five_hour_burn_rate` and `seven_day_burn_rate` are 1, and `measured_at` is the measurement's instant. |
| claude-accounts-command-062 | inproc-usage | `usage --json` with nothing saved. | Empty `tokens` and `quotas`, no `measured_at`, no probe, exit 0. |
| claude-accounts-command-063 | inproc-usage-refresh, inproc-usage-tokens-after | `usage` with an expired saved login that refreshes. | One refresher call, one probe, and that login's status reads `usable`. |
| claude-accounts-command-064 | loop-interval-default, usage-loop | The default interval of `.claudeAccounts` and of a program with an `appName`; `usage --loop` for two passes. | 300 seconds and 60 seconds; one probe per credential per pass. |

## Edge Cases

- **Null and empty input**: no name where one is needed is a usage error (exit 2) for `save`, `switch` and `forget` (`missing-name-usage`); `usage`, `use` and `token` take no name and pick or show all. An empty token is `No token given.` (`save-empty`). An empty saved list prints `No saved accounts.` (MUST).
- **Boundary values**: a reset time at or before now shows no `↻` suffix; a token whose seconds remaining are 0 or less reads `expired`; any duration under a minute compacts to `1m`; `padRight` truncates a value longer than its width to width minus one characters plus `…` (all MUST).
- **Concurrent access**: the run holds no shared mutable state; each invocation is independent. Mutual exclusion between two processes changing saved accounts belongs to the credential lock under the in-process transport, not to the command (MUST: the transport calls the engine, which takes the lock).
- **Error states**: a transport failure prints its message and returns 1; a vault failure in the in-process transport is a refusal with its description, never a crash; a failed exec of `claude` returns 1 with `Couldn't start claude: <strerror>` (MUST).
- **Offline or disconnected state**: with the Stenographer transport an unreachable daemon prints `cannot reach <service>: <reason>` and exits 1, and a `usage --loop` keeps asking at `loopInterval` until the daemon returns (MUST). The in-process transport uses the network only for the engine's refresher and for the probes of `usage`. A failed refresh is a refusal for `token`, `refresh` and `switch`; for `usage` it is that account's error text, as a failed probe is, and `usage` offline still prints every account and returns 0 (MUST).
- **Cancellation**: `usage --loop` stops when its task is cancelled; no other command checks for cancellation, and a loop sleep that is cancelled ends at the next check (MUST for the loop; the other commands are single-pass).
- **Machine-wide login from a terminal**: the library hands out no token for the machine-wide login in the in-process transport (`inproc-token-machine-login`); a terminal with no pin uses that login without one (MUST).
- **Program-specific sentences with `appName` nil**: the reference sentences that name Stenographer (the `use` refusal's mention of Stenographer adding the function to `~/.zshrc`, and doctor's app lines) are keyed to the program; the design states only that a nil `appName` removes the daemon and app lines from `doctor` (SHOULD be read that way for the other sentences, since the `claude-accounts` outputs must contain no `steno`).
- **Wording that says daemon**: the fetch failures keep the reference's `The daemon sent no ...` wording byte for byte under every program, as the design requires; the in-process transport never produces those replies (MUST).

## Configuration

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

## Deep Linking

Not applicable: the library defines no URL scheme or route; the only app reference is a bundle identifier the Stenographer transport launches, which belongs to that transport and not to this library.

## Localization

The library writes hardcoded English strings and has no localization table. The user-facing strings below are the contract (the reference wording, byte for byte, with the program name substituted).

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| help text | `usage: <name> [command]` and one line per subcommand | `help`, usage errors |
| unknown option | `unknown option <arg>` | first argument starts with `-` |
| unknown name | `unknown command or account "<name>"` | launch of an unmatched name |
| no token | `No token given.` | `save` |
| not printed | `Not printed.` | declined `token` |
| nothing forgotten | `Nothing forgotten — give the full name to forget without asking.` | declined fragment `forget` |
| conflicting flags | `Pick one of --login and --token.` | `use`, `token`, `forget` |
| no choices | `No saved accounts to choose from.` | picker |
| no choice | `No account chosen.` | picker |
| write default | `Done.` | a write whose response has no message |
| not logged in | `Not logged in — no terminal token and no machine-wide login.` | `which` |
| in-process answers | the section 5 sentences | `ClaudeInProcessTransport` |

## Accessibility Options

Not applicable: the library emits plain text and the loop's clear-screen escape; it reads no display-option setting (the source reads none).

## Feature Flags

Not applicable: the library reads no feature flag; the design names none.

## Analytics

Not applicable: the library emits no analytics event; the design names none.

## Privacy

- **Data handled**: saved account names (emails), credential kinds and expiry times in tables; a saved account's bearer token, which `use`, `token` and a launch fetch; a setup token read by `save`; the machine-wide login's email.
- **Storage**: none by the command; a read token is held in memory only, and `readSecret` zeroes its buffer after use. Saved credentials live in the keychain behind the engine.
- **Transmission**: the command sends the request DTOs to its transport. In process, `usage` sends one probe per saved credential to the Anthropic API with that credential's token, and no output, error text or log holds a token. The token printed by `use` and `token` goes only to stdout, and only after a controlling terminal is confirmed (and, for `token`, after a typed `y`), because any process running as the user could otherwise collect every saved account's token. The machine-wide login's token is never handed out in-process.
- **Retention**: none beyond the process's lifetime; a launch replaces the process.

## Logging

Not applicable: the library makes no logging call; its only output is the two `ClaudeOutput` sinks.

## Platform Notes

- **SwiftUI**: Not a view layer; nothing in the library imports SwiftUI. A SwiftUI host can call the entry point with its own sinks. The files are the nine under `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/`; `ClaudeTerminal.swift` uses Darwin (`isatty`, `/dev/tty`, `readpassphrase`, `execvp`), which is what is specific to macOS.
- **Compose**: Port the program as a data class and the entry point as a suspend function returning an Int; model the transport as an interface returning a result type, and the terminal as an interface so tests script it. A JVM CLI would read the TTY through `System.console()` or JNA.
- **React/Web**: A Node CLI would use `process.stdout`/`process.stdin` with `isTTY` for the TTY checks, `readline` or `read` for prompts, and `child_process.spawn` with `stdio: inherit` for the launch (no exec replacement exists).
- **AppKit / UIKit**: Not applicable to presentation; the library has no AppKit dependency and the host app never calls it (the macOS app's `ClaudeAuthStore` calls the engine directly).
- **WinUI 3**: Build it as a .NET console tool: `ClaudeCommandProgram` as a record, `Task<int> RunAsync(...)` for the entry point returning the process exit code, and `Action<string>` sinks for stdout and stderr. Use `Console.IsInputRedirected` and `Console.IsOutputRedirected` for the TTY checks, the Win32 `CONIN$` console device for the controlling-terminal read (the analogue of `/dev/tty`), and a hidden `Console.ReadKey(true)` loop for secrets. A launch is `Process.Start` with the token in `ProcessStartInfo.Environment` and `Process.WaitForExit`, since Windows has no exec replacement. The shell function becomes a PowerShell function that sets `$env:CLAUDE_CODE_OAUTH_TOKEN`; a child process cannot change the parent's environment on Windows either. The in-process transport calls an engine over Windows Credential Manager (`Windows.Security.Credentials.PasswordVault`) with a named `Mutex` as the cross-process lock.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/` | confirmed (2.0.0) |

## Design Decisions

**Decision**: The library takes every program name from a `ClaudeCommandProgram` and holds no `steno` literal, instead of keeping `steno claude` as the default.
**Rationale**: One library serves two program names; a default would let the standalone tool print `steno` and make the no-literal rule untestable. The design makes the `steno claude` value the caller's.
**Approved**: pending

**Decision**: The entry point returns an exit code and never calls `exit`.
**Rationale**: The same code runs under tests and under two binaries; only the binary's `main` decides how to exit, and a test can assert the code.
**Approved**: pending

**Decision**: Wording is kept byte for byte from Stenographer, including text that says `daemon` where the in-process transport has none.
**Rationale**: The moved Stenographer tests assert today's text, and changing wording would make phase 2 a behavior change. The in-process transport never produces those replies.
**Approved**: pending

**Decision**: `ClaudeAccountsTransportError` replaces `StenoDaemonError`, and the unreachable text takes a caller-supplied service name.
**Rationale**: The library may not name a DaemonKit type; Stenographer passes `the Stenographer daemon`, so its text is unchanged.
**Approved**: pending

**Decision**: The named-instance refusal moves to Core as `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)`.
**Rationale**: It is wire wording both ends compare on, so it belongs beside `noCustodianReason`; the request-DTO recipe owns it.
**Approved**: pending

**Decision**: The in-process `usage` measures each saved account itself, and reports `custodianConnected: true` and `callerTrust: "in-process"`.
**Rationale**: Unattended work chooses an account by its quota on a Mac where Stenographer may not run, so the standalone tool sends the shared probe. The two fixed values keep `doctor` and the usage table well-formed. The owner decided this in the claude-accounts-unattended contract.
**Approved**: yes

**Decision**: Measuring is separated from reading the accounts by a second transport function, `accountStates()`, and not by a new field on the request.
**Rationale**: Starting `claude`, `use`, `token` and `doctor` send `usage` only to learn which accounts exist. A field would change the wire and every daemon that reads it; a function with a default changes neither, as `owner(ofToken:)` already showed. Sending `saved` instead would launch the host app for a daemon transport.
**Approved**: pending

**Decision**: `usage <name>` measures only the named account.
**Rationale**: A probe spends a little quota and starts an idle account's 5-hour window, so an account nobody asked about is left alone.
**Approved**: pending

**Decision**: The machine-wide login's token is never handed out, in process or by the daemon, and its refresh token is never spent.
**Rationale**: Its refresh token is shared with Claude Code's live login and is single use, so only Claude Code may spend it; a terminal pinned to an access token nobody refreshes stops working within hours (the daemon's `machineLoginReason`).
**Approved**: pending

**Decision**: Forgetting through a fragment is confirmed, and `use` refuses at a terminal.
**Rationale**: Forgetting deletes a keychain item, and the daemon trusts every caller, so a secret is printed only to a person at a terminal, and `use` only for a wrapper that captures it.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | passed | Best Practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | Best Practices |
| [adc.check.security.token-lifecycle](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/61edfc73-f26a-5cfa-8c09-d1011eb8b7cd) | partial | Security |
| [adc.check.internationalization.no-hardcoded-strings](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c8f9f270-e8cb-57b9-a48f-296d6f260b3a) | failed | Internationalization |

`separation-of-concerns` passes because parsing, presentation, terminal access, transport and the engine are separate types behind protocols, and the library names no daemon type. `unit-test-coverage` passes on the tests the design names: the moved `ClaudeCommandTests`, `ClaudeCommandProgramNameTests`, `ClaudeCommandLibraryRulesTests` and `ClaudeInProcessTransportTests`. `explicit-error-handling` passes because every transport failure, vault failure and missing input has a defined message and exit code. `token-lifecycle` is partial: the library requests a 30-minute lifetime and never hands out the machine-wide login, but expiry and revocation are the engine's, not this library's. `no-hardcoded-strings` fails because every user-facing string is English text in source with no localization table, as the Localization section states.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 3.0.0 | 2026-12-30 | Mike Fullerton | usage measures: the in-process transport answers with quota readings and burn rates from its own probe; every other command reads the accounts through accountStates, which never probes or refreshes |
| 2.0.0 | 2026-12-07 | Mike Fullerton | The library depends on the foundation framework, not Core; the program names the fingerprints file, a required initializer parameter with no default; the transport names a pinned token's account from the saved tokens, so claude-accounts names it with no fingerprints file, and which says unknown when no lookup could run |
| 1.0.1 | 2026-12-06 | Mike Fullerton | Code exists: implementation claimed; adds ClaudeCommandProgram.swift to the library's file list |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation, written from the phase 1 design before the code exists |
