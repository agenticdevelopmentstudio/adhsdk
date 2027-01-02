---
id: 762008bf-160b-4b64-abc5-c317a382ce90
title: "Claude Accounts Command"
type: ingredient
version: 7.0.2
status: review
language: en
created: 2026-12-06
modified: 2027-01-01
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

The command library `AgenticDeveloperHubSDKClaudeAccountsCLI`: one implementation of the saved-Claude-accounts command line, run under two program names. Stenographer's `steno claude` runs it with a daemon-and-app transport; the standalone `claude-accounts` tool runs it with an in-process transport that answers from the account engine and, for `usage`, measures each saved account's quota itself, as [adhsdk.ingredient.foundation.claude-accounts.claude-quota-probe](cookbook:ae480b9d-6aa4-4f83-a338-ef3c2fae49f9) specifies. The library parses arguments, resolves account names, prints tables, gates secret-bearing commands to a person at a terminal, pins a terminal to an account through a shell function, and returns an exit code. Under `claude-accounts` alone it also lets the owner mark saved accounts for unattended use, starts `claude` without a terminal as a marked account, and switches to marked logins unless told otherwise. Under either name it starts only a `claude` signed by Anthropic. It never calls `exit`, never names a DaemonKit or Stenographer type, and holds no `steno` literal: everything that used to be one is a field of `ClaudeCommandProgram`, supplied by the caller. The `steno claude` value of that program is built by Stenographer (phase 2 of the account-manager contract) and, until then, by the library's tests.

The code is ported from Stenographer's `stenographer-cli/Sources/Claude/` with its wording kept byte for byte under `steno claude`, and with the program name substituted under another. A program without an app also gets its own words where the reference names the daemon, the app or its menu. The library depends on the engine target and on the foundation framework, not on Core. The engine is specified by `adhsdk.ingredient.foundation.claude-accounts.claude-account-engine` and its cross-process lock by `adhsdk.ingredient.foundation.claude-accounts.claude-credential-lock`. The request and response shapes it sends are specified by [adhsdk.ingredient.foundation.sessions.wire.claude-account-request-dt-os](cookbook:3f1efb26-3dfb-4e6c-bbbc-32609151ce78); the credential kinds and item-key spelling it addresses by [adhsdk.ingredient.foundation.claude-accounts.claude-credential-kind](cookbook:d457c4d4-005c-4fcb-a3a6-3e1680bcb561); and the named instance Stenographer's transport refuses for by [adhsdk.ingredient.foundation.stenographer.stenographer-instance](cookbook:fe798f91-076e-41fc-9713-907b744c5539).

This recipe is written from the phase 1 design (sections 4, 5 and 6, cases 1.4 to 1.7) and the reference code; the library's files are `ClaudeQuotaMeasurer.swift` (specified by the quota-probe recipe), `ClaudeCommand.swift`, `ClaudeCommandProgram.swift`, `ClaudeAccountsPresentation.swift`, `ClaudeTerminal.swift`, `ClaudeShellInit.swift`, `ClaudeAccountsTransport.swift`, `ClaudeCLIOutput.swift`, `ClaudeInProcessTransport.swift` and `ClaudeProgramCheck.swift`.

Where the mark is kept, and which records it covers, is specified by the engine recipe ([adhsdk.ingredient.foundation.claude-accounts.claude-account-engine](cookbook:50bc989e-11ef-4580-883c-364e294583db)), under "The unattended mark". This recipe says a record *counts as marked* and leaves the meaning to `mark-scope` there. The threat model is under Privacy.

## Behavioral Requirements

### Target and independence

- **target-shape**: The library MUST be a framework target named `AgenticDeveloperHubSDKClaudeAccountsCLI` whose sources are `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/`.
- **target-dependencies**: The target MUST depend on the engine target `AgenticDeveloperHubSDKClaudeAccounts` and on the foundation framework `AgenticDeveloperHubSDK-macOS`, and on no Core, DaemonKit or Stenographer target; its sources MUST NOT import `AgenticDeveloperHubSDKCore`.
- **abstractr-tier**: The library MUST sit in the abstractr tier `apple-claudeaccountscli`, which depends on `apple-claudeaccounts` and `apple-adt`.
- **no-foreign-types**: The library source MUST NOT name `CLICommand`, `CLIContext`, `CLIWriter`, `StenoDaemonError` or any other DaemonKit or Stenographer type.
- **no-steno-literal**: The library source MUST NOT contain the literal `steno`; every place the reference code spelled it comes from a `ClaudeCommandProgram` field.
- **ported-pieces**: The library MUST hold the command (`ClaudeCommand.swift`), the presentation (`ClaudeAccountsPresentation.swift`), the terminal (`ClaudeTerminal.swift`), the shell-init (`ClaudeShellInit.swift`), the transport protocol (`ClaudeAccountsTransport.swift`), the output helpers (`ClaudeCLIOutput.swift`) and the in-process transport (`ClaudeInProcessTransport.swift`). Finding and checking `claude` is a new file, `ClaudeProgramCheck.swift`.

### Program parameters and entry point

- **program-fields**: `ClaudeCommandProgram` MUST carry eight fields: `name`, `shellFunction`, `commandWords`, `shellInitVariable`, `clearedVariable`, `appName`, `accountFingerprintsPath` and `offersUnattended`. `accountFingerprintsPath` MUST be a required initializer parameter with no default, so every host names its fingerprints file or nil where it builds its program: a host that publishes a file and forgot to pass it would otherwise lose the pinned token's account without a compile error. `offersUnattended` (`Bool`) MUST default to false in the initializer, so a host that says nothing keeps the terminal rule for every start.
- **program-unattended**: `offersUnattended` MUST be true for the `claude-accounts` program and false for `steno claude`. It alone decides whether `mark` and `unmark` are subcommands, whether a start without a terminal is allowed for a marked account, whether `switch` goes to marked logins by default, and whether `--any` means anything. With it false, `mark` and `unmark` are account names like any other word, `--any` is ignored as an unknown flag of `switch` is, and every start needs a terminal, for a marked account too.
- **program-steno-values**: The `steno claude` program MUST have `name` `steno claude`, `shellFunction` `steno`, `commandWords` `["claude"]`, `shellInitVariable` `STENO_SHELL_INIT`, `clearedVariable` `STENO_CLAUDE_CLEARED`, `appName` `Stenographer` and `offersUnattended` false.
- **program-standalone-values**: The `claude-accounts` program MUST have `name` `claude-accounts`, `shellFunction` `claude-accounts`, `commandWords` `[]`, `appName` nil and `offersUnattended` true.
- **program-built-by-caller**: The library MUST NOT define the `steno claude` program value; the caller builds it.
- **appname-meaning**: `appName` MUST name what launches for relayed work and what `doctor` checks; nil MUST mean in-process, with no daemon line and no app line in `doctor`.
- **entry-point**: `ClaudeCommandRun.run(arguments:program:transport:terminal:stdout:stderr:now:loopInterval:programCheck:)` MUST be `async` and MUST return an `Int32` exit code. `programCheck` (`ClaudeProgramCheck`) MUST default to the real check, so a host's call compiles unchanged.
- **entry-never-exits**: The entry point MUST NOT call `exit`.
- **entry-takes-everything**: The entry point MUST take its program name, transport, terminal, output sinks, clock, loop interval and program check from its parameters and MUST read none of them from a global.
- **loop-interval-default**: `loopInterval` MUST be optional. When the caller gives none it MUST be 60 seconds for a program with an `appName`, whose daemon answers from its cache, and 300 seconds for one without, because each pass there sends real probes; 300 seconds is the daemon's own measuring interval.
- **output-type**: `ClaudeOutput` MUST wrap one `@Sendable (String) -> Void` and MUST be what `stdout` and `stderr` are.
- **token-lifetime**: A token fetched for `use`, `token` or running as an account MUST be requested with `minimumLifetime` 1800 seconds (`terminalTokenLifetime`, 30 minutes).

### Subcommand dispatch

