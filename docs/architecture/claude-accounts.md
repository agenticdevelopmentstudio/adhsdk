# Saved Claude accounts: the engine, the lock and the account command

Reference for two adhsdk framework targets, `AgenticDeveloperHubSDKClaudeAccounts`
(the engine) and `AgenticDeveloperHubSDKClaudeAccountsCLI` (the `claude`
account command), as they stand on `main`. Both live in
`packages/apple/AgenticDeveloperHubSDK/`. The decisions behind them and what was
rejected are in `../planning/2026-12-07-claude-account-manager-decisions.md`;
state and provenance are in `../planning/claude-account-manager-status.md`.

## Why they exist

Saved Claude accounts (setup tokens and logins kept in the keychain, one of
them installed as the machine-wide Claude Code login) used to be managed by
Stenographer's menu-bar app and `steno claude`. They are now adhsdk code, so
every caller runs the same logic:

- Stenographer's app, `stenographerd` and `steno claude`. The daemon and the CLI
  reach the app's custody of the keychain over XPC; the app, the XPC transport
  and the `steno claude` program value are built in Stenographer.
- adtoolkit's `claude-accounts` CLI (`tools/claude/claude-accounts`), which runs
  the engine in-process with no daemon or app. Its `main.swift` only builds the
  program, transport and terminal and calls `ClaudeCommandRun.run`.
- `PartnerController` and `ClaudeAuthStore` in `AgenticDeveloperHubSDKMacOS`
  (the UI over the engine).

## Where things live

| Tier (`.abstractr.json`) | Target | Directory | Depends on |
|---|---|---|---|
| `apple-adt` | `AgenticDeveloperHubSDK` | `SDK/Sources/` | none of the below |
| `apple-claudeaccounts` | `AgenticDeveloperHubSDKClaudeAccounts` | `ClaudeAccounts/` | `apple-adt` only |
| `apple-claudeaccountscli` | `AgenticDeveloperHubSDKClaudeAccountsCLI` | `ClaudeAccountsCLI/` | the engine, `apple-adt` |
| `apple-macos` | `AgenticDeveloperHubSDKMacOS` | `macOS/Features/ClaudeAccounts/` | the engine (re-exported) |
| `apple-tests` | `AgenticDeveloperHubSDKClaudeAccountsTests` | `Tests/AgenticDeveloperHubSDKClaudeAccountsTests/{Engine,Lock,CLI,Support}` | all of the above |

Directories are relative to `packages/apple/AgenticDeveloperHubSDK/`. Neither new
target links `AgenticDeveloperHubSDKCore` (see "Core decoupling"). The engine's
sources import no AppKit, SwiftUI or Combine; a source-rules test greps every
source directory. Scheme `AgenticDeveloperHubSDKClaudeAccounts` builds both and
runs the tests; the test bundle is in both aggregate schemes.

`macOS/Features/ClaudeAccounts/ClaudeAccountsReExports.swift` holds
`@_exported import AgenticDeveloperHubSDKClaudeAccounts`, so everything that
imports the macOS module still sees the engine types. `ClaudeAuthStore`
(`@MainActor`, UI, Combine) stays in macOS and calls the engine for reload,
reveal, save, save-login, forget and switch; it contains no `SecItem` call and
no `ClaudeAccountKeychainStore` call.

## The engine: `ClaudeAccounts/`

Files: `ClaudeAccountEngine`, `ClaudeAccountEngineError`, `ClaudeAccountVault`
(vault, live-login and refresher protocols plus their live implementations),
`ClaudeLiveLoginClaim`, `ClaudeLiveLoginAccess` (with `ClaudeLiveLoginError`),
`ClaudeCredentialLock`, `ClaudeLoginRenewal`, `ClaudeAuthStoreError`, and the
keychain code moved from macOS: `ClaudeKeychain`, `ClaudeSavedAccount`
(`ClaudeAccountKeychainStore`), `ClaudeCodeKeychainItem`, `ClaudeCredentialBlob`,
`ClaudeLoginIdentity`, `ClaudeAccountRecord`, `ClaudeAccountsConfiguration`,
`ClaudeAuthCLI`, `ClaudeSetupTokenMinter`.