- **dispatch**: The first argument MUST select the subcommand: `usage`, `list`, `which`, `use`, `clear`, `token`, `save`, `save-login`, `switch`, `forget`, `doctor`, `shell-init`, or `help`, `--help`, `-h`; and, when the program offers unattended use, `mark` and `unmark`. A subcommand's word always wins over an account saved under the same name: such an account is never started by that word, and stays reachable as the argument of `mark`, `unmark`, `forget` and the rest.
- **no-arguments**: With no arguments the command MUST behave as `usage` with no arguments.
- **help-output**: `help`, `--help` and `-h` MUST write the help text to stdout and return 0.
- **help-text**: The help text MUST be the reference text with `steno claude` replaced by the program name and the shell-init line replaced by the program's own; for a program without an `appName`, the lines for `list`, `switch` and `doctor` MUST also name no app, menu or daemon. It begins `usage: <name> [command]`, lists each subcommand with the reference descriptions, and ends with the legend `👈 this terminal's account   🔑 the machine-wide login`. The `steno claude` help MUST stay the reference text unchanged.
- **help-unattended**: When the program offers unattended use the help text MUST also list `mark <name>` (`let <name> run claude with no terminal`) and `unmark <name>` (`stop that`), show `which [--json]` and `switch <name> [--any]` (`--any reaches a login that is not marked`), and add `✓ marked for unattended use` to the legend.
- **unknown-option**: A first argument beginning with `-` that is not a help flag MUST write `unknown option <arg>`, a blank line and the help text to stderr and return 2.
- **launch-fallthrough**: Any other first argument MUST be treated as an account name to run `claude` as once, with the remaining arguments passed through byte for byte and never read by this command. `<account> --any` therefore passes `--any` to `claude` and changes no rule here, and `--any <account>` is an unknown option: there is no override for a start.
- **usage-error-shape**: A usage error MUST write the message, a blank line and the help text to stderr and return 2.
- **shell-init-output**: `shell-init` MUST write the shell script to stdout and return 0.

### Reads

- **usage-fetch**: `usage` MUST send a `usage` request, with `remeasure` true only when `--remeasure` was given, and it is cleared after the first fetch that succeeds (a failed fetch in a loop keeps it); otherwise `remeasure` is omitted.
- **usage-name-filter**: `usage <name>` MUST resolve the name through `accountStates()` first, then send `usage` with `account` set to the exact account name, and show only the tokens and quotas of that account, keeping `measuredAt`. An account with both a login and a setup token keeps both rows and both readings. A name that does not resolve MUST fail before the measuring request is sent, so no account is probed for a mistyped name.
- **usage-only-measures**: `usage` (and no arguments, which is `usage`) MUST be the only command that sends a measuring `usage` request. A daemon transport's `accountStates()` also travels as a plain `usage` request, which the daemon answers from its cache. `use`, `token`, running as an account at a terminal and `doctor` MUST read the accounts through `accountStates()`; `list`, `switch`, `forget`, `mark`, `unmark`, `which --json` with a machine-wide login and no pinned token, and running as an account without a terminal send `saved`, as `usage` may in-process to place its marker (`markers-no-email`); plain `which`, `clear`, `save`, `save-login`, `shell-init`, `help` and an unknown option ask for no account states. None of them probes, and none refreshes a login because of measuring.
- **usage-partial-failure**: A reading with an error text MUST NOT make `usage` fail: it prints every reading and returns 0, even when every reading failed.
- **usage-json**: `usage --json` MUST print the (filtered) accounts as JSON instead of the table: snake_case `tokens`, `quotas` and `measured_at`, with `five_hour_burn_rate` and `seven_day_burn_rate` in a reading that has them. An absent value's key is omitted, never null or 0.
- **usage-loop**: `usage --loop` MUST clear the screen with `ESC[H ESC[2J` before each table (not before JSON output), sleep for `loopInterval` after each pass, and repeat until the task is cancelled. Each pass measures once.
- **usage-loop-survives-failure**: In a loop a failed fetch MUST print its reason, wait `loopInterval` and ask again; without `--loop` a failed fetch MUST return 1.
- **list**: `list` MUST send a `saved` request, print the saved table (or JSON with `--json`) and return 0; a failed fetch MUST return 1. `list --json` MUST carry `unattended` on every row, true when the record counts as marked and false when it does not, under either program.
- **which-pinned**: `which` with a pinned token MUST print `👈 this terminal: <name>`; when a lookup ran and no saved account holds the token, `👈 this terminal: a token no saved account recognizes`; and when no lookup could run, or the saved accounts were read only in part and none of those read holds it, `👈 this terminal: a token whose account is unknown`.
- **which-unpinned**: `which` with no pinned token MUST print `🔑 the machine-wide login: <email>`. When the terminal's `machineLogin` is empty it MUST ask the transport's `machineLoginIdentity()` before saying that nobody is logged in, because the terminal's answer is one quick look at a file Claude Code rewrites whole. An account found there is printed by its `ClaudeLoginIdentity.displayName`: the email, or the uuid when the login names no email. Only when it names neither MUST it print `Not logged in — no terminal token and no machine-wide login.`
- **which-json**: `which --json` MUST write one JSON object and a newline to stdout and nothing else there, with these keys: `source` (always; `terminal`, `machine-login` or `none`), `name` (when known) and `saved` (only when `source` is `machine-login`). An absent value's key is omitted, never null. Both programs MUST answer in this shape. The object MUST NOT hold a token or a token's fingerprint. `which` without `--json` prints what `which-pinned` and `which-unpinned` say.
- **which-json-terminal**: With a pinned token `source` MUST be `terminal` and `name` the account `pinned-owner` finds. When it finds none, whether the token is unrecognized or its account unknown, `name` MUST be omitted and the exit code is still 0. The machine-wide login's name MUST NOT stand in for it, and no `saved` request is sent.
- **which-json-machine-login**: With no pinned token and a machine-wide login, `source` MUST be `machine-login`, and `saved` MUST be true exactly when a row of the `saved` reply has `isCurrentLogin` true. That is the engine's `isLogin(of:)` rule over login records only (uuid first, then name or identity, ignoring case), so a setup token under the same email does not count. `name` MUST be the login's email. A login that names only a uuid is still a login: `name` is then the name of the saved record that is the current login, and is omitted when it is not saved.
- **which-json-none**: With no pinned token and `hasMachineLogin` false, `which --json` MUST ask the transport's `machineLoginIdentity()`. An empty identity gives `source` `none` alone, with exit code 0 and no request. One that names an account goes on as `which-json-machine-login`.
- **which-json-unreadable**: When the `saved` request fails, `which --json` MUST write the failure to stderr and nothing to stdout, and return 1: `saved` false would state something nobody checked. That includes saved accounts that could be read only in part. The same holds, for plain `which` too, when `machineLoginIdentity()` throws: a `~/.claude.json` that cannot be read does not say that nobody is logged in. And it holds when no row of the `saved` reply is the current login and the reply's `message` says why that could not be read (`inproc-saved-login-unread`): the message goes to stderr.

### Secret-bearing commands

- **terminal-gate**: `use` and `token`, under either program and for a marked account too, and running as an account under a program that does not offer unattended use, MUST write `<name> will only <what> for someone at a terminal, and this has none.` to stderr, return 1 and send no request when the terminal has no controlling terminal; `<what>` is `hand out a saved account's token` for `use` and `token` and `run claude as a saved account` for the launch. No flag relaxes this: `token --any <name>` is refused the same way.
- **use-needs-wrapper**: `use` MUST write the instruction to load shell-init to stderr, return 2 and send no request when stdout is a terminal.
- **use-prints-token**: `use` with stdout not a terminal MUST print only the token and a newline to stdout.
- **clear-needs-wrapper**: `clear` MUST write the shell-init instruction and `or run: unset CLAUDE_CODE_OAUTH_TOKEN` to stderr and return 2.
- **token-confirms**: `token` MUST ask `Print the <kind> token for <account>? [y/N] ` (the kind's title in lowercase) at the terminal before fetching, and when declined MUST write `Not printed.` to stderr, return 1 and fetch no token.
- **pick-from-list**: With no name, `use` and `token` MUST list the candidates on stderr as `  N) <account> (<kind>)` and read a number with the prompt `Account [1-N]: `; no candidates MUST write `No saved accounts to choose from.` and an unusable answer `No account chosen.`, each returning 1.
- **kind-flag**: `--login` MUST select the OAuth kind and `--token` the long-lived kind; both together MUST write `Pick one of --login and --token.` and return 2.
- **launch**: Running as an account MUST do these in order, and stop at the first that refuses: read the accounts; resolve the typed name; without a terminal, apply `start-machine-login` and then `start-marked-only`; find and check the program (`program-find`, `program-check`); fetch the token; write `Running claude as <account> (<kind>).` to stderr; and replace the process with the checked file, carrying that token. It MUST return 1 with the exec error if the exec returns. No token is fetched before the program has passed, and the token is fetched afresh after it.
- **start-marked-only**: When the program offers unattended use and there is no controlling terminal, a start MUST go ahead only when the record it would use counts as marked. The account's other record, marked or not, changes nothing: with a setup token saved, that is the record a start uses, and its mark is the one that decides. Otherwise it MUST write ``<account> is not marked for unattended use, so claude-accounts will not start claude as it without a terminal. Run `claude-accounts mark <account>` in a terminal to allow it.`` to stderr (the program's own name, the account's full name), return 1, send no token request and start nothing. A mark that cannot be read, because the keychain or the lock refused, is a failed read: its message goes to stderr, the exit code is 1 and nothing starts.
- **start-resolves-over-all**: Without a terminal the name MUST be resolved over every saved record, by the same rules as at a terminal. A fragment that matches a marked and an unmarked account is ambiguous, and one that matches only an unmarked account is refused. The mark is looked at after the record is chosen and never changes which account is meant. No picker or prompt is opened.
- **start-machine-login**: Without a terminal, when the chosen record is the machine-wide login (`isCurrentLogin`), the start MUST be refused with the sentence of `inproc-token-machine-login`, marked or not, before the mark is looked at and with no token request. At a terminal the token request is refused with that sentence, as it always was.
- **start-rechecks-mark**: The token request of a start without a terminal MUST carry `requiresMark` true, so the engine reads the mark from the same read, under the same hold of the lock, as the token it hands out. A mark removed after the command's own look then still stops the start. At a terminal the field is left out.
- **start-at-a-terminal**: At a terminal a start MUST go ahead for a marked and an unmarked account alike, under either program.
- **start-passes-streams**: A start MUST leave stdin, stdout, the working directory and the arguments as the caller gave them, so `claude` works in a pipe or a launchd job and its exit status is the caller's.
- **launch-unknown-name**: A launch name matching no account MUST write `unknown command or account "<name>"` and the help text, returning 2; a name matching some account but not resolving (ambiguous) MUST print the resolution failure and return 1. Both hold with a terminal and, when the program offers unattended use, without one.

### The program that is started

`ClaudeProgramCheck` (`ClaudeProgramCheck.swift`) finds the `claude` a start would run and says whether it is Anthropic's. It takes the search path (the process's `PATH` by default), the working directory and a verifier `@Sendable (String) -> Bool` (the real signature check by default), so a test stands in for each. The check applies to every start, at a terminal and without one, under either program.

- **program-find**: The search path MUST be split on `:` and its entries tried in order. An empty or relative entry MUST be made absolute against the working directory, read once, so the path started is never relative. The candidate is the first `<entry>/claude` that, with links followed, is a regular file this user may execute; a directory, a file without execute permission and a dangling link are passed over, as `execvp` passes over them.
- **program-find-once**: The search MUST run once per start and MUST stop at the first candidate. A candidate that fails the check is refused even when a signed `claude` comes later on the path.
- **program-resolve**: The candidate MUST be resolved to its real path, every link in the chain followed, before it is checked. That one path is what is checked, named in messages and started. Pointing the link elsewhere afterwards changes nothing about this start.
- **program-none**: When there is no candidate, or `PATH` is unset or empty, the start MUST write `Couldn't start claude: there is no claude on PATH.` to stderr, return 1 and send no token request. The default path `execvp` would use is not tried.
- **program-check**: The real verifier MUST accept a file only when its code signature is valid and meets the requirement `anchor apple generic and certificate leaf[subject.OU] = "Q6L2SF6YDW" and identifier "com.anthropic.claude-code"`. It MUST be made with the Security framework (`SecStaticCodeCreateWithPath`, `SecStaticCodeCheckValidityWithErrors`) in this process and not by running a tool, with strict validation, every architecture and nested code checked (`kSecCSStrictValidate`, `kSecCSCheckAllArchitectures`, `kSecCSCheckNestedCode`). For a file that is the main executable of an app bundle that covers the bundle's seal.
- **program-check-same-file**: The verifier MUST also refuse when the main executable the signature information names (`kSecCodeInfoMainExecutable`) is not the file being checked, so a bundle is never vouched for in place of the file that would run.
- **program-check-fails-closed**: An unsigned file, an ad-hoc signature, a file changed after it was signed, the right identifier under another team, the right team with another identifier, and any error from the Security framework MUST all be refused. A script named `claude` is refused, whatever it runs, including a wrapper that starts the real one and an install whose `claude` is a script.
- **program-refusal**: A refused program MUST write `<name> will not start <resolved path>: it is not a claude signed by Anthropic.` to stderr, return 1, send no token request and start nothing. The message names the path and quotes nothing from the signature check.

### Marking for unattended use

These subcommands exist only when the program offers unattended use.

- **mark**: `mark <name>` MUST mark every record saved under the account at that moment, its login and its setup token alike, and `unmark <name>` MUST unmark every one, through the transport's `setUnattended(_:account:)`. A later process sees the change. A success returns 0 and writes one line to stdout naming the full account: `<account> is now marked for unattended use.` or `<account> is no longer marked for unattended use.`
- **mark-no-change**: `mark` on an account whose every record already counts as marked MUST return 0 with `<account> was already marked for unattended use.`, and `unmark` on one with no marked record MUST return 0 with `<account> was not marked for unattended use.`
- **mark-terminal**: An attached controlling terminal MUST be enough for `mark` and `unmark`. It is the check `use` and `token` make: `/dev/tty` opens. None of the four MUST ask for Touch ID, a password or any other proof of a person, and `mark` and `unmark` ask no question. The check does not tell a person from a program: any process can allocate a pseudo-terminal (`script`, `pty.spawn`), and so run `mark` itself. The owner accepted that. (Decided by the owner, Q9 of the claude-accounts-unattended contract.)
- **mark-gate**: With no controlling terminal `mark` and `unmark` MUST each write `<name> will only change which accounts run unattended for someone at a terminal, and this has none.` to stderr and return 1. That check MUST come before any request, so a refused call reads no keychain item, takes no lock and moves no record. No flag or environment variable skips it.
- **mark-arguments**: `mark` and `unmark` MUST take exactly one argument, a name. None, more than one, or anything beginning with `-` MUST be a usage error (exit 2) reading `usage: <name> mark <name>` or `usage: <name> unmark <name>`, checked before the terminal, with nothing written.
- **mark-resolves**: The name MUST be resolved among every saved record by `resolve-rules`, with no preference between a login and a setup token, and the exact account name passed on. A name matching none, or several, MUST print the resolution failure, return 1 and mark nothing. A fragment matching one account is accepted without a question; the reply names the full account.
- **mark-one-way-in**: Marking MUST NOT be an operation of the wire request, and no request field may set a mark. A request relayed by a daemon or answered by a host's app therefore cannot change one.
- **mark-write-fails**: A keychain or lock failure MUST write its message to stderr and return 1 with no success line.
- **mark-is-a-default-for-switch**: The mark is a default for `switch` and not a barrier: any caller, a model included, may pass `--any`. For a start without a terminal it is required, and nothing overrides it.

### Writes

- **save**: `save <name>` MUST read the token with echo off at the prompt ``Paste the `claude setup-token` token for <name>: `` when stdin is a terminal and from stdin otherwise, and send `save_token`.
- **save-empty**: An empty or missing token MUST write `No token given.` to stderr and return 1 without a request.
- **save-login**: `save-login` MUST send `save_login`, with or without a terminal, and print the reply, which names the account saved (`inproc-save-login-success`). What it does to the mark of the record it updates is the engine recipe's `mark-credential-change`.
- **switch**: `switch <name>` MUST resolve the name among all saved logins, marked and not, then send `switch` with the exact account name. A fragment that matches a marked and an unmarked login is ambiguous and is never settled by the mark. A name that has only a setup token matches no login and fails as it does today, `No saved account matches "<typed>".`, with or without `--any`; no setup token is ever written to `~/.claude/settings.json`.
- **switch-marked-default**: When the program offers unattended use and `--any` was not given, `switch` MUST go only to a login whose own record counts as marked (a mark on the account's setup token does not count), at a terminal and without one, and MUST ask no question that overrides this. For another login it MUST write ``<account> is not marked for unattended use. Pass --any to switch to it anyway, or run `<name> mark <account>` in a terminal to mark it.`` to stderr, return 1 and send no `switch` request, so nothing is renewed or written. The request it does send MUST carry `requiresMark` true, so the engine decides again from the read it switches on.
- **switch-any**: `--any` MAY come before or after the name and needs no terminal. The request is then sent without `requiresMark`. Every other refusal of a switch still applies, and neither the target's mark nor the outgoing login's changes. Only the exact flag counts: another flag is ignored, as before, and the default applies. `switch --any` with no name is a usage error.
- **switch-already-current**: A `switch` to the login that is already the machine-wide login MUST succeed as today, marked or not, because it changes nothing.
- **switch-policy-is-here**: The marked-only default MUST live in this command and not in the engine. The engine's switch and the in-process transport take any saved login unless the request says otherwise, so a host's menu and `steno claude switch` behave as they did.
- **any-elsewhere**: `--any` given to a command other than `switch` MUST NOT change what it does; `mark` and `unmark` refuse it as a flag they do not take.
- **forget**: `forget <name> [--login|--token]` MUST resolve the name, send `forget` with the exact account name, and pass the credential kind only when the user named one.
- **forget-confirms-fragment**: `forget` with a name that is not the exact account name MUST ask `Forget <account>? It can't be undone.` and, when declined, write `Nothing forgotten — give the full name to forget without asking.` and return 1.
- **write-reply**: A successful write MUST print the response message, or `Done.` when it has none, and return 0.
- **missing-name-usage**: `save`, `switch` and `forget` with no name MUST be usage errors reading `usage: <name> save <name>`, `usage: <name> switch <name>` (with ` [--any]` after it when the program offers unattended use) and `usage: <name> forget <name> [--login|--token]`.

### Resolution and presentation

- **resolve-rules**: Name resolution MUST prefer an exact account name; otherwise accept a case-insensitive substring that exactly one account contains; and when the account has both kinds saved and no kind is given, prefer the setup token.
- **resolve-failures**: Resolution MUST fail with `No saved account matches "<typed>".` for no match, `"<typed>" matches N accounts: <a>, <b>. Be more specific.` for several, and `<account> has no <kind> credential saved.` (the kind's title in lowercase) when the named kind is absent.
- **usage-table**: The usage table MUST have a header row `ACCOUNT`, `KIND`, `5-HOUR`, `7-DAY`, `TOKEN` padded to 34, 11, 17 and 17 columns, one row per saved credential, and a `Measured <duration> ago.` line when `measuredAt` is set.
- **usage-table-empty**: With no tokens the usage table MUST read `No saved accounts. Save one with` the program's `save <name>` and `save-login` commands.
- **saved-table**: The saved table MUST have columns `ACCOUNT`, `KIND`, `KEYCHAIN`, `SAVED` (padded 34, 11, 10) and read `No saved accounts.` when empty. When the program offers unattended use it MUST have a column `UNATTENDED`, padded to 12, between `KEYCHAIN` and `SAVED`, holding `✓` on a row whose record counts as marked and nothing on the others. The column is apart from the row's leading marker, so a row can show both. Without unattended use the table is unchanged.
- **markers**: A row MUST be marked `👈 ` when it is this terminal's account, `🔑 ` when the terminal is unpinned and it is the machine-wide OAuth login, and three spaces otherwise.
- **markers-no-email**: When the machine-wide login names a uuid and no email, `🔑 ` MUST go to the login row that `list`'s `saved` reply says is the current login (`isCurrentLogin`), whatever name it is saved under. `usage` has no such field, so it MUST mark the login row named by the uuid, and when there is none, a program without an `appName` MUST ask `saved` which record it is; a failure of that request only leaves the row unmarked. A program with an `appName` MUST NOT send it: `saved` is answered by the app, which would be launched and waited for, on every pass of `--loop`, to place a marker. No row is marked there unless one is named by the uuid. With `--json`, a pinned terminal or a login that names an email no such request is sent either.
- **token-state-text**: A usable or refreshed token MUST read `ok, <compact> left` (`ok` with no expiry seconds, `expired` at or below 0), an unknown state `ok (no expiry)` with no expiry seconds, `ok, <compact> left` above 0 and `expired, Claude Code refreshes it` at or below 0 (a daemon reports so the login Claude Code is using, or may be; `testALoginLeftToClaudeCodeReadsItsExpiry`), and any other state its name with underscores as spaces plus ` — <detail>`.
- **window-text**: A quota window MUST read `<n>%` with ` ↻<compact>` while its reset is in the future, `—` with no reading, and `error` for a missing reading with an error text; only the 5-HOUR column is given the error text, so a missing 7-DAY reading always reads `—`.
- **compact-format**: A compact duration MUST be `<d>d<h>h` from one day, `<h>h<m>m` from one hour, and `<m>m` with a minimum of 1.
- **numbers-never-trap**: A percentage, a duration or a count of minutes that this library writes as a whole number MUST go through one conversion, `wholeNumber`, which drops the fraction, gives the largest or smallest `Int` for a value outside its range, and gives 0 for a value that is not a number. These values come from response headers, a daemon's reply and saved records, and Swift stops the process when it converts one outside the range. One absurd reading MUST NOT cost the other accounts their rows.
- **output-helpers**: `ClaudeCLIOutput.swift` MUST provide `padRight` (truncate to width minus one plus `…`, then pad), `formatDuration` (`Ns`, `Nm Ns`, `Nh Nm`) `wholeNumber` (`numbers-never-trap`) and `printJSONData` (pretty, sorted keys, unescaped slashes, ISO 8601 dates, snake-case keys, `{}` on encode failure).

### Doctor

- **doctor-checks**: `doctor` MUST print one `✓` or `✗` line per check and return 0 only when every check passed, else 1.
- **doctor-daemon-lines**: When `appName` is not nil, `doctor` MUST ask `accountStates()` and, on success, print `✓ daemon answers`; the trust line `the daemon trusts this <shellFunction> (<trust>)` (`<shellFunction>` is the program's own, `steno` for `steno claude`; `<trust>` is `callerTrust`, `unknown` when absent; a `✗` only when it is `rejected`); the app line, `the <appName> app is connected to switch, save and forget` (`✓`) when `custodianConnected` is true and `the <appName> app isn't connected — switch, save and forget will launch it` (`✗`) otherwise; and `<N> saved credential` (plural `s` unless N is 1) ` held by the daemon` (`✓` only when N is above 0). On failure it MUST print the failure's message as the only daemon line, marked `✗`.
- **doctor-in-process**: When `appName` is nil, `doctor` MUST ask `accountStates()`, which probes and refreshes nothing, and print no daemon line and no app line: on success `✓ the saved accounts answer` and `<N> saved credential` (plural `s` unless N is 1; `✓` only when N is above 0), and on failure the failure's message as one `✗` line.
- **doctor-shell**: `doctor` MUST report whether shell-init is loaded (``shell-init is loaded — `use` and `clear` work here`` as a `✓` line, or `shell-init isn't loaded — open a new terminal, or run eval` followed by the program's shell-init command as a `✗` line), then print `  this terminal: <account|an unrecognized token|a token whose account is unknown|not pinned>` and `  machine-wide login: <email|uuid|none>`.
- **doctor-login-unreadable**: When the terminal's `machineLogin` is empty, `doctor` MUST ask the transport's `machineLoginIdentity()`, as `which` does, and print the `displayName` it finds: the email, or the uuid when there is no email. When that throws, the line MUST be `  machine-wide login: unknown. ` followed by the error's description, never `none`. The line is information and not a check, so it changes no exit code.

### Terminal

- **terminal-protocol**: `ClaudeTerminal` MUST expose `stdinIsTTY`, `stdoutIsTTY`, `hasControllingTerminal`, `pinnedToken`, `startedAs`, `hasShellWrapper`, `machineLogin`, `hasMachineLogin`, `accountName(forToken:)`, `readLine`, `confirm`, `readSecret`, `readStdin` and `execClaude(path:token:account:arguments:)`. A protocol extension MUST default `hasMachineLogin` to whether `machineLogin` is non-empty and `startedAs` to nil, so a host's stand-in changes only its exec call.
- **terminal-account-name**: `ProcessTerminal.accountName(forToken:)` MUST look the token up in the fingerprints file at the program's `accountFingerprintsPath`, and MUST return the empty string when that path is nil; the library names no default path.
- **terminal-machine-login**: `ProcessTerminal.hasMachineLogin` MUST be true when `~/.claude.json` names an email or a uuid. `machineLogin` is the email alone; for a login without one, plain `which`, `doctor` and the markers ask the transport's `machineLoginIdentity()`.
- **started-as**: A start MUST leave the child a variable `CLAUDE_ACCOUNTS_STARTED_AS` holding `<fingerprint>:<account>`, the SHA-256 fingerprint (`AccountFingerprints.fingerprint(of:)`) of the token it was given and the full account name. `ProcessTerminal.startedAs` MUST read it from the process's own environment. It names an account only for a pinned token whose fingerprint is the one it holds, so a later `use`, or a `claude` started inside as another account, is never given the old name. It holds no token, no output prints it, and it decides nothing but a name to show.
- **pinned-owner**: The command MUST name a pinned token's account from the terminal's `accountName(forToken:)` first, then from the transport's `owner(ofToken:)`, and last, when neither names one, from `startedAs`. The last step is what names a process started as a login that has since been refreshed: the store keeps only a login's current access token, so the one the process holds is found nowhere else. A miss MUST be unrecognized when the program names a fingerprints file or the transport answers `.unrecognized`, and unknown only when the program has no fingerprints path and the transport answers `.unknown`. `which`, `doctor` and the 👈 marker in `usage` and `list` MUST all use this one lookup, so the standalone `claude-accounts`, which has no fingerprints file, names the pinned account.
- **terminal-tty-reads**: `readLine` MUST read from `/dev/tty` after writing its prompt to stderr, so a picker works while stdout is captured by the shell function.
- **terminal-confirm**: `confirm` MUST return true only for `y` or `yes` (any case) typed at a controlling terminal.
- **terminal-secret**: `readSecret` MUST read with echo off and clear its buffer afterwards.
- **terminal-pinned-token**: `pinnedToken` MUST be `CLAUDE_CODE_OAUTH_TOKEN` from the process's own environment, else the nearest ancestor's, but when the program's `clearedVariable` holds a pid, MUST NOT read that process or any above it.
- **terminal-wrapper-flag**: `hasShellWrapper` MUST be true only when the program's `shellInitVariable` is `1` in the environment.
- **terminal-exec**: `execClaude(path:token:account:arguments:)` MUST set `CLAUDE_CODE_OAUTH_TOKEN` to the token, replacing an inherited one, set `CLAUDE_ACCOUNTS_STARTED_AS`, remove what `start-outranking` and `start-runtime-options` name, and exec the file at `path` with `execv`, `argv[0]` staying `claude`. It MUST NOT search `PATH`. A file gone or replaced by something that cannot run makes the exec fail with `Couldn't start claude: <strerror>`; no other `claude` is tried. Every other variable is passed on as it came (see the threat model).
- **start-outranking**: A start MUST remove from the environment every variable that would make `claude` use, or claim, another account than the one whose token it is given, and, but for what `start-runtime-options` names, no other variable. The names MUST come from the engine's `ClaudeCredentialPrecedence.outranking` (`outranking-list` in the engine recipe, which names them by group). With any of them left, `claude` might not run as the account the start named. The list was made for `claude` 2.1.358, on 2027-01-01, from two sources. One is its documentation: "Authentication precedence" at `code.claude.com/docs/en/authentication`, which puts cloud provider credentials first, and `code.claude.com/docs/en/env-vars`, which lists the six provider switches and says that `CLAUDE_CODE_SIMPLE` is the same as `--bare`, a mode that does not read `CLAUDE_CODE_OAUTH_TOKEN`. The other is the names in the program itself, which keeps its variables in groups, one for signing in and one for where requests go. Most names of the gateway, hand-over, host app and account label groups are in no documentation; what they do is read from the names and from the program's messages about them, and was not tried. A newer `claude` needs both sources read again. Passed on, on purpose, are: `ANTHROPIC_BASE_URL` and `ANTHROPIC_CUSTOM_HEADERS`, a router or a gateway the owner puts in front of `claude` and the headers it asks for; a provider's own settings and keys (`ANTHROPIC_AWS_API_KEY`, the `AWS_*` names), because they do nothing without its switch; `ANTHROPIC_PROFILE` and the federation variables, because the documented order puts them after the token; `CLAUDE_CODE_OAUTH_REFRESH_TOKEN`, `CLAUDE_CODE_OAUTH_SCOPES` and `CLAUDE_CODE_OAUTH_CLIENT_ID`, because they are for signing in and not for choosing among credentials; and the variables that say where a login is stored or which service it is for (`CLAUDE_CONFIG_DIR`, `CLAUDE_SECURESTORAGE_CONFIG_DIR`, `ANTHROPIC_CONFIG_DIR`, `CLAUDE_CODE_CUSTOM_OAUTH_URL`, `USE_LOCAL_OAUTH`, `USE_STAGING_OAUTH`), because a given token is used instead of a stored login and removing one could change the settings `claude` runs with.
- **start-runtime-options**: A start MUST remove `BUN_OPTIONS` and `NODE_OPTIONS` from the environment. They are options for a JavaScript runtime and can make it load a file of the caller's choosing, which the signature check says nothing about. What `claude` itself starts then inherits neither, so somebody who sets `NODE_OPTIONS` for their own tools sets it again inside the session.

### Shell-init

- **shell-function**: The script MUST define a shell function named `shellFunction` that handles `<commandWords> use` and `<commandWords> clear` and passes everything else through to the real binary.
- **shell-use**: For `use` the function MUST capture the token from the real binary's stdout, export `CLAUDE_CODE_OAUTH_TOKEN`, unset the cleared variable and every variable `start-outranking` names, from the same list, and run `which`. With one of them left, the terminal might be pinned in name only. `BUN_OPTIONS` and `NODE_OPTIONS` stay: they choose no credential, and they are the shell user's own settings (`start-runtime-options` is about a start alone).
- **shell-clear**: For `clear` the function MUST unset `CLAUDE_CODE_OAUTH_TOKEN`, export the cleared variable as the shell's pid (`$$`) and run `which`.
- **shell-marker-not-exported**: The shell-init variable MUST be set to `1` only on each call the function makes and MUST NOT be exported.
- **shell-no-steno**: The `claude-accounts` script MUST contain no `steno`.

### Transport

- **transport-protocol**: `ClaudeAccountsTransport` MUST be a `Sendable` protocol whose `send` takes a `ClaudeAccountsWire.ClaudeAccountRequestDTO` and returns `Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>` (Core's `Sessions` aliases name the same types), asynchronously, and whose `owner(ofToken:) async -> ClaudeTokenOwner` says which saved account holds a token.
- **transport-owner-default**: `owner(ofToken:)` MUST default to `.unknown`, so a transport that never sees the saved tokens (a daemon relay) needs no change. `ClaudeTokenOwner` MUST be `.account(name)`, `.unrecognized` (every saved account was read and none holds the token) or `.unknown` (no lookup could run, or the saved accounts were read only in part and none of those read holds it).
- **transport-account-states**: `ClaudeAccountsTransport` MUST also have `accountStates() async`, with the same result type as `send`: the `usage` reply for a caller that needs the saved accounts and not a measurement. It MUST default to sending a plain `usage` request, so a daemon transport needs no change and the daemon keeps answering from its cache under its own rule.
- **transport-machine-login**: `ClaudeAccountsTransport` MUST also have `machineLoginIdentity() async throws -> ClaudeLoginIdentity`: who `~/.claude.json` names, empty when it names no account, and an error when the file is there and cannot be read. It MUST default to reading this Mac's file through `ClaudeLoginIdentity.profile()`, so a daemon transport needs no change. The in-process transport answers from the engine's live login.
- **transport-set-unattended**: `ClaudeAccountsTransport` MUST also have `setUnattended(_ marked: Bool, account: String) async`, answering with the same result type as `send`. It MUST default to a refusal, `Accounts can be marked only with claude-accounts.`, so a transport that relays to a daemon or an app cannot mark and needs no change.
- **token-notice**: A `token` reply MAY carry a `message` beside the token: something the user must know about the login the token came from. The command MUST write it and a newline to stderr as soon as it has the token, then go on. A start still starts, and `use` and `token` still print only the token to stdout.
- **transport-error-unreachable**: `ClaudeAccountsTransportError.unreachable(reason, service:)` MUST read `cannot reach <service>: <reason>`.
- **transport-error-refused**: `ClaudeAccountsTransportError.refused(reason)` MUST read as its reason.
- **transport-error-exit**: A transport failure MUST write its message and a newline to stderr and return 1.
- **service-name**: Stenographer MUST pass `the Stenographer daemon` as the service so the unreachable text is unchanged.
- **named-instance-refusal**: The named-instance refusal sentence MUST be `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)` in Core, specified by the request-DTO recipe, not a member of this library.
- **fetch-failures**: A `usage` reply with no accounts MUST write `<answerer> sent no accounts.`, and a `token` reply with no or empty token `<answerer> sent no token for <account>.`, each returning 1 from the command. `<answerer>` is `The daemon` for a program with an `appName` and `The account store` for one without.

### In-process transport

`ClaudeInProcessTransport(engine:)` answers every `ClaudeAccountOperation` from the engine (`adhsdk.ingredient.foundation.claude-accounts.claude-account-engine`), with quota readings from its own probe ([adhsdk.ingredient.foundation.claude-accounts.claude-quota-probe](cookbook:ae480b9d-6aa4-4f83-a338-ef3c2fae49f9)), with the wording of `ClaudeAccountCustodian` and of the daemon's `ClaudeAccountService`. It starts no daemon and no app. Each engine or vault error is a refusal carrying the error's description; none crashes.

- **inproc-saved**: `saved` MUST answer `saved: [summary]`, each built field for field as `ClaudeAccountCustodian.summary` builds it: `name`, `credentialKind` (the kind raw value), `itemKey`, `addedAt`, `expiresAt`, `refreshExpiresAt`, `isCurrentLogin`, `location` (the location raw value) and `unattended` (the listing's own answer to whether the record counts as marked).
- **inproc-saved-login-unread**: When the listing could not read the current login (`listing-login-unread` in the engine recipe), the `saved` reply MUST carry the accounts as ever and the error's description as its `message`. `list` MUST print its table or JSON as it always does, write the message to stderr after the program's name and a colon, and return 0. A transport that relays the reply carries the message with it.
- **inproc-saved-error**: A vault error in `saved` MUST be a refusal with its description, never an empty list. A read that got only part of the saved accounts is such an error (the engine's `completeListing()`), and `forget` treats it the same way.
- **inproc-switch-no-name**: `switch` with no account MUST be refused `No account named.`
- **inproc-switch-success**: `switch` MUST answer `Claude Code is now logged in as <name>.`, and the same sentence when the account is already current.
- **inproc-switch-failure**: A failed `switch` MUST be refused with the error's description.
- **inproc-requires-mark**: `switch` and `token` with `requiresMark` true MUST pass that to the engine, and a record that does not count as marked MUST be refused `<name> is not marked for unattended use.` (the item key's account name for `token`), with nothing renewed, refreshed, written or handed out. Without the field each behaves as before.
- **inproc-set-unattended**: `setUnattended(_:account:)` MUST call the engine's `setUnattended(_:account:)` and answer with the sentence `mark` or `mark-no-change` gives. An engine error is a refusal with its description.
- **inproc-save-token-invalid**: `save_token` with no account, no token or an empty token MUST be refused `Saving a token needs an account name and a token.`
- **inproc-save-token-success**: `save_token` MUST answer `Saved a setup token for <name>.`, replacing an existing token of that name.
- **inproc-save-login-success**: `save_login` MUST answer `Saved <account-name> OAuth login`, the same whether or not the login was saved before, with no second sentence and no full stop. The name MUST be the saved record's `name`, not a second read of the login. Neither the sentence nor an error quotes the keychain tool or a token.
- **inproc-save-login-none**: `save_login` with no machine-wide login MUST be refused with `ClaudeCredentialBlobError.noLogin`'s description. A `~/.claude.json` that cannot be read MUST be refused with its own error, `ClaudeLoginIdentity.ConfigError.unreadable`'s description, and nothing is saved.
- **inproc-forget-no-name**: `forget` with no account MUST be refused `No account named.`
- **inproc-forget-gone**: `forget` matching no saved record MUST answer `<name> is already forgotten.`, including when a kind is given that the account lacks.
- **inproc-forget-ambiguous**: `forget` matching both kinds with no kind given MUST be refused `<name> has both a login and a setup token saved — say which: --login or --token.`
- **inproc-forget-success**: `forget` MUST answer `Forgot <itemKey>.`
- **inproc-token-no-item**: `token` with no `itemKey` MUST be refused `No saved credential named.`
- **inproc-token-machine-login**: `token` for the machine-wide login MUST be refused with the daemon's `machineLoginReason` sentence in which `steno claude` is replaced by the program name, and MUST never hand the login's token out.
- **inproc-token-unstored**: When `token` refreshed a login and the new pair could not be stored, the saved login is dead, because its refresh token is spent. The answer MUST still be the fresh token, with the `message` `<account>: refreshed, but the new login couldn't be stored; log in as <account> with claude and save it again`: the wording `usage` uses (`inproc-usage-tokens-after`).
- **inproc-token-login-unknown**: `token` for a login the engine cannot tell from the machine-wide one MUST be refused with `ClaudeAccountEngineError.currentLoginUnknown`'s description.
- **inproc-token-unavailable**: `token` for an unknown item MUST be refused `No saved credential is kept under <itemKey>.`, and for one whose refresh failed ``<itemKey> has no token with N minutes of life left, and refreshing it failed — see `<program> usage` for its state.``, N being the requested lifetime in minutes, rounded. When N is 0 the sentence says `no usable token` in place of `no token with N minutes of life left`.
- **inproc-token-valid**: `token` for a saved token with enough life MUST answer it as `token`, refreshing under the lock first when it has less than `minimumLifetime` left.
- **inproc-usage**: `usage` MUST measure on every call, with or without `remeasure`, and answer `accounts` with one token status and one quota reading per saved record, both in the saved listing's order, `measuredAt` set to the measurement's instant, `custodianConnected: true` and `callerTrust: "in-process"`. With no saved records it MUST answer empty `tokens` and `quotas` and a nil `measuredAt`, and send no probe.
- **inproc-usage-account**: A `usage` request that names an `account` MUST measure and answer only that account's records. A name no record has is an empty answer, not a refusal.
- **inproc-usage-refresh**: `usage` MUST refresh an expired saved login through the engine before probing it, and MUST measure the current machine login with Claude Code's live token and never refresh it, by the rules under "Getting a token to probe with" in the quota-probe recipe. A login that may be the current one is never refreshed either (`token-current-unknown` there).
- **inproc-usage-tokens-after**: The token statuses MUST describe the records as they are after the refreshes, so a login `usage` just refreshed reads `usable`. A login that was refreshed and could not be stored MUST read `spent`, with the detail `refreshed, but the new login couldn't be stored; log in as <account> with claude and save it again`. When that second listing fails, the first one MUST be used. The current login's status is still judged from its saved record, so it can read `expired` beside a good reading.
- **inproc-account-states**: `accountStates()` MUST answer as `usage` does but with `quotas: []` and `measuredAt: nil`, from the listing alone: no probe, no refresh and no read of the live token.
- **inproc-probe-seam**: The transport's initializer MUST take the probe's send step, defaulting to the real one, so a test counts probes and feeds replies without a network.
- **inproc-usage-states**: A token status MUST be `unknown` for a setup token or a record with no expiry, `expired` when the expiry is past, and otherwise `usable` with `secondsRemaining`, or `spent` as `inproc-usage-tokens-after` says.
- **inproc-usage-error**: A vault or lock failure in the listing, a partial read included, MUST refuse `usage` and `accountStates()` with its description, and no probe is sent. A failure that belongs to one account's refresh or probe MUST be that account's reading and not a refusal.
- **inproc-owner**: `ClaudeInProcessTransport.owner(ofToken:)` MUST answer from `engine.accountName(holdingToken:)`: `.account(name)` when a saved record's revealable token is the token, `.unrecognized` when every record was read and none is, and `.unknown` when the engine throws (the lock or the vault refused, or the vault was read only in part and no record that was read holds the token). It reads no fingerprints file.
- **inproc-refresh**: `refresh` with no `itemKey` MUST be refused `No saved credential named.` Otherwise it MUST ask the engine to refresh the item under the lock and answer by what the engine did, saying `Refreshed` only when the token endpoint was called:
  - refreshed and stored: `Refreshed <itemKey>.`
  - refreshed, but the keychain did not take the new login: `Refreshed <itemKey>, but couldn't store the new login in the keychain — the saved copy still holds the old one, whose refresh token is now spent.`
  - enough life left: `<itemKey> already has <N> minutes left; nothing refreshed.`
  - a login with no expiry: `<itemKey> doesn't say when it expires; nothing refreshed.`
  - a setup token: `<itemKey> is a setup token, which never needs refreshing; nothing refreshed.`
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
| claude-accounts-command-007 | program-standalone-values, help-text, help-unattended, appname-meaning | Run `help` with the `claude-accounts` program (`testClaudeAccountsHelpSaysNoSteno`, cases 1.5.2 and 1.5.3). | Help reads `usage: claude-accounts [command]`, contains no `steno`, and lists `mark`, `unmark`, `which [--json]`, `switch <name> [--any]` and the `✓` legend. |
| claude-accounts-command-008 | missing-name-usage, usage-error-shape | `save` with no name under each program (`testMissingArgumentWithEachName`, case 1.5.8). | stderr has the usage line with that program's name, a blank line and the help; exit 2. |
| claude-accounts-command-009 | unknown-option, usage-error-shape | `--bogus` under each program (`testUnknownOptionWithEachName`, cases 1.5.6 and 1.5.7). | stderr `unknown option --bogus` then help; exit 2. |
| claude-accounts-command-010 | no-arguments | No arguments under each program (`testNoArgumentsWithEachName`, case 1.5.9). | Behaves as `usage`. |
| claude-accounts-command-011 | shell-init-output, shell-function, shell-no-steno | `shell-init` under `steno claude` and under `claude-accounts` (`testStenoShellInitIsTodays`, `testClaudeAccountsShellInitSaysNoSteno`, cases 1.5.10 to 1.5.12). | The first is today's script; the second defines `claude-accounts` and contains no `steno`. |
| claude-accounts-command-012 | shell-use, shell-clear, shell-marker-not-exported | `testTheShellFunctionOnlyExportsWhatUsePrints` (`ClaudeCommandTests`). | Script contains `STENO_SHELL_INIT=1 command steno claude use "$@"`, `export CLAUDE_CODE_OAUTH_TOKEN=`, `unset CLAUDE_CODE_OAUTH_TOKEN`, `export STENO_CLAUDE_CLEARED=$$`, both `ANTHROPIC_` names, and not `export STENO_SHELL_INIT`. The whole text is pinned by `ClaudeCommandProgramNameTests.testStenoShellInitIsTodays`. |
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
| claude-accounts-command-024 | terminal-gate, any-elsewhere | `testNoTokenIsHandedOutWithoutAControllingTerminal`, with `work` marked: `use work`, `token work`, `token --any work` and `use --any work` under each program, and `work` under `steno claude`. | Each exits 1, empty stdout, stderr contains `for someone at a terminal`, no request. |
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
| claude-accounts-command-038 | inproc-save-login-success, inproc-save-login-none | `testSaveLoginWithALogin`, `testSaveLoginWithNoLoginIsRefused`, `testSaveLoginFieldsMatchTheCustodian`. | `Saved <account-name> OAuth login`; no login refused with `ClaudeCredentialBlobError.noLogin`'s description. |
| claude-accounts-command-039 | inproc-forget-gone, inproc-forget-ambiguous, inproc-forget-success, inproc-forget-no-name | `testForgetLoginOnly`, `testForgetTokenOnly`, `testForgetBothWithNoKindIsRefused`, `testForgetBothWithKindLogin`, `testForgetBothWithKindToken`, `testForgetAlreadyForgotten`, `testForgetKindTheAccountLacks`, `testForgetFieldsMatchTheCustodian`. | `Forgot <itemKey>.`; both kinds with no kind `<name> has both a login and a setup token saved — say which: --login or --token.`; gone or lacking kind `<name> is already forgotten.` |
| claude-accounts-command-040 | inproc-token-valid, inproc-token-unavailable, inproc-token-no-item, inproc-token-machine-login | `testTokenValid`, `testTokenNeedingRefreshGoesThroughTheLock`, `testTokenUnsavedIsRefused`, `testTokenFieldsMatchTheDaemon`. | A fresh token is answered; a short one is refreshed under the lock first; an unsaved item is refused `No saved credential is kept under <itemKey>.`; one whose refresh failed gets the `has no token with N minutes of life left` refusal naming the program's `usage` command. |
| claude-accounts-command-041 | inproc-usage, inproc-usage-states, inproc-usage-error | `testUsageForASavedAccount`, `testUsageWhenTheVaultFailsIsRefused`, `testUsageFieldsMatchTheDaemon`, with a stand-in send. | One status and one reading per record, `measuredAt` set, `custodianConnected: true`, `callerTrust: "in-process"`; a vault failure is a refusal and no probe is sent. |
| claude-accounts-command-042 | inproc-usage, launch-unknown-name | `testUsageForAnUnsavedAccountThroughTheCommand`. | The command's own refusal (`No saved account matches "<name>".`), as today. |
| claude-accounts-command-043 | inproc-refresh | A `refresh` request for an expired login, a fresh one, one with no expiry, a setup token, and an expired one whose write fails (`testRefreshRefreshesAnExpiredLogin`, `testRefreshOfAFreshLoginSaysNothingWasRefreshed`, `testRefreshOfALoginWithNoExpirySaysNothingWasRefreshed`, `testRefreshOfASetupTokenSaysNothingWasRefreshed`, `testRefreshWhoseWriteFailsSaysTheNewLoginWasNotStored`). | The sentence `inproc-refresh` gives for each. |
| claude-accounts-command-044 | inproc-undecodable | Undecodable bytes passed to `send(encoded:)` (`testUndecodableOperationIsADefinedRefusal`). | Refused `The request didn't decode — is the caller older or newer than this library?` |
| claude-accounts-command-045 | service-name, transport-error-unreachable | `.unreachable("down", service: "the Stenographer daemon")`. | Reads `cannot reach the Stenographer daemon: down`. |
| claude-accounts-command-046 | fetch-failures | A transport that answers `usage` with no accounts, and one that answers `token` with an empty token, under a program with an `appName` and under `claude-accounts` (`ClaudeStartTests.testAnEmptyAnswerNamesWhoeverWasAsked`). | stderr `The daemon sent no accounts.` / `The daemon sent no token for <account>.`; under `claude-accounts` the same with `The account store`; exit 1. |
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
| claude-accounts-command-065 | mark, mark-resolves | `mark work` then `list --json` from a new run, at a terminal; `me@work.example` is the only match. | Exit 0, `me@work.example is now marked for unattended use.`; the later run shows `unattended` true for it and false for the rest. |
| claude-accounts-command-066 | mark | `unmark work` on that account, then a new run. | Exit 0, `me@work.example is no longer marked for unattended use.`; `unattended` is false. |
| claude-accounts-command-067 | mark-gate | `mark work` and `unmark work` with no controlling terminal. | Each exits 1; stderr contains `for someone at a terminal`; the vault was not read, the lock not taken, and the record is unchanged. |
| claude-accounts-command-068 | mark-resolves | `mark nobody`; `mark me@` where two accounts match. | Exit 1 with the resolution failure each time; nothing marked. |
| claude-accounts-command-069 | mark-arguments | `mark`, `unmark`, `mark a b`, `mark work --any`, with and without a terminal. | Exit 2 with the usage line; nothing written. |
| claude-accounts-command-070 | mark-no-change | `mark` on a marked account; `unmark` on an unmarked one. | Exit 0; `… was already marked for unattended use.`; `… was not marked for unattended use.` |
| claude-accounts-command-071 | mark-write-fails | `mark work` with a vault whose write fails. | Exit 1, the vault's message on stderr, empty stdout. |
| claude-accounts-command-072 | program-unattended, dispatch | `steno claude mark work` at a terminal and without one; `steno claude help`. | `unknown command or account "mark"`, exit 2; today's terminal message, exit 1; the help names neither subcommand. Nothing marked. |
| claude-accounts-command-073 | dispatch | An account saved as `mark`; the run `mark` and the run `mark mark`. | The first is a usage error and starts nothing; the second marks the account. |
| claude-accounts-command-074 | mark-one-way-in, transport-set-unattended | Every wire operation with every field set, sent to an in-process transport; `setUnattended` on a transport that does not implement it. | No record's mark changes; the refusal `Accounts can be marked only with claude-accounts.` |
| claude-accounts-command-075 | saved-table, list | `list` and `list --json` under each program with one marked and one unmarked account, the marked one also this terminal's. | `claude-accounts` shows `✓` under `UNATTENDED` on the marked row beside its `👈`; `steno claude`'s table is unchanged; both JSON lists carry `unattended` on every row. |
| claude-accounts-command-076 | start-marked-only, launch, terminal-exec | `work -p hi`, no controlling terminal, the account marked. | The checked path is started with the account's token, `argv` `claude -p hi`, both `ANTHROPIC_` variables unset. |
| claude-accounts-command-077 | start-marked-only | The same with the account not marked, by its full name and by a fragment; again after an `unmark`. | Exit 1; stderr names `claude-accounts mark me@work.example`; no token request; nothing started. |
| claude-accounts-command-078 | start-at-a-terminal | `work` at a terminal, not marked. | Started; the token request has no `requiresMark`. |
| claude-accounts-command-079 | start-machine-login | The machine-wide login's account, marked and then not, with no controlling terminal. | Exit 1 with the machine-login sentence each time; no token request. |
| claude-accounts-command-080 | start-resolves-over-all, launch-unknown-name | No controlling terminal: a fragment matching a marked and an unmarked account; one matching only an unmarked account; a name matching none. | `matches 2 accounts`, exit 1; the mark refusal, exit 1; `unknown command or account`, exit 2. No prompt opened. |
| claude-accounts-command-081 | start-marked-only | No controlling terminal and a vault that fails to read. | Exit 1 with the vault's message; nothing started. |
| claude-accounts-command-082 | start-rechecks-mark, inproc-requires-mark | The mark is removed between the command's listing and its token request. | Exit 1, `me@work.example is not marked for unattended use.`; no token in the reply, no refresher call, nothing started. |
| claude-accounts-command-083 | launch-fallthrough | `--any work`; `work --any` with no controlling terminal, marked and not. | `unknown option --any`, exit 2; started with `--any` passed to `claude`; the mark refusal. |
| claude-accounts-command-084 | program-check, program-refusal | The first `claude` on the path fails the verifier, at a terminal and without one, under each program. | Exit 1; stderr names the resolved path; no token request; nothing started. |
| claude-accounts-command-085 | program-find-once | A failing `claude` first on the path and a passing one second. | Refused; the second is never checked. |
| claude-accounts-command-086 | program-find | Path entries holding a directory `claude`, a file without execute permission and a dangling link, then a good one. | The good one is checked and started. |
| claude-accounts-command-087 | program-find | An empty entry and a relative entry, with a `claude` in the working directory. | The path checked is absolute. |
| claude-accounts-command-088 | program-resolve, terminal-exec | `claude` is a link to a link to a file, and the first link is pointed elsewhere after the check. | The verifier and the start both got the final file's path; the path was not searched again. |
| claude-accounts-command-089 | program-none | No `claude` on the path; `PATH` unset; `PATH` empty. | Exit 1, `Couldn't start claude: there is no claude on PATH.`; no token request. |
| claude-accounts-command-090 | program-check-fails-closed, program-check-same-file | The real verifier over a script, an unsigned program, one signed ad hoc with the identifier `com.anthropic.claude-code`, one changed after it was signed, a second executable inside a signed bundle, and an Apple-signed system program. | All refused. The right team with another identifier needs a program of Anthropic's to show and has no unit vector; that the installed `claude` is accepted is the live test's in adtoolkit. |
| claude-accounts-command-091 | switch-marked-default | `switch other`, not marked, at a terminal and without one. | Exit 1; stderr names `--any` and `claude-accounts mark`; no `switch` request, no refresher call, nothing written. |
| claude-accounts-command-092 | switch-marked-default | `switch work`, marked, no controlling terminal. | Switches; the request carries `requiresMark` true. |
| claude-accounts-command-093 | switch-any | `switch other --any` and `switch --any other`, no controlling terminal; `switch --any`; `switch other --an`. | The first two switch and leave both accounts' marks as they were; a usage error, exit 2; the refusal of the default. |
| claude-accounts-command-094 | switch-already-current | `switch other` where `other` is the machine-wide login and not marked. | Exit 0 with today's sentence; nothing renewed or written. |
| claude-accounts-command-095 | switch | `switch work` and `switch work --any` where `work` has only a setup token; a fragment matching a marked and an unmarked login. | `No saved account matches "work".`, exit 1; `matches 2 accounts`, exit 1. Nothing written. |
| claude-accounts-command-096 | switch-policy-is-here, program-unattended | `steno claude switch other`, not marked, and the store behind a host's menu switching to it. | Both switch, as today. |
| claude-accounts-command-097 | which-json, which-json-terminal, pinned-owner | `which --json` pinned to a saved account's token. | `{"name": "me@work.example", "source": "terminal"}`, exit 0. |
| claude-accounts-command-098 | which-json-terminal | `which --json` pinned to a token nobody holds, and with a vault that fails. | `source` `terminal` with no `name`, exit 0, and neither the token nor its fingerprint in the output. |
| claude-accounts-command-099 | started-as, pinned-owner | Pinned to a login's earlier access token with `startedAs` matching it; with `startedAs` holding another token's fingerprint. | `name` is the account; no `name`. |
| claude-accounts-command-100 | which-json-machine-login | Not pinned: the login saved, not saved, and saved only as a setup token under its email. | `source` `machine-login`, `name` its email, `saved` true, false and false. |
| claude-accounts-command-101 | which-json-machine-login, terminal-machine-login | `~/.claude.json` names a uuid and no email, the login saved and then not. | `machine-login` with the saved record's name and `saved` true; no `name` and `saved` false. |
| claude-accounts-command-102 | which-json-none | `which --json`, not pinned and no login. | `{"source": "none"}`, exit 0, no request. |
| claude-accounts-command-103 | which-json-unreadable | `which --json`, not pinned, a login present and a vault that fails. | Exit 1, empty stdout, the reason on stderr. |
| claude-accounts-command-104 | which-pinned, which-unpinned | Plain `which` for each case of 030, 054 and 055; and, over a store read only in part, pinned to a stranger and to an account that was read (`ClaudeWhichTests.testPlainWhichOverAPartlyReadStoreSaysTheAccountIsUnknown`). | The same text as before; `… a token whose account is unknown`, and the name of the account that was read. |
| claude-accounts-command-105 | inproc-save-login-success, inproc-save-login-none | `save-login` with no controlling terminal: not saved; saved before; only a setup token saved under the email; nobody logged in. | `Saved <account-name> OAuth login` for the first three; exit 1 with `noLogin`'s description. |
| claude-accounts-command-106 | start-passes-streams | A start whose stdin and stdout are pipes, with the arguments `-p`, an empty string and one holding spaces and a newline. | The stand-in gets the arguments byte for byte; the command has read nothing from stdin and written nothing to stdout. |
| claude-accounts-command-107 | mark, mark-no-change | `mark work` and `unmark work` where `work` has a login and a setup token, and again with only one of them marked. | Every row of `list --json` for the account is marked, then none; with one marked, both sentences are those of a change. |
| claude-accounts-command-108 | start-marked-only, switch-marked-default | An account with both records and no controlling terminal: only the login marked, then only the setup token. | The start is refused with no token request and `switch` goes ahead; then the start uses the setup token and `switch` is refused. |
| claude-accounts-command-109 | mark, save, save-login | A record added by `save` or `save-login` beside a marked one. | The new row is not marked; the old one still is. |
| claude-accounts-command-110 | save, save-login | `save work` with another token, and `save-login` as another account uuid, over a marked record; then a start without a terminal. | `list --json` shows it unmarked, and the start is refused. |
| claude-accounts-command-111 | mark-terminal | `mark work` at a terminal whose stand-in answers no to every question. | Marked; nothing was asked. |
| claude-accounts-command-112 | start-outranking, start-runtime-options, terminal-exec | The environment changes of a start. | `CLAUDE_CODE_OAUTH_TOKEN` and `CLAUDE_ACCOUNTS_STARTED_AS` are set; the names `start-outranking` and `start-runtime-options` list are removed; no other variable is, `ANTHROPIC_BASE_URL`, `ANTHROPIC_PROFILE` and a provider's own keys included. |
| claude-accounts-command-113 | numbers-never-trap, usage-table | `usage` with two accounts, one whose reply gives a utilization of 1e18 and one in ordinary use; then `window`, `tokenState`, `formatDuration` and a refresh message with values outside `Int`'s range. | Exit 0 with a row for each account and the ordinary one's own percentage; text and no trap for the rest. |
| claude-accounts-command-114 | which-unpinned, which-json-none, which-json-unreadable, transport-machine-login | `which` and `which --json`, not pinned and with nobody found by the terminal: a `~/.claude.json` that cannot be read; then one the second look finds an account in. | Exit 1, empty stdout and `Couldn't read ~/.claude.json` on stderr both times; then the account is named by both. |
| claude-accounts-command-115 | which-json-unreadable, inproc-saved-error, inproc-usage-error | A vault that reads only a part of the saved accounts, under `which --json` with a login present and under the in-process requests. | Exit 1, empty stdout, the vault's reason on stderr; each request is refused with it. |
| claude-accounts-command-116 | doctor-login-unreadable, doctor-shell | `doctor` with nobody found by the terminal: a `~/.claude.json` that cannot be read, one that names nobody, and one the second look finds an account in. | `  machine-wide login: unknown. Couldn't read ~/.claude.json, …`; `  machine-wide login: none`; the account's email. The exit code is the same in all three. |
| claude-accounts-command-117 | token-notice, inproc-token-unstored | A saved login that must be refreshed and a vault whose write fails: a start at a terminal, a start without one as a marked account, `use`, and `token` answered with yes; then the same with a vault that stores. | The sentence once on stderr, holding no token; `claude` is started with the fresh token, or the fresh token alone is on stdout; exit codes as without the failure. With a vault that stores, no such sentence. |
| claude-accounts-command-118 | shell-use, shell-clear | The function loaded in zsh and in bash, with every variable of `start-outranking`, `NODE_OPTIONS` and a cleared variable set and a stand-in binary that prints a token; `use work`, then `clear`. | After `use`, `CLAUDE_CODE_OAUTH_TOKEN` is the token, none of the listed variables nor the cleared variable is set, and `NODE_OPTIONS` is untouched. After `clear`, no token is set. |
| claude-accounts-command-119 | which-unpinned, doctor-login-unreadable, markers-no-email, which-json-machine-login | A machine-wide login that names only a uuid: not saved; saved under the uuid; saved under an email with that uuid; and beside another account. `which`, `which --json`, `doctor`, `list` and `usage`. | `which` and `doctor` print the uuid. `list` and `usage` put `🔑 ` on that login's row alone, and on no row when it is not saved. `which --json` has the saved record's name, or no `name` when it is not saved. |
| claude-accounts-command-120 | which-json-unreadable, inproc-saved-login-unread | The terminal finds a login and the listing's own read of `~/.claude.json` fails: `which --json`, `list`, `list --json`, `usage`, `forget` and a start with a marked setup token. | `which --json`: exit 1, empty stdout, the reason on stderr. `list`: the same output as with a readable file but for the current login, the reason on stderr, exit 0. The others work and say nothing about it. |
| claude-accounts-command-121 | markers-no-email | `usage` under a program with an `appName`, for a login that names only a uuid, saved under an email and then under the uuid. | No `saved` request either time; no row marked, then the uuid's row. |

Vectors 065 to 111 were written before the code and are now tests in `ClaudeMarkCommandTests`, `ClaudeUnattendedStartTests`, `ClaudeStartTests`, `ClaudeProgramCheckTests`, `ClaudeSwitchMarkTests`, `ClaudeWhichTests` and `ClaudeSaveLoginCommandTests`; 112 is in `ClaudeStartTests` and 113 in `ClaudeNumbersTests`; 114 and 115 are in `ClaudeWhichTests` and `ClaudePartialReadTests`, 116 in `ClaudeDoctorTests`, 117 in `ClaudeTokenNoticeTests`, 118 in `ClaudeShellInitTests`, 119 in `ClaudeLoginWithoutEmailTests`, 120 in `ClaudeLoginUnreadTests` and 121 in `ClaudeLoginWithoutEmailTests`. Their accounts have one saved record each unless the row says otherwise. A test uses `claude-accounts-test-*` services, temporary homes and stand-ins for the vault, the terminal and the verifier; only the row for `program-check-fails-closed` runs the real verifier, and none starts a real `claude`.

## Edge Cases

- **Null and empty input**: no name where one is needed is a usage error (exit 2) for `save`, `switch` and `forget` (`missing-name-usage`); `usage`, `use` and `token` take no name and pick or show all. An empty token is `No token given.` (`save-empty`). An empty saved list prints `No saved accounts.` (MUST).
- **Boundary values**: a reset time at or before now shows no `↻` suffix; a token whose seconds remaining are 0 or less reads `expired`; any duration under a minute compacts to `1m`; `padRight` truncates a value longer than its width to width minus one characters plus `…` (all MUST).
- **Concurrent access**: the run holds no shared mutable state; each invocation is independent. Mutual exclusion between two processes changing saved accounts belongs to the credential lock under the in-process transport, not to the command (MUST: the transport calls the engine, which takes the lock).
- **Error states**: a transport failure prints its message and returns 1; a vault failure in the in-process transport is a refusal with its description, never a crash; a failed exec of `claude` returns 1 with `Couldn't start claude: <strerror>` (MUST).
- **Offline or disconnected state**: with the Stenographer transport an unreachable daemon prints `cannot reach <service>: <reason>` and exits 1, and a `usage --loop` keeps asking at `loopInterval` until the daemon returns (MUST). The in-process transport uses the network only for the engine's refresher and for the probes of `usage`. A failed refresh is a refusal for `token`, `refresh` and `switch`; for `usage` it is that account's error text, as a failed probe is, and `usage` offline still prints every account and returns 0 (MUST).
- **Cancellation**: `usage --loop` stops when its task is cancelled; no other command checks for cancellation, and a loop sleep that is cancelled ends at the next check (MUST for the loop; the other commands are single-pass).
- **Machine-wide login from a terminal**: the library hands out no token for the machine-wide login in the in-process transport (`inproc-token-machine-login`); a terminal with no pin uses that login without one (MUST).
- **Program-specific sentences with `appName` nil**: the reference sentences that name Stenographer (the `use` refusal's mention of Stenographer adding the function to `~/.zshrc`, and doctor's app lines) are keyed to the program; with a nil `appName` the daemon and app lines go from `doctor`, and `use` says only how to load the function (MUST).
- **Who sent an empty answer**: the fetch failures name whoever the program asks, `The daemon` or `The account store` (`fetch-failures`). The in-process transport never sends an empty answer, so under `claude-accounts` the sentence is seen only with another transport (MUST).

- **A login whose email changed**: `which --json` names the login by its current email. When the saved copy was filed under an earlier one (same uuid), `saved` is true while that name is not the saved account's, so `switch` does not find it by that name; `save-login` then files a second record under the new email, says `Saved`, and does not carry the old record's mark over (MUST).
- **An account removed or renewed after a start**: a process started as an account keeps its token and its name (`started-as`) when the account is forgotten, unmarked or refreshed afterwards. Unmarking stops the next start and ends nothing already running (MUST).
- **`claude` replaced during a start**: an update that removes or swaps the checked file between the check and the exec either fails the exec or runs what is there now; this is the gap the accepted risk names (see the threat model). There is no second search (MUST).
- **A cloud provider's switch in a pinned terminal**: `use` unsets it with the other variables that come before the token (`shell-use`), so a `claude` typed there uses the pinned account (MUST). `clear` does not set it again: the function never keeps what it unset, as with `ANTHROPIC_API_KEY`. A new terminal has it.
- **A start with `-p` when bare mode becomes its default**: Claude Code's documentation (`code.claude.com/docs/en/headless`, read on 2026-12-31) says `--bare` will become the default for `-p` in a future release, and a start with `-p` will then not use the token it is given; today's `-p` is not bare.
- **An account inside an account**: `claude-accounts <b>` run from a process started as `<a>` applies `<b>`'s own mark and replaces the inherited token (MUST).

## Configuration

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
| not stored | the sentence of `inproc-token-unstored` | a start, `use` and `token` |
| not logged in | `Not logged in — no terminal token and no machine-wide login.` | `which` |
| in-process answers | the section 5 sentences | `ClaudeInProcessTransport` |
| marked, unmarked | `<account> is now marked for unattended use.`, `<account> is no longer marked for unattended use.` | `mark`, `unmark` |
| nothing to change | `<account> was already marked for unattended use.`, `<account> was not marked for unattended use.` | `mark`, `unmark` |
| not marked, start | the sentence of `start-marked-only` | a start without a terminal |
| not marked, switch | the sentence of `switch-marked-default` | `switch` without `--any` |
| not Anthropic's | `<name> will not start <resolved path>: it is not a claude signed by Anthropic.` | any start |
| no program | `Couldn't start claude: there is no claude on PATH.` | any start |

## Accessibility Options

Not applicable: the library emits plain text and the loop's clear-screen escape; it reads no display-option setting (the source reads none).

## Feature Flags

Not applicable: the library reads no feature flag; the design names none.

## Analytics

Not applicable: the library emits no analytics event; the design names none.

## Privacy

- **Data handled**: saved account names (emails), credential kinds and expiry times in tables; a saved account's bearer token, which `use`, `token` and a launch fetch; a setup token read by `save`; the machine-wide login's email.
- **Storage**: none by the command; a read token is held in memory only, and `readSecret` zeroes its buffer after use. Saved credentials live in the keychain behind the engine.
- **What a started `claude` carries**: the account's token and, in `CLAUDE_ACCOUNTS_STARTED_AS`, a fingerprint of that token and the account's name, in its environment. Processes of the same user can read both.
- **Transmission**: the command sends the request DTOs to its transport. In process, `usage` sends one probe per saved credential to the Anthropic API with that credential's token, and no output, error text or log holds a token. The token printed by `use` and `token` goes only to stdout, and only after a controlling terminal is confirmed (and, for `token`, after a typed `y`). That keeps out a process with no terminal; one that makes its own pseudo-terminal passes it (see the threat model). The machine-wide login's token is never handed out in-process.
- **Retention**: none beyond the process's lifetime; a launch replaces the process.

### Threat model

First written with the design of unattended starts, before the code, and brought up to date with the code for version 5.0.0. It is to be read again when a new caller, a new way for a record to reach the store or a new way to start `claude` is added.

**1. What is being built**

`claude-accounts` is a signed program that runs as the owner. The owner marks saved accounts at a terminal. A process with no terminal, such as a campaign, a model or a launchd job, may then start `claude` as a marked account or switch the Mac's login. It is never handed a token.

| Flow | From | To | What crosses | Why it is a trust boundary |
|------|------|----|--------------|----------------------------|
| F1 | any process running as the owner | `claude-accounts` | arguments, environment, stdin, the working directory, a terminal or none | The caller may be a person, a model or a program the owner never looked at |
| F2 | `claude-accounts` | the keychain (saved accounts, and Claude Code's own login item) | tokens, refresh tokens, identities, the mark | Saved accounts are readable only by programs signed for the owner's keychain group; setup tokens also sync to the owner's other Macs |
| F3 | `claude-accounts` | the `claude` it starts | the token in the environment, the caller's arguments and the rest of its environment | A file found through the caller's `PATH`, which receives a secret |
| F4 | `claude-accounts` | Anthropic's API and token endpoint | an access token (`usage`), a refresh token (a refresh, a switch) | The network |

What is protected: the saved tokens, the accounts' quota, and which accounts may be used with nobody watching.

**2 and 3. What can go wrong, and what is done about it**

*Mitigated* names the requirement that does it. *Accepted* is used only for what the owner accepted. *Not addressed* means nothing is done and no acceptance is recorded.

| ID | Flow | STRIDE | Threat | Response |
|----|------|--------|--------|----------|
| F1-S1 | F1 | Spoofing | A process with no person behind it makes a pseudo-terminal (`script`, `pty.spawn`), so `/dev/tty` opens, and runs `token` or `use`. | Not addressed: this is so today and is unchanged. `token`'s question is typed at that same terminal, so the process can answer it. |
| F1-S2 | F1 | Spoofing | The same trick runs `mark` or `unmark`, so a model marks an account itself. | Accepted by the owner (Q9): an attached terminal is enough, with no Touch ID or password (`mark-terminal`). |
| F1-T1 | F1 | Tampering | A fragment or a flag makes the command act on another account than the caller meant. | Mitigated: one match or a refusal (`resolve-rules`), full names in every reply, strict arguments for `mark` (`mark-arguments`), exact `--any` (`switch-any`). |
| F1-T2 | F1 | Tampering | The caller edits `~/.claude.json`, which names who the machine's login is, so `save-login` files a credential under another account's record or a login looks current when it is not. | Not addressed here: any process of the owner can write that file. A login that holds Claude Code's own token counts as current whatever the file names, and one that cannot be told apart from it is not refreshed or handed out (`machine-login-match` in the engine recipe). For a marked record: an edited uuid that no longer matches clears the mark, and one edited to match keeps it, which the owner accepted (Q8, `mark-credential-change` in the engine recipe). |
| F1-R1 | F1 | Repudiation | Nobody can tell afterwards who marked an account or which unattended starts ran. | Not addressed: the command keeps no record. It prints what it did to its caller only. |
| F1-I1 | F1 | Information disclosure | A caller learns account names, expiry times and which accounts are marked. | By design: a model is meant to see which accounts are marked. No output holds a token (`which-json`, `summary-no-secret` in the wire recipe). |
| F1-D1 | F1 | Denial of service | A process holds the credentials lock, spends an account's quota through starts or `usage`, forgets a saved account by its exact name, or switches the Mac's login. | Partly mitigated: a waiter gives up after 30 seconds. The quota is in the accepted risk below. The rest is not addressed. |
| F1-E1 | F1 | Elevation of privilege | A process that could not get a token starts `claude` as a marked account and reads the token from it. | Accepted by the owner, in the words below. |
| F1-E2 | F1 | Elevation of privilege | A caller reaches an unmarked login with `switch --any`. | By design, decided by the owner: the mark is a default for `switch` and not a barrier (`mark-is-a-default-for-switch`). |
| F1-E3 | F1 | Elevation of privilege | A caller starts an unmarked account without a terminal through `--any`, `steno claude`, a relayed request or an unmark that lands between the check and the token. | Mitigated: `launch-fallthrough`, `terminal-gate`, `mark-one-way-in`, `start-rechecks-mark`. |
| F2-S1 | F2 | Spoofing | Something writes a saved account with the `security` tool into the file-based login keychain, readable by all (`-A`), and the move into the protected keychain picks it up. | Mitigated for the mark: a record that comes that way arrives unmarked (`mark-not-from-outside` in the engine recipe). The record itself is still taken in and listed, as today. |
| F2-S2 | F2 | Spoofing | The same with an old bare-name item, or one holding both credentials. | Mitigated the same way (`mark-not-from-outside`). |
| F2-T1 | F2 | Tampering | A process changes the mark in place. | Mitigated by the keychain access group: a program not signed for the group can neither read nor write the item. Any program the team signs for the group can, Stenographer among them; its code has no path that sets a mark. |
| F2-T2 | F2 | Tampering | An older build that does not know the mark rewrites a record and drops it. | Fails closed: the account counts as unmarked until the owner marks it again. Accepted by the owner (Q7, `mark-older-build` in the engine recipe). |
| F2-T3 | F2 | Tampering | `save` or `save-login`, which need no terminal, put another credential under a marked name, so later unattended runs work as whoever supplied it. | Mitigated: another setup token, another account uuid or a missing one clears the mark (`mark-credential-change` in the engine recipe). What is left, a caller that edits `~/.claude.json` to keep the uuid, is accepted by the owner (Q8). |
| F2-R1 | F2 | Repudiation | A record does not say when, by whom or on which Mac it was marked. | Not addressed: the record holds the mark alone. |
| F2-I1 | F2 | Information disclosure | An error quotes keychain bytes. | Mitigated: errors carry status text and item keys only (`live-read-failure-text` in the engine recipe). |
| F2-I2 | F2 | Information disclosure | A setup token, and its mark, reach every Mac on the owner's Apple Account through iCloud Keychain, so marking on one Mac allows unattended starts on all of them. | Not addressed: it follows from where setup tokens are kept, and is recorded in the contract as an assumption (Q10), not as the owner's decision. Logins and their marks stay on their Mac. |
| F2-D1 | F2 | Denial of service | The keychain is locked or refuses. | Fails closed: nothing starts, nothing switches and nothing is reported as unmarked or unsaved (`start-marked-only`, `which-json-unreadable`). A partial read of the saved accounts counts as a refusal here. |
| F2-E1 | F2 | Elevation of privilege | A mark is guessed from a value that is not a clear yes. | Mitigated: a missing or malformed value is unmarked (`mark-stored` in the engine recipe). |
| F3-S1 | F3 | Spoofing | A stand-in `claude` earlier on the caller's `PATH` receives the token. | Mitigated: `program-check`, `program-find-once`, before any token is fetched. |
| F3-S2 | F3 | Spoofing | An older `claude` that Anthropic did sign, with a known fault, is put first on the path. | Not addressed: the requirement names the signer and the program, not a version, and revocation is not asked for. |
| F3-S3 | F3 | Spoofing | `claude` uses a credential other than the token it was given, so the run is billed elsewhere and whoever recorded it names the wrong account. | Mitigated for the variables known to do it in `claude` 2.1.358: `start-outranking`. Not addressed for an `Authorization` header in `ANTHROPIC_CUSTOM_HEADERS`, which is passed on and may be sent in place of the token. Not addressed for Claude Code's own settings, which a start does not read: an `apiKeyHelper` comes before the token in the documented order, the `env` block of a settings file can set the removed variables again, and a gateway sign-in replaces the token. |
| F3-T1 | F3 | Tampering | The checked file is replaced between the check and the start. | Narrowed, not closed: the checked path itself is started and `PATH` is not searched again (`program-resolve`, `terminal-exec`). The owner accepted what remains, in the words below. |
| F3-T2 | F3 | Tampering | Inherited `BUN_OPTIONS` or `NODE_OPTIONS` make the signed `claude` load the caller's code. | Mitigated: a start removes both (`start-runtime-options`). |
| F3-T3 | F3 | Tampering | Inherited `DYLD_*` variables load a library into the signed `claude`. | Not removed by this command. macOS is documented to ignore them for a program with the hardened runtime and without the entitlement that allows them, and `claude` 2.1.358 is signed that way. It does carry `disable-library-validation`, so a library it is led to load need not be Anthropic's. The check does not require either property of a later version. |
| F3-T4 | F3 | Tampering | `claude`'s own settings, hooks, plugins and MCP servers, or the caller's arguments, make it run other code. | Not addressed: they are the owner's files and the caller's arguments, passed through on purpose. |
| F3-R1 | F3 | Repudiation | A run cannot be traced to the account it used. | Partly mitigated: the start says `Running claude as <account>` on stderr and the child carries `CLAUDE_ACCOUNTS_STARTED_AS`. Neither is a record. |
| F3-I1 | F3 | Information disclosure | The token is read from the running process's environment. | Accepted by the owner, in the words below. |
| F3-I2 | F3 | Information disclosure | `ANTHROPIC_BASE_URL`, a proxy variable or an added certificate authority (`NODE_EXTRA_CA_CERTS`) sends the token to another server. | Accepted by the owner for `ANTHROPIC_BASE_URL` (2027-01-01): it is passed on, because it is how a router on the Mac itself is put in front of `claude`. Not addressed for the proxy variables and `NODE_EXTRA_CA_CERTS`, which are passed on too. |
| F3-D1 | F3 | Denial of service | `claude` is missing, being updated, or installed as a script. | Fails closed with a message naming the path or the lack of one (`program-none`, `program-refusal`). |
| F3-E1 | F3 | Elevation of privilege | The started `claude` does more than the caller could. | Not applicable beyond the account: it runs as the same user with the same rights. |
| F4-S1 | F4 | Spoofing | Another server answers as Anthropic. | Mitigated by TLS and the system's trust settings, to fixed addresses that no variable changes. The certificate is not pinned. |
| F4-T1 | F4 | Tampering | A reply is altered to report a false quota or plant a token pair. | Mitigated by TLS, as F4-S1. |
| F4-R1 | F4 | Repudiation | The two sides disagree on what was sent. | Not applicable: nothing here is evidence of an order or a payment. |
| F4-I1 | F4 | Information disclosure | A token reaches a log or an error through a failed request. | Mitigated: failures carry a status or a fixed text (the quota-probe recipe). |
| F4-D1 | F4 | Denial of service | Anthropic is unreachable or rate-limits, or a lost reply leaves a spent refresh token. | Mitigated by the engine's renewal rules (`renewal-lost`, `renewal-failed-uncertain`), which stop a switch rather than install a dead login. |
| F4-E1 | F4 | Elevation of privilege | A reply gives a caller rights it lacked. | Not applicable: a reply carries a quota or a fresh pair for the account that asked. |

**Accepted risk.** Accepted by the owner, Mike Fullerton, in the claude-accounts-unattended contract, in these words:

> any process running as the owner can start Claude as a marked account, spend its quota, and read that account's token from the running process's environment. The signature check only keeps a stand-in `claude` out; it does not close the gap between the check and the start.

The owner also accepted three things about the mark itself:

- Any process can allocate a pseudo-terminal and so run `mark` itself (Q9).
- The identity that decides whether a saved login is still the same account comes from `~/.claude.json`, which any of the owner's processes can edit (Q8).
- A build that does not know the mark may drop it when it rewrites a record; the account then reads as unmarked until it is marked again (Q7).

The owner also accepted that `ANTHROPIC_BASE_URL` is passed on to the `claude` a start runs (F3-I2).

The owner accepted those and nothing further. Every row that says *not addressed* is a statement of what the design leaves, for the owner to see.

The mark is a default for `switch` and not a barrier.

**4. Is that enough?**

For what the design claims: a token is not handed to a caller with no terminal, an account nobody marked is not started without one, and a `claude` that Anthropic did not sign gets no token. It does not protect a marked account from a hostile process running as the owner, and does not claim to. Nor does the mark prove that a person set it: a process that makes its own terminal can. It stops a caller that follows the rules, such as a campaign or a model, from using an account the owner did not mean, and it makes a changed credential ask for a new mark.

The mitigations for marks, unattended starts and the `switch` default are in the code. Tests exercise them with stand-ins for the keychain, the terminal and the signature check (the vectors above say which), and the signature check itself against files made for the purpose.

Not tested when version 5.0.0 was written:

- The full test suites had not been run over this code.
- That `claude` honours `BUN_OPTIONS` or `NODE_OPTIONS` was not tried. The row assumes it may, and a start removes both either way. Nor was `ANTHROPIC_BASE_URL` tried with a saved account's token.
- That `claude` prefers a cloud provider's switch to the token rests on its documentation. No start with a switch set was tried.
- What the gateway, hand-over, host app and account label variables do is read from their names and from messages in `claude` 2.1.358. No start with one of them set was tried, and a newer `claude` may have more of them.
- That `DYLD_*` is ignored rests on Apple's documentation and on the entitlements `codesign` prints for version 2.1.358, not on an attempt.
- That the `security` tool cannot write into the keychain group was not tried.
- A swap of the file between the check and the start was not attempted.
- Starting the installed `claude` by its resolved path, instead of through the link on `PATH`, is the live test's in adtoolkit (`test_a_marked_account_starts_the_real_claude_without_a_terminal`). No run of it is recorded here.

## Logging

Not applicable: the library makes no logging call; its only output is the two `ClaudeOutput` sinks.

## Platform Notes

- **SwiftUI**: Not a view layer; nothing in the library imports SwiftUI. A SwiftUI host can call the entry point with its own sinks. The files are the ten under `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/`; `ClaudeTerminal.swift` uses Darwin (`isatty`, `/dev/tty`, `readpassphrase`, `execv`) and `ClaudeProgramCheck.swift` the Security framework (`SecStaticCode`, `SecRequirement`), which is what is specific to macOS.
- **Compose**: Port the program as a data class and the entry point as a suspend function returning an Int; model the transport as an interface returning a result type, and the terminal as an interface so tests script it. A JVM CLI would read the TTY through `System.console()` or JNA.
- **React/Web**: A Node CLI would use `process.stdout`/`process.stdin` with `isTTY` for the TTY checks, `readline` or `read` for prompts, and `child_process.spawn` with `stdio: inherit` for the launch (no exec replacement exists).
- **AppKit / UIKit**: Not applicable to presentation; the library has no AppKit dependency and the host app never calls it (the macOS app's `ClaudeAuthStore` calls the engine directly).
- **WinUI 3**: Build it as a .NET console tool: `ClaudeCommandProgram` as a record, `Task<int> RunAsync(...)` for the entry point returning the process exit code, and `Action<string>` sinks for stdout and stderr. Use `Console.IsInputRedirected` and `Console.IsOutputRedirected` for the TTY checks, the Win32 `CONIN$` console device for the controlling-terminal read (the analogue of `/dev/tty`), and a hidden `Console.ReadKey(true)` loop for secrets. Check the program with `WinVerifyTrust` and the signer's certificate before a launch. A launch is `Process.Start` of the full path with the token in `ProcessStartInfo.Environment` and `Process.WaitForExit`, since Windows has no exec replacement. The shell function becomes a PowerShell function that sets `$env:CLAUDE_CODE_OAUTH_TOKEN`; a child process cannot change the parent's environment on Windows either. The in-process transport calls an engine over Windows Credential Manager (`Windows.Security.Credentials.PasswordVault`) with a named `Mutex` as the cross-process lock.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/` | confirmed (7.0.2) |

## Design Decisions

**Decision**: The library takes every program name from a `ClaudeCommandProgram` and holds no `steno` literal, instead of keeping `steno claude` as the default.
**Rationale**: One library serves two program names; a default would let the standalone tool print `steno` and make the no-literal rule untestable. The design makes the `steno claude` value the caller's.
**Approved**: pending

**Decision**: The entry point returns an exit code and never calls `exit`.
**Rationale**: The same code runs under tests and under two binaries; only the binary's `main` decides how to exit, and a test can assert the code.
**Approved**: pending

**Decision**: Under `steno claude` the wording is kept byte for byte from Stenographer. A program without an app gets other words where Stenographer's name its daemon, its app or its menu.
**Rationale**: The moved Stenographer tests assert its text. `claude-accounts` has no daemon and no app, so a sentence that names one would be false there.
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
**Rationale**: Forgetting deletes a keychain item, and the daemon trusts every caller, so a secret is printed only where a terminal is attached, and `use` only for a wrapper that captures it. The threat model says what an attached terminal does not prove.
**Approved**: pending

**Decision**: The mark gates a start without a terminal, `switch` goes to marked logins unless `--any` is passed, and a started `claude` must be signed by Anthropic.
**Rationale**: The owner decided all three in the claude-accounts-unattended contract, with the risk recorded in the threat model. Nobody is handed a token without a terminal, because no agent or campaign needs one.
**Approved**: yes

**Decision**: `mark` and `unmark` need a controlling terminal and nothing more, and set every record saved under the name.
**Rationale**: The owner decided both in the claude-accounts-unattended contract (Q9 and Q6), and accepted that a process can make itself a terminal. The threat model records it.
**Approved**: yes

**Decision**: Whether a program offers unattended use is a field of `ClaudeCommandProgram`, false unless the caller says otherwise.
**Rationale**: `steno claude` keeps the terminal rule for marked accounts, and one library serves both names. A default of false means a host that has not been changed gains no way to start `claude` unattended.
**Approved**: pending

**Decision**: Marking is a function of the transport with a refusing default, and not a ninth wire operation.
**Rationale**: A wire operation could be relayed, and only the command run at a terminal may change a mark. It also keeps an older decoder from meeting an operation it cannot read.
**Approved**: pending

**Decision**: The command looks at the mark in the listing, and asks the engine to look again with the token or the switch (`requiresMark`).
**Rationale**: The first look gives a clear message and sends no token request. The second closes the gap in which the owner unmarks an account. The default stays the command's: the engine checks a mark only when asked.
**Approved**: pending

**Decision**: The signature is checked before the token is fetched, the resolved file is started by its path, and the check runs at a terminal too.
**Rationale**: A refused program then costs no refresh and never coincides with a token in memory. Searching `PATH` a second time could find another file. A stand-in is no safer for having a person in front of it. Checking the installed `claude` took about 0.2 seconds with `codesign`.
**Approved**: pending

**Decision**: A start removes every variable known to make Claude Code use, or claim, another account than the token's, and `BUN_OPTIONS` and `NODE_OPTIONS`. It passes on the caller's other environment variables, `ANTHROPIC_BASE_URL` included.
**Rationale**: The first group would run `claude` as somebody else, or as nobody. The two runtime options have no known use in a start and could load other code into a `claude` that was just checked. `ANTHROPIC_BASE_URL` has a use, a router on the Mac itself; the owner accepted that it is passed on (F3-I2 in the threat model). None of this protects a marked account from a hostile caller, which can read the token from the started process.
**Approved**: pending

**Decision**: The name of a refreshed login's process comes from a variable the start leaves in it, bound to its token by a fingerprint.
**Rationale**: The store keeps only a login's current access token. Keeping earlier fingerprints would mean a file or more in the keychain record; the variable needs neither, and the fingerprint keeps it from naming a token pinned later.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | partial | Security |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because parsing, presentation, terminal access, transport and the engine are separate types behind protocols, and the library names no daemon type. `must-unit-test-business-logic` is partial: the code and its tests exist, but the full suites had not been run over them when version 6.0.0 was written. The vectors from 065 on are held by the test classes named under them, and the earlier ones by the moved `ClaudeCommandTests`, `ClaudeCommandProgramNameTests`, `ClaudeCommandLibraryRulesTests`, `ClaudeInProcessTransportTests` and the usage tests under `Quota/`. `should-return-typed-errors` passes because every transport failure, vault failure and missing input has a defined message and exit code. `should-keep-access-tokens-short-lived` is partial: the library requests a 30-minute lifetime and never hands out the machine-wide login, but expiry and revocation are the engine's, not this library's. `must-make-user-facing-strings-localizable` fails because every user-facing string is English text in source with no localization table, as the Localization section states.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 7.0.2 | 2027-01-01 | Mike Fullerton | One rule says when a token's owner is unrecognized and when unknown, a partial read included, and the others follow it |
| 7.0.1 | 2027-01-01 | Mike Fullerton | Plain which over a partly read store says the account is unknown |
| 7.0.0 | 2027-01-01 | Mike Fullerton | A start and `use` also remove the variables that hand claude another credential, route it through a gateway or a host app, or name another account; the recipe says how the list was made, for which claude, and what is passed on |
| 6.0.0 | 2027-01-01 | Mike Fullerton | A start and `use` also remove the cloud provider switches, which Claude Code prefers to the token, and CLAUDE_CODE_SIMPLE, which turns it off, and a start BUN_OPTIONS and NODE_OPTIONS; a number too large for the tables is drawn, not trapped on; the empty-reply, token and refresh messages are given per program and per outcome; nobody logged in is said only after a second look that could read `~/.claude.json`, by `doctor` too, a login that names only a uuid is shown and marked, a partial read of the saved accounts is an error, `list` and `which --json` say when the current login could not be read, and a login that was refreshed for a start or a token and could not be stored is reported |
| 5.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 5.0.0 | 2027-01-01 | Mike Fullerton | save-login answers one sentence, Saved <account-name> OAuth login, whether or not the login was saved before; inproc-save-login-updated is gone |
| 4.0.0 | 2026-12-30 | Mike Fullerton | The owner marks accounts for unattended use: mark and unmark, starts without a terminal as a marked account, switch goes to marked logins unless --any; every start checks that claude is signed by Anthropic; which --json; save-login says whether it saved or updated; threat model |
| 3.0.0 | 2026-12-30 | Mike Fullerton | usage measures: the in-process transport answers with quota readings and burn rates from its own probe; every other command reads the accounts through accountStates, which never probes or refreshes |
| 2.0.0 | 2026-12-07 | Mike Fullerton | The library depends on the foundation framework, not Core; the program names the fingerprints file, a required initializer parameter with no default; the transport names a pinned token's account from the saved tokens, so claude-accounts names it with no fingerprints file, and which says unknown when no lookup could run |
| 1.0.1 | 2026-12-06 | Mike Fullerton | Code exists: implementation claimed; adds ClaudeCommandProgram.swift to the library's file list |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation, written from the phase 1 design before the code exists |