### `ClaudeAccountEngine` (public struct, Sendable)

`init(vault:liveLogin:refresher:lock:lockTimeout:now:settle:)`. Every argument has a
live default (`ClaudeKeychainVault`, `ClaudeMachineLogin`, `ClaudeOAuthRefresher`,
`ClaudeCredentialLock`, 30 s, `{ Date() }`, a wait of two seconds). `now` is a `@Sendable () -> Date`,
so `usage --loop` counts each tick against the time it draws. Tests pass fakes
for all four seams and never touch a real account.

| Method | What it does |
|---|---|
| `listing() async throws -> ClaudeAccountListing` | Every saved account that could be read, each marked when it is the machine-wide login. Never refreshes. `readFailure` says why some could not be read; `completeListing()` throws it instead. `currentLoginFailure`, which neither throws, says why it could not be read who is logged in; a `saved` reply carries it in `message`. |
| `revealToken(itemKey:)` | The token one item holds, for someone who asked to see it. |
| `accountName(holdingToken:)` | The saved account whose own token is the given one (a login's current access token or a setup token), else nil. Compares tokens in-process. |
| `machineLoginMatch(_:) -> ClaudeMachineLoginMatch` | Whether a saved login is the one Claude Code uses on this Mac, by account and then by token: `.named`, `.sameToken`, `.notCurrent` or `.unknown`, which includes any login while Claude Code's item can't be read. |
| `saveToken(name:token:)` | Stores a `claude setup-token` token; a login under the same name stays. |
| `saveLogin()` and `saveLoginReporting()` | Copies the machine-wide login into the saved store under the name the account reports; the second also says whether it was saved before. Fails when `~/.claude.json` cannot be read. |
| `setUnattended(_:account:) -> Bool` | Marks or unmarks every record saved under a name, and says whether anything changed. Refreshes nothing. |
| `forget(itemKey:)` | Drops one saved credential; never touches Claude Code's own login. |
| `switchTo(account:requiringMark:renew:) -> ClaudeSwitchOutcome` | Installs a saved login as the machine-wide login (`.switched` or `.alreadyCurrent`). `requiringMark` (default false) refuses an unmarked one. |
| `refresh(itemKey:ensuringLifetime:)` and `refreshReporting(...) -> ClaudeRefreshResult` | Refreshes under the lock only when the access token has less than the lifetime left. The result says whether the endpoint was called (`ClaudeRefreshOutcome`: `.refreshed(stored:)`, `.alreadyFresh`, `.unknownExpiry`, `.setupToken`). |
| `token(itemKey:minimumLifetime:requiringMark:) -> ClaudeTokenAnswer` | `.token`, `.machineLogin`, `.currentLoginUnknown`, `.notMarked` (only with `requiringMark`), `.noSuchItem`, `.unavailable` or `.lockUnavailable(message)`. `tokenReporting(...) -> ClaudeTokenResult` adds `isUnstored`: the token is from a refresh that could not be stored. |

Rules the code enforces:

- **Every operation holds the lock from its read to its write**, reads
  included, because `vault.all()` is not a pure read: it settles records into
  their home keychain location and splits legacy items, both writes.
- A refresh **re-reads the item after taking the lock**. An item gone throws
  `ClaudeAccountEngineError.noSuchItem` with no refresher call; a setup token
  is returned as is; a login with `expiry - now >= lifetime` (the boundary
  counts, and an unknown expiry counts as fresh) is returned with no refresher
  call; a refresher throw leaves the record unchanged. A fresh pair is never
  dropped: if the vault write fails the error is logged and the pair is returned
  anyway, because the old refresh token is spent. `ClaudeAccountEngineError` also
  has `.noLogin`, `.machineLogin` and `.currentLoginUnknown`, and for the mark `.noSuchAccount`,
  `.notMarked` and `.markNotStored`.
- **The machine-wide login is never refreshed or handed out by the engine.**
  `refresh` throws `.machineLogin` when it would have to refresh it, and
  `.currentLoginUnknown` for a login that cannot be told apart from it; `token`
  answers the same two. Its refresh token is shared with Claude Code's live
  login and is single use.
- **A partial read never proves an absence.** When one keychain location refuses,
  a record that was read is used, but nothing is reported missing and nothing is
  changed (`ClaudeVaultContents`).
- `switchTo` renews the target first (`renew`, or the engine's refresher when
  nil; always, since only a refresh proves the refresh token alive). The outcome
  mapping is `ClaudeLoginRenewal`: `.unreached` installs as saved; `.lost`
  throws `ClaudeAuthStoreError.renewalUncertain`; `.refreshed` stores the pair
  (a store failure is logged and the pair is installed anyway); `.spent` throws
  `.savedLoginSpent`; `.failed(reason:leftTokenUntouched:)` installs as saved
  only when the token was certainly untouched. No saved login throws
  `.noSavedLogin`; a login saved without its profile throws `.noSavedProfile`.
- **A `Renewer` must never take the credentials lock.** It runs while the switch
  holds it. The lock is re-entrant only inside the switch's own task tree, so a
  renewer served by another process (stenographerd renewing for the app) that
  took it would wait on the switch that waits on it.

### Whose login Claude Code holds

Claude Code writes its keychain item and `~/.claude.json` apart. During a
`/login`, or after a crash between the two, the file names one account while the
item holds another's login. `ClaudeLiveLoginClaim` is the one check of that, and
the sync (`syncSavedCopyOfLiveLogin`), a switch and `saveLogin` each ask it
before they file the login or write over it.

- A saved record that names an account and holds the login's token says whose it
  is. One saved while the file named nobody, under this Mac's user name, says
  nothing. Otherwise the
  name is believed only when a second look, two seconds later
  (`ClaudeAccountEngine.settle`, injected in tests), finds the same account and
  the same login. That is a wait of two seconds each time Claude Code has
  refreshed its token, and none when the saved copy is in step.
- In doubt the sync logs and leaves both sides alone. A switch or a save throws
  a `ClaudeLiveLoginError`; a switch does so before the target is renewed.
- A login another account's record holds is never saved under the name. A switch
  still goes ahead, because that login is saved already. That includes a switch to
  the account the file names: it is `.alreadyCurrent` only when the item isn't
  another account's.
- A record that names nobody is deleted once the account's own record holds the
  same login, so that two records never share one single-use token. It stays when
  it is the only copy. `syncLiveLogin` says which records it deleted
  (`ClaudeLiveLoginSync`); a caller that goes on with the records it read takes
  `applied(to:)` of them first.
- A save never replaces the login of another account of the same name, one whose
  known uuid differs (`savedForAnotherAccount`).
- A login shown to be another account's stays that for the rest of the call, and
  for the retries of one autosave (`saveLogin(heldBy:)`). If Claude Code's item
  moves on to a login no record holds, it may be that account's, refreshed, so it
  is refused with `.anothersLoginMoved`, which asks for a login with `claude` and
  a save of it, not for another try. An autosave set off by a change of login
  starts to do so two minutes after the change: until then, a token that moved is
  taken for the new login, landing after its name. If it was the other account's
  refreshed in those two minutes, it is saved under the wrong name, because nothing
  here tells the two apart. `saveCurrentLogin` is never told whose the login was,
  so after a login with `claude` the save the message asks for works. There is one
  to make because an autosave is retried only while the named account isn't saved.
  A switch says it differently (`.switchLoginMoved`), because the named account
  usually is saved by then. The app then offers no save, and the sync, which isn't
  told whose the login was, can file the moved login under the named account with
  no further switch. So it asks for a login with `claude` now, for a save only
  when that account isn't saved, and says the other account may need a new login
  too. Nothing is kept beyond that: a real new login of the named account's looks
  the same, and would be refused for good. A later call is back at the first limit
  below.
- `ClaudeAuthStore` tries a failed autosave again from the watcher that runs every
  three seconds: after 10 seconds, then twice as long each time up to 10 minutes,
  whatever the failure. It ends when the login is saved, when it changes, when
  autosave is off, and when Claude Code is logged out. Logged out means `logout()`
  worked or `claude auth status` printed that; a check that fails ends nothing.
  For two minutes after a change of login, "logged out" doesn't end it either,
  because `/login` can write the name before the login. Another reason than the
  one shown is shown once. A reload, such as opening the accounts panel, leaves the
  reason in place while a retry waits, except while Claude Code is logged out, which
  is no error: the reason comes back with the login. A login that isn't saved when the
  app starts is left until the next login, because it may have been forgotten on purpose.
- A saved login that is newer is written into Claude Code's item only when both
  hold the same refresh token. That write dates from logins shared between Macs
  through iCloud Keychain, which are kept on one Mac now. With other tokens, a
  save and a switch away are refused until the person logs in with `claude`.
- The check needs every saved record, so a partial read stops all three.

**The limits.**

- A wrong name in the file that outlasts the two-second wait, while the item
  holds a token no record knows, looks like an ordinary refresh, and the login is
  filed under the wrong name. Only Anthropic could say whose the token is; no call
  is made to ask.
- A switch writes over a live login whose account was never saved. It files the
  outgoing login only into a record that exists.
- Claude Code does not take the credentials lock, so what it writes in the moment
  between the last look and the engine's write is not seen.

### The unattended mark

The owner marks the accounts that may be used with nobody at a terminal. The
mark is `ClaudeSavedAccount.unattended`, in the record's own keychain item and
nowhere else, and each record holds its own: an account's login and its setup
token can differ. `ClaudeAccountEngine.countsAsMarked(_:)` is the one rule, and
the listing, a switch and a token all ask it.

- `setUnattended` sets every record under the name at that moment, reads them
  back, and throws `.markNotStored` when the store lost the change. A record
  added later is unmarked.
- A refresh, a switch, a filing and a sync keep the mark. `saveToken` clears it
  when the token differs. `saveLogin` clears it unless the saved and live account
  uuids are both known and equal; when both are known and differ it refuses, and
  the mark stays with the login it was given to.
- A missing or non-boolean value reads as unmarked. So does any record from the
  file-based keychain, which any program can write to, from an item under a bare
  account name, or from an item holding both credentials. The move to the
  data-protection keychain takes the mark out of the bytes it stores.
- A build that does not know the field drops the mark when it rewrites a record.
  The account is then unmarked until the owner marks it again.

### The seams (`ClaudeAccountVault.swift`)

- `ClaudeAccountVault` (`all`, `contents`, `save`, `delete`). Live: `ClaudeKeychainVault`
  over `ClaudeAccountKeychainStore`.
- `ClaudeLiveLogin` (`identity`, `credential`, `accountBlock`, `profile`,
  `switchLogin`).
  Live: `ClaudeMachineLogin` over `ClaudeLoginIdentity` and
  `ClaudeAccountKeychainStore`.
- `ClaudeCredentialRefresher` (`refresh(_:now:)`). Live: `ClaudeOAuthRefresher`
  over the SDK's `ClaudeTokenRefresher`.
- `ClaudeCredentialLocking` (`withLock(timeout:_:)`). Live: `ClaudeCredentialLock`.

### The credentials lock (`ClaudeCredentialLock`)

- `flock(2)` on `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock`
  (`defaultURL`; override with `init(url:)`). The directory is created on
  demand, the file is opened `O_RDWR | O_CREAT | O_CLOEXEC`, mode 0600.
- A waiter polls `LOCK_EX | LOCK_NB` every 25 ms (`pollInterval`) until a
  deadline (the engine's `lockTimeout`, 30 s by default), so a waiting task stays
  cancellable. A waiter past its deadline throws and never runs its body.
- Errors are `ClaudeCredentialLockError.timedOut(path:waited:)` and
  `.unavailable(path:reason:)`; both messages name the lock path.
- The kernel frees an `flock` when its holder dies, so a crashed holder never
  wedges the others. Two engines in one process also serialize (the lock belongs
  to the open file description).
- Re-entrant within one task tree via a `@TaskLocal` list of `Holding` objects,
  and only while the hold is live: a `Task {}` started inside a locked body that
  outlives the hold takes the lock for real.

### Other public types

- `ClaudeAccountsConfiguration` and `ClaudeAccounts.configure(_:)`: the app name
  and keychain service the host's saved items live under, set once at launch
  (reading it first is a `preconditionFailure`).
- `ClaudeLoginRenewal`, `ClaudeAuthStoreError`, `ClaudeAccountEngineError`,
  `ClaudeLoginIdentity` (public `init(email:uuid:)`), `ClaudeAuthCLI`
  (`childEnvironment` is public; `PartnerController` calls it).
- `ClaudeCredentialPrecedence`: the one list of the variables that make Claude
  Code use, or claim, another account than the one chosen for it. A start and the
  shell function's `use`, which give it a token, take the names from
  `outranking`. `ClaudeAuthCLI.childEnvironment` and the login window's script
  (`ClaudeAuthTerminal`), which are about the Mac's own login, take them from
  `outrankingLogin`, which adds a named Anthropic profile and a federation rule.
  The list was made for `claude` 2.1.358 and has to be gone through again for a
  newer one; its comment says how.

## The command library: `ClaudeAccountsCLI/`

The `claude` account command, ported from Stenographer's `steno claude` with its
wording kept byte for byte and no DaemonKit or Stenographer type in it.

Entry point:

```swift
ClaudeCommandRun.run(arguments:program:transport:terminal:stdout:stderr:now:loopInterval:programCheck:) async -> Int32
```

It runs the arguments after the program's own name, returns the exit code and
never calls `exit`. `now` is `@Sendable () -> Date`. `loopInterval`, the wait
between `usage --loop` passes, defaults to 60 s for a program with an `appName`,
whose daemon answers from its cache, and to 300 s for one without, whose every
pass sends real probes (`ClaudeCommand.defaultLoopInterval(for:)`).

Subcommands: `usage` (the default), `list`, `which`, `use`, `clear`,
`<name> [args]` (run claude once as that account), `token`, `save`,
`save-login`, `switch`, `mark` and `unmark` (only where the program offers
unattended use), `forget`, `doctor`, `shell-init`, `help`. An unknown
`-x` option exits 2 with usage on stderr; an unknown bare word is an account
name to launch. `ClaudeCommand.helpText(for:)` and `ClaudeShellInit.script(for:)`
render the help and the shell function for a program.

`which --json` prints one object: `source` (`terminal`, `machine-login` or
`none`), `name` when it is known, and `saved` for the machine-wide login. When
the saved accounts can't be read it exits 1 rather than say `saved` is false.

### Starting `claude`

A start hands the program a token, so `ClaudeProgramCheck` looks at the program
first: it takes the first executable `claude` on `PATH`, resolves every link to
one real file, and checks that file's signature in this process (Apple's root,
team `Q6L2SF6YDW`, identifier `com.anthropic.claude-code`, bundle seal
included). Only then is the token fetched, and `execv` starts that same path.
`ProcessTerminal.startEnvironment` says what changes in the environment `claude`
inherits: the token and `CLAUDE_ACCOUNTS_STARTED_AS` are set, and what would make
Claude Code use another account than the token's (`ClaudeCredentialPrecedence.outranking`),
`BUN_OPTIONS` and `NODE_OPTIONS` are removed. The rest is passed on, `ANTHROPIC_BASE_URL` included. A
first `claude` that fails is refused even when a later one would pass. It holds
at a terminal too, and under `steno claude`. A script named `claude`, such as
a wrapper that starts the real one, is refused. The file can still be replaced between
the check and the start; the command recipe's threat model covers that.

### With nobody at a terminal

A program whose `offersUnattended` is true, which only `claude-accounts` is,
adds these. `steno claude` keeps the terminal rule for every start.

- `mark <name>` and `unmark <name>` need a controlling terminal, checked before
  anything is read. Nothing else is asked. They go through
  `ClaudeAccountsTransport.setUnattended`, which is no wire operation, so no
  relayed request can set a mark.
- `<name>` with no terminal starts `claude` when the record whose token would be
  used is marked. The name is looked up among all accounts first. The token
  request carries `requiresMark`, so the engine looks at the mark again in the
  read the token comes from. The machine-wide login is refused either way.
- `switch <name>` goes to a marked login, at a terminal too. `--any` reaches an
  unmarked one. This is a default, not a barrier: any process may pass `--any`.
- `token` and `use` still need a terminal, marked or not.
- `list` has an `UNATTENDED` column. `list --json` has `unattended` on every row
  under both programs.

What this does and does not protect against is in the command recipe's threat
model.

### `ClaudeCommandProgram`: everything that used to be a `steno` literal

Fields, all but the last required in `init`: `name` (how the command is
typed), `shellFunction`, `commandWords` (words between binary and subcommand,
`[]` for the standalone binary), `shellInitVariable`, `clearedVariable`,
`appName` (nil means in-process: no daemon or app lines in help or `doctor`) and
`accountFingerprintsPath` (where the host publishes token fingerprints, nil when
it publishes none), and `offersUnattended` (false unless given). The static `.claudeAccounts` is the standalone program
(`claude-accounts`, `CLAUDE_ACCOUNTS_SHELL_INIT`, `CLAUDE_ACCOUNTS_CLEARED`, no
app, no fingerprints file). The `steno claude` value is built by Stenographer
(`StenoClaudeProgram.swift`), which passes `AccountFingerprints.defaultPath`.
`ClaudeOutput` wraps a `@Sendable (String) -> Void` (`.standardOutput`,
`.standardError`).

### Transports

`ClaudeAccountsTransport.send(_:) async -> Result<ClaudeAccountResponseDTO,
ClaudeAccountsTransportError>`, plus four functions with a default:

- `accountStates()`: the `usage` reply for a command that needs the saved accounts
  and their token states and no measurement. The default sends a plain `usage`
  request, which a daemon answers from its cache.
- `owner(ofToken:) -> ClaudeTokenOwner` (`.account(name)`, `.unrecognized`,
  `.unknown`; the default is `.unknown`).
- `machineLoginIdentity()`: who `~/.claude.json` names, for `which` and `doctor`
  before they say nobody is logged in. It throws when the file cannot be read.
  The default reads this Mac's file. A login that names a uuid and no email is
  shown by its uuid, and the tables mark the saved record that is that login. For
  a program with an app, `usage` marks only a row named by the uuid, because
  asking which record it is would launch the app.
- `setUnattended(_:account:)` (the default refuses).

`ClaudeAccountsTransportError` is `.unreachable(reason, service:)` (reads
"cannot reach <service>: <reason>"; Stenographer passes "the Stenographer
daemon") or `.refused(reason)`. It replaced Stenographer's `StenoDaemonError`.

- **XPC transport** (Stenographer, `stenographer-cli/Sources/Claude/`): relays to
  `stenographerd`, which asks the app, the keychain's custodian, to do the work.
  Not in adhsdk. It uses `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)`
  from Core, shared wire wording both ends compare on.
- **`ClaudeInProcessTransport(engine:program:renew:send:)`** answers every operation
  from the engine in this process. `send(encoded:using:)` takes the JSONDecoder
  from the caller so the library names no Stenographer type; an undecodable body
  is refused ("The request didn't decode — is the caller older or newer than
  this library?"). `saved` lists summaries built field for field as the app's
  custodian builds them; `switch` says "Claude Code is now logged in as <name>.";
  `forget` refuses a name that has both kinds unless a kind is given, and "already
  forgotten" is a success; `token` uses the daemon's wording with the program's
  name; `refresh` reports whether the endpoint was called; `usage` measures (see
  below), with `custodianConnected: true` and `callerTrust: "in-process"`;
  `accountStates()` answers from the listing alone (`quotas: []`,
  `measuredAt: nil`) and probes and refreshes nothing. `owner(ofToken:)` asks
  `engine.accountName(holdingToken:)`. Its `renew` (same rule: never take the
  lock) lets a host renew a switch's target another way; nil uses the engine's
  refresher. `send` is the network step of the quota probes, the real one unless a
  test gives its own.

### What `usage` measures without a daemon

Every in-process `usage` measures, `--remeasure` or not. Naming an account
measures that account alone. No other command measures. The parts:

- `ClaudeQuotaMeasurer` (`ClaudeAccountsCLI/`, internal) does a round. It first
  gets a token for each saved credential, one at a time under the credentials
  lock, then probes them all together with no lock held. An account with a login
  and a setup token is probed twice. One that fails gets a reading with an
  `errorText`, and the others are unaffected.
- **It refreshes an expired saved login first**, through
  `engine.refreshReporting`, which spends that login's single-use refresh token
  and stores the new pair. If the pair cannot be stored, the account's token
  status is `spent`; a `token` reply says it in `message`, which the command
  writes to stderr. It never
  refreshes the login the Mac is using now: that one is measured with Claude
  Code's own live token, and when that has expired the reading says so. One that
  may be that login is not refreshed either.
- `ClaudeQuotaProbe` (`SDK/Sources/ClaudeAccounts/`) is the probe: a request for
  one token of output from the cheapest model, and the reading of the
  `anthropic-ratelimit-unified-*` headers of its reply. Nothing else carries a
  subscription's 5-hour and 7-day use. The daemon's quota cache uses the same type.
- `ClaudeQuotaBurnRate` (same folder) is the share of a window's quota used over
  the share of the window elapsed: 1.0 uses it up exactly at the reset. It has no
  value in the first 1% of a window, after the reset, or without a percentage.

### Naming the pinned token's account

`which`, `doctor` and the usage/list marker share one lookup: the terminal's
fingerprints file first (`ProcessTerminal.accountName(forToken:)`, from
`program.accountFingerprintsPath`), then the transport's `owner(ofToken:)`, then
`CLAUDE_ACCOUNTS_STARTED_AS`, which a start leaves in the child's environment
(the token's fingerprint and the account's name). The last one names a login
that was refreshed after the start, whose old token the store no longer holds. A
miss reads "unrecognized" when the program has a fingerprints path, or when the
transport read every saved account and none holds the token. Otherwise (no
lookup could run, or some accounts could not be read) the command says the
account is unknown rather than claim something nobody checked. `claude-accounts` has no fingerprints file,
so it asks the engine. The terminal never touches the keychain.

### Terminal and presentation

`ClaudeTerminal` is the protocol (TTY checks, pinned token, shell wrapper,
prompts, `execClaude`); `ProcessTerminal(program:)` is the real one.
`ClaudeAccountsPresentation` and `ClaudeCredentialRef` resolve an account name
(and `--login` / `--token`) against the saved list. `ClaudeCLIOutput.swift` has
the `padRight`, `formatDuration`, `wholeNumber` and JSON printing helpers.

## Account fingerprints

`AccountFingerprints` (`SDK/Sources/ClaudeAuth/`) is the file of SHA-256(token)
to account name that the host publishes so processes that cannot read the
keychain (the daemon, the CLI) can still name the account a token belongs to,
without ever holding a token. Every call takes the path:
`accountName(forToken:atPath:)`, `publish(_:atPath:now:)`, `fingerprint(of:)`,
`parse`, `merge`, with up to `historyPerAccount` (8) digests per account. Where
the file lives is the host's: Core's `AccountFingerprints+Stenographer.swift`
supplies `defaultPath` (`account-fingerprints.json` in Stenographer's support
directory) and the overloads that default to it. A host must say its path (or
nil) when it builds a `ClaudeCommandProgram`.

## Core decoupling

After phase 1 both new frameworks still linked `AgenticDeveloperHubSDKCore`,
only for five `Sessions.ClaudeAccount*` DTOs and a few helpers. Core carries
Stenographer's identity (`com.agenticdevelopmentstudio.stenographer`), which
would have shipped inside the standalone `claude-accounts` app. The decoupling
(PR #112) moved what the two targets needed from `Core/` down to the lowest
tier, `SDK/Sources/` (module `AgenticDeveloperHubSDK`, tier `apple-adt`), and
dropped both targets' Core dependency:

- Wire types: `ClaudeAccountsWire`, an empty namespace enum, with
  `ClaudeAccountOperation`, `ClaudeAccountRequestDTO`,
  `ClaudeSavedAccountSummaryDTO`, `ClaudeAccountResponseDTO`, `ClaudeTokenState`,
  `ClaudeAccountTokenStatusDTO`, `ClaudeAccountsDTO` and `AccountQuotaReadingDTO`
  (`SDK/Sources/ClaudeAccounts/Wire/`). The JSON is unchanged. Core keeps the
  `Sessions.` names as typealiases, so Stenographer compiles unchanged.
- Also moved to `SDK/Sources/`: `ClaudeCredentialKind`, `ClaudeOAuthCredential`,
  `ClaudeTokenRefresher`, `AccountFingerprints` (the format; the Stenographer
  path stays in Core), `ClaudeCLI`, `BlockingWork`, `CommandRunner`, `ProcessEnv`,
  `ProcessExitWatch`, `DigestHex`, `ShortText`.
- Stays in Core: `Sessions.ClaudeAccountRelay` (`noCustodianReason`,
  `appBundleIdentifier`, `namedInstanceRefusal(instance:)`), because it names
  Stenographer.
- `.abstractr.json`: `apple-claudeaccounts` depends on `apple-adt` only;
  `apple-claudeaccountscli` on the engine and `apple-adt`.
- The test helper that reads `ClaudeSavedAccountSummaryDTO` follows it to
  `SDK/Sources/ClaudeAccounts`. The moved code was brought back under strict
  concurrency and SwiftLint (`.swiftlint.yml`, `project.yml`).

## Recipes

`cookbook/foundation/claude-accounts/`: `claude-account-engine`,
`claude-credential-lock`, `claude-accounts-command`, `claude-quota-probe` (the
probe, the burn rate and the measurer), `claude-credential-kind` and
`claude-o-auth-credential`. Each file's header has its version.
`claude-accounts-command` went to 2.0.0 because removing the default for
`accountFingerprintsPath` breaks every host's source.

## Provenance

Derived from the merged ranges `83aa34a8a..4cbb39c11` (phase 1, PR #107: engine,
lock, command library, in-process transport, review fixes) and
`7be57f4bb..58b6a2f1f` (Core decoupling, PR #112: the Core move, the required
fingerprints path, `owner(ofToken:)`, the strict and lint repair). Code read at
`d78d73dc6`. The `claude-account-manager` contract's decisions file is the source
for the why.
