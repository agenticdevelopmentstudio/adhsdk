# Claude account manager, phase 1: the engine and the command library in adhsdk

Contract: `claude-account-manager` (project `stenographer`), phase 1.
Base: adhsdk `0be4f50dc`, Stenographer `28c87fc` (reference only, not edited).

> Written before the code. What shipped, and where it differs (engine on `apple-adt`
> only, extra engine methods, reads and saves under the lock), is in
> `../architecture/claude-accounts.md` and
> `2026-12-07-claude-account-manager-decisions.md`.

## Goal

adhsdk holds everything a caller needs to manage saved Claude accounts from a
process with no UI, plus the lock that makes two such processes safe together.
After this phase, Stenographer (phase 2) and `claude-accounts` (phase 3) are
thin callers of the same code.

## What exists today

- `macOS/Features/ClaudeAccounts/` in `AgenticDeveloperHubSDKMacOS` holds the
  keychain code (`ClaudeKeychain`, `ClaudeSavedAccount` /
  `ClaudeAccountKeychainStore`, `ClaudeCodeKeychainItem`, `ClaudeCredentialBlob`,
  `ClaudeLoginIdentity`, `ClaudeAccountRecord`, `ClaudeAccountsConfiguration`,
  `ClaudeAuthCLI`, `ClaudeSetupTokenMinter`) next to the UI pieces
  (`ClaudeAuthStore`, `ClaudeAuthPrompts`, `ClaudeAuthTerminal`). The keychain
  files import only Foundation, `os`, `Security` and Core. The target as a whole
  links AppKit.
- `ClaudeAuthStore` (`@MainActor`, AppKit, Combine) holds the logic: what save,
  save-login, switch and forget do to the saved records, and how a renewal's
  outcome is mapped.
- Stenographer's `stenographer-cli/Sources/Claude/` holds `steno claude`
  (`ClaudeCommand`/`ClaudeCommandRun`), its presentation, terminal pinning,
  shell-init and the `ClaudeAccountsTransport` protocol. They are written against
  DaemonKit's `CLICommand`/`CLIContext` and `StenoDaemonError`.
- Stenographer's app answers relayed operations in
  `ClaudeAccountCustodian.perform(_:store:)`. The daemon answers `usage` and
  `token` from its cache in `ClaudeAccountService`.

## Design

### 1. The engine target: `AgenticDeveloperHubSDKClaudeAccounts` (1.1)

- A new framework target. Its sources are
  `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/`, and it depends only on
  `AgenticDeveloperHubSDKCore`. The lowest tier that can hold it is a new abstractr
  tier, `apple-claudeaccounts`, which depends on `apple-core` and `apple-adt`.
  `apple-macos` and `apple-tests` add it to their `depends_on`.
- `git mv` from `macOS/Features/ClaudeAccounts/` into it (history kept):
  - `ClaudeKeychain`, `ClaudeSavedAccount`, `ClaudeAccountsConfiguration`,
    `ClaudeCodeKeychainItem`, `ClaudeCredentialBlob`, `ClaudeLoginIdentity`,
    `ClaudeAccountRecord`, `ClaudeAuthCLI`, `ClaudeSetupTokenMinter`.
  - `ClaudeLoginRenewal`, split out of `ClaudeAuthStoreDelegate.swift`.
  - `ClaudeAuthStoreError`, split out of `ClaudeAuthStore.swift`.
- New files in it:
  - `ClaudeAccountEngine.swift`
  - `ClaudeAccountVault.swift`: the vault and live-login protocols and their live
    implementations.
  - `ClaudeCredentialLock.swift`
  - `ClaudeAccountEngineError.swift`
- `AgenticDeveloperHubSDKMacOS` depends on the new target and re-exports it from
  `macOS/Features/ClaudeAccounts/ClaudeAccountsReExports.swift`
  (`@_exported import AgenticDeveloperHubSDKClaudeAccounts`). Its existing users
  (`PartnerController`, Stenographer) compile unchanged against the macOS
  module. The re-export lives in the macOS target, which is not the engine's
  source directory, so it does not trip the import grep.
- `ClaudeAuthStore` keeps its observable/UI role (listing, busy state, Combine
  `changes`, the watcher, the snapshot, logout, minting, the login terminal) and
  holds an `engine: ClaudeAccountEngine`:
  - `reload()` reads `engine.listing()`.
  - `revealToken` reads `engine.revealToken(itemKey:)`.
  - `saveLongLivedToken` calls `engine.saveToken(name:token:)`.
  - `saveCurrentLogin` calls `engine.saveLogin()`.
  - `forget` calls `engine.forget(itemKey:)`.
  - `switchTo` keeps its busy refusal and `host.holdingCredentialRounds`, then
    calls `engine.switchTo(account:renew:)`. Renewal stays the host's: the
    engine is handed a closure that calls `host.renewLogin`.
  - No `SecItem` call, and no `ClaudeAccountKeychainStore` call, remains in the
    store.

### 2. The engine API

```swift
public struct ClaudeAccountEngine: Sendable {
    public init(vault: any ClaudeAccountVault = ClaudeKeychainVault(),
                liveLogin: any ClaudeLiveLogin = ClaudeMachineLogin(),
                refresher: any ClaudeCredentialRefresher = ClaudeOAuthRefresher(),
                lock: any ClaudeCredentialLocking = ClaudeCredentialLock(),
                lockTimeout: Duration = .seconds(30),
                now: @escaping @Sendable () -> Date = Date.init)
    func listing() async throws -> ClaudeAccountListing
    func revealToken(itemKey:) async throws -> String?
    func saveToken(name:token:) async throws -> ClaudeSavedAccount
    func saveLogin() async throws -> ClaudeSavedAccount
    func forget(itemKey:) async throws
    func switchTo(account:renew:) async throws -> ClaudeSwitchOutcome   // under the lock
    func refresh(itemKey:ensuringLifetime:) async throws -> ClaudeSavedAccount  // under the lock
    func token(itemKey:minimumLifetime:) async -> ClaudeTokenAnswer
}
```

- `ClaudeAccountVault` (`all`, `save`, `delete`) is the keychain seam. Its live
  implementation, `ClaudeKeychainVault`, forwards to `ClaudeAccountKeychainStore`.
  Tests use an in-memory fake that can be told to fail.
- `ClaudeLiveLogin` (`identity`, `credential`, `accountBlock`, `switchLogin`) is
  the machine-wide login seam. Its live implementation, `ClaudeMachineLogin`,
  forwards to `ClaudeLoginIdentity` and `ClaudeAccountKeychainStore`.
- `ClaudeCredentialRefresher` is the network seam. Its live implementation is
  Core's `ClaudeTokenRefresher.refresh`.
- `switchTo`'s `renew` is
  `(@Sendable (ClaudeOAuthCredential) async -> ClaudeLoginRenewal)?`. With `nil`
  (the in-process case) the engine renews itself through its refresher, and only
  when the access token is not usable by `ClaudeTokenRefresher.isAccessTokenUsable`.
  The outcome mapping (unreached, lost, refreshed, spent, failed) is moved from
  `ClaudeAuthStore.renewed` unchanged.
- `token` answers `.token(String)`, `.machineLogin` (a saved login that is the
  machine-wide login: never handed out, its refresh token never spent) or
  `.unavailable`. It refreshes under the lock when the token has less than
  `minimumLifetime` left.
- `Located` gains a public memberwise init so fakes can build listings.

### 3. The cross-process lock (1.2, 1.3)

- `ClaudeCredentialLock(url:)` is `flock(2)` on
  `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock`.
  The menu-bar app, stenographerd, `steno` and `claude-accounts` all run as the
  user, unsandboxed, so all of them can reach it. It is named for the shared
  account store, not for Stenographer, because `claude-accounts` runs without
  Stenographer.
- `withLock(timeout:_:)`:
  1. Creates the directory (`createDirectory(withIntermediateDirectories:)`).
  2. Opens the file with `O_RDWR | O_CREAT | O_CLOEXEC`, mode 0600.
  3. Polls `flock(LOCK_EX | LOCK_NB)` every 25 ms until it succeeds or the
     deadline passes.
  4. Runs the body, then `LOCK_UN` and `close` in a `defer`, so a throwing body
     still releases.
- The kernel frees an flock when its holder dies, so a crashed holder never
  wedges the lock.
- Errors name the lock's path:
  - `.timedOut(path:waited:)`: "Timed out after Ns waiting for the Claude
    accounts lock at <path> — another process is changing saved accounts."
  - `.unavailable(path:reason:)`: "Couldn't open the Claude accounts lock at
    <path>: <strerror>."
  A waiter past its deadline throws: it never runs the body.
- Re-entrant within one task tree. A `@TaskLocal` set of held paths lets a
  nested `withLock` on the same path run its body directly, so the engine can
  call `refresh` from inside `switchTo` without deadlocking.
- flock locks belong to the open file description, so two engines in one
  process also serialize.
- `ClaudeCredentialLocking` is the protocol the engine takes. Engine tests use a
  recording lock to prove ordering (acquire, read, refresh, write, release). The
  lock's own tests use the real lock against child processes (`/usr/bin/python3`
  running `fcntl.flock` on the same file).
- Refresh under the lock:
  1. Re-read the item through the vault. A value read before the lock is never
     trusted.
  2. If the item is gone, throw `ClaudeAccountEngineError.noSuchItem` and make no
     refresher call.
  3. A setup token is returned as is.
  4. A login whose access token has at least `ensuringLifetime` seconds left
     (`expiry - now >= lifetime`, the daemon's `fresh` rule; an unknown expiry
     counts as fresh) is returned with no refresher call.
  5. Otherwise call the refresher. A throw leaves the saved record unchanged and
     propagates. Success is saved through the vault before the lock is released.

### 4. The command library: `AgenticDeveloperHubSDKClaudeAccountsCLI` (1.4, 1.5)

- A new framework target: `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI/`,
  depending on the engine and Core. The abstractr tier is `apple-claudeaccountscli`,
  which depends on `apple-claudeaccounts`, `apple-core` and `apple-adt`.
- Ported from Stenographer `28c87fc`, with wording kept byte for byte:
  - `ClaudeCommand.swift`
  - `ClaudeAccountsPresentation.swift`
  - `ClaudeTerminal.swift`
  - `ClaudeShellInit.swift`
  - `ClaudeAccountsTransport.swift` (the protocol)
  - `ClaudeCLIOutput.swift` (`padRight`, `formatDuration`, `printJSONData`)
- `ClaudeAccountsTransportError` replaces `StenoDaemonError`:
  - `.unreachable(reason, service:)` reads "cannot reach <service>: <reason>".
    Stenographer passes "the Stenographer daemon", so today's text is unchanged.
  - `.refused(reason)` reads as the reason.
- `ClaudeCommandProgram` carries everything that used to be a `steno` literal.
  There is no `steno` literal in the library. The `steno claude` value is built
  by the caller: Stenographer in phase 2, the tests now.
  - `name` ("steno claude" / "claude-accounts")
  - `shellFunction` ("steno" / "claude-accounts")
  - `commandWords` (`["claude"]` / `[]`)
  - `shellInitVariable` ("STENO_SHELL_INIT")
  - `clearedVariable` ("STENO_CLAUDE_CLEARED")
  - `appName` (`"Stenographer"` / `nil`: what launches for relayed work and what
    the doctor checks; `nil` means in-process, no daemon or app lines)
- Entry point:

  ```swift
  ClaudeCommandRun.run(arguments: [String], program: ClaudeCommandProgram,
                       transport: any ClaudeAccountsTransport,
                       terminal: any ClaudeTerminal,
                       stdout: ClaudeOutput, stderr: ClaudeOutput,
                       now: Date, loopInterval: Duration) async -> Int32
  ```

  It returns an exit code and never calls `exit`. `ClaudeOutput` wraps a
  `@Sendable (String) -> Void`.
- The named-instance refusal sentence moves to Core as
  `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)`, since it is
  wire wording both ends compare on. Its test moves with it.

### 5. The in-process transport (1.6)

`ClaudeInProcessTransport(engine:)` answers every `ClaudeAccountOperation` from
the engine, with the custodian's wording:

| Operation | Answer |
|---|---|
| `saved` | `saved: [summary]`, built field for field the way `ClaudeAccountCustodian.summary` builds it. A vault error is a refusal with its description. |
| `switch` | No name: "No account named." Success: "Claude Code is now logged in as <name>." Already current: the same success. Failure: the error's description. |
| `save_token` | No name or empty token: "Saving a token needs an account name and a token." Success: "Saved a setup token for <name>." |
| `save_login` | Success: "Saved the machine-wide login (<email>)." No login: `ClaudeCredentialBlobError.noLogin`'s description. |
| `forget` | No name: "No account named." None matching: "<name> is already forgotten." Both kinds, no kind given: "<name> has both a login and a setup token saved — say which: --login or --token." Success: "Forgot <itemKey>." |
| `token` | The daemon's wording. No itemKey: "No saved credential named." Machine-wide login: today's sentence, with the program name in place of `steno claude`. Unknown item, or the refresh failed: "<itemKey> has no token with N minutes of life left, and refreshing it failed — see `<program> usage` for its state." |
| `usage` | `accounts: ClaudeAccountsDTO`. Token states come from the saved records: a setup token or no expiry is `unknown`; past expiry is `expired`; otherwise `usable`, with `secondsRemaining`. `quotas: []` and `measuredAt: nil`, because quota readings need the daemon's probe. `custodianConnected: true`, `callerTrust: "in-process"`. |
| `refresh` | Refreshes the item under the lock. "Refreshed <itemKey>." |
| an undecodable request (`send(encoded:)`) | "The request didn't decode — is the caller older or newer than this library?" |

### 6. Tests (1.2, 1.3, 1.5, 1.6, 1.7)

- One bundle, `AgenticDeveloperHubSDKClaudeAccountsTests`, at
  `Tests/AgenticDeveloperHubSDKClaudeAccountsTests/` with `Engine/`, `Lock/`,
  `CLI/` and `Support/` (fakes). Its scheme is
  `AgenticDeveloperHubSDKClaudeAccounts`, and the bundle is added to both
  aggregates.
- The four macOS tests of the moved files move with them.
- `CLI/ClaudeCommandTests.swift` is Stenographer's file at `28c87fc`, with only
  type and program-name changes. The harness calls the plain entry point;
  `FakeTransport` returns `ClaudeAccountsTransportError`; the program is the
  test-defined `steno claude` value.
- Tests are written in this phase and run in phase 4.

### 7. The keychain proof (1.8)

The proof is a tiny Swift CLI pair, a writer and a reader built from different
sources. They are kept beside this doc in
`docs/planning/claude-account-manager-keychain-proof/` and are not shipped.
Each binary is built with `swiftc` outside any bundle and signed with
`codesign` as `Apple Development: … (K2NA732JAX)`. The entitlements are
`keychain-access-groups`, `com.apple.application-identifier` and
`com.apple.developer.team-identifier`. The proof tries:

- no provisioning profile;
- an embedded Info.plist (`-sectcreate __TEXT __info_plist`);
- the team profile embedded where `codesign` allows;
- the unsigned and ad-hoc control case.

The scratch service is `claude-accounts-keychain-proof`. The item is deleted at
the end, and also when the read fails. Commands and output go into notes.md.

### 8. Recipes (1.9)

`cookr adopt` adds two roots:

- `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts`, apple, logic, group
  `foundation/claude-accounts`.
- `packages/apple/AgenticDeveloperHubSDK/ClaudeAccountsCLI`, same platform, kind
  and group.

Recipes are written before the code:

- `claude-account-engine` claims `ClaudeAccounts/`.
- `claude-credential-lock` claims `ClaudeAccounts/ClaudeCredentialLock.swift`.
- `claude-accounts-command` claims `ClaudeAccountsCLI/`.

The Core DTO recipe is bumped where `ClaudeAccountRequestDTOs.swift` changes.
Then `cookr check --branch` and validation.

## Risks and phase 2 notes

- **Deadlock risk.** The app's switch holds the lock, then asks the host to
  renew. If the daemon's renewal also takes the lock, it waits on the app.
  Phase 2 must renew inside the holder (re-entrant) or have the daemon renew
  without the lock while the app holds it for that call.
- Stenographer's project must embed the two new frameworks in phase 2.
- `ClaudeCommandTests` is not deleted from Stenographer in this phase (1.7.2 is
  phase 2's deletion; Stenographer is read only now).

## Cases

Every case from the phase 1 `Cases:` note, and what covers it. Paths are under
`packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/`
unless they start with `docs/` or name a command.

| Case | Covered by |
|---|---|
| 1.1.1 | `Engine/ClaudeAccountsSourceRulesTests.testEngineIsAnAdhsdkFrameworkTarget` (reads project.yml) |
| 1.1.2 | `Engine/ClaudeAccountsSourceRulesTests.testEngineSourcesImportNoUIFramework` (AppKit) |
| 1.1.3 | same test (SwiftUI) |
| 1.1.4 | same test (Combine) |
| 1.1.5 | `Engine/ClaudeAccountsSourceRulesTests.testEverySourceDirectoryOfTheEngineIsScanned` |
| 1.1.6 | `Engine/ClaudeAccountsSourceRulesTests.testIndentedAndAttributedImportsCount` |
| 1.1.7 | `Engine/ClaudeAccountEngineTests.testVaultReadWriteDelete` |
| 1.1.8 | `Engine/ClaudeAccountEngineTests.testListingNoneOneSeveral` |
| 1.1.9 | `Engine/ClaudeAccountEngineTests.testSaveTokenStoresALongLivedRecord` |
| 1.1.10 | `Engine/ClaudeAccountEngineTests.testSaveLoginStoresTheMachineLogin` |
| 1.1.11 | `Engine/ClaudeAccountEngineTests.testSwitchInstallsTheSavedLogin` |
| 1.1.12 | `Engine/ClaudeAccountEngineTests.testForgetDeletesTheItem` |
| 1.1.13 | `Engine/ClaudeAccountEngineTests.testTokenHandsOutASavedToken` |
| 1.1.14 | `Engine/ClaudeAccountsSourceRulesTests.testAuthStoreHasNoSecItemCall` |
| 1.1.15 | `Engine/ClaudeAccountsSourceRulesTests.testAuthStoreMutationsCallTheEngine` (save) |
| 1.1.16 | same test (save-login) |
| 1.1.17 | same test (switch) |
| 1.1.18 | same test (forget) |
| 1.1.19 | same test (`reload` reads `engine.listing`) |
| 1.1.20 | `Engine/ClaudeAccountsSourceRulesTests.testAuthStoreHasNoKeychainStoreCall` |
| 1.1.21 | `xcodebuild … -scheme AgenticDeveloperHubSDKClaudeAccounts build` (headless, the engine links no AppKit) plus `Engine/ClaudeAccountsSourceRulesTests.testEngineTargetDependsOnlyOnCore` |
| 1.2.1 | `Lock/ClaudeCredentialLockTests.testFreeLockIsTakenAtOnce`, `Engine/ClaudeAccountEngineLockingTests.testSwitchTakesTheLock` |
| 1.2.2 | `Engine/ClaudeAccountEngineLockingTests.testRefreshTakesTheLock` |
| 1.2.3 | `Engine/ClaudeAccountEngineLockingTests.testSwitchHoldsTheLockAcrossReadRenewWrite` |
| 1.2.4 | `Engine/ClaudeAccountEngineLockingTests.testRefreshHoldsTheLockAcrossReadRefreshWrite` |
| 1.2.5 | `Lock/ClaudeCredentialLockTests.testChildProcessHolderBlocksThisProcess`, `testThisProcessBlocksAChildProcess` |
| 1.2.6 | same tests (proceeds after release) |
| 1.2.7 | `Lock/ClaudeCredentialLockTests.testWaiterWorkFollowsHolderWrite` |
| 1.2.8 | `Lock/ClaudeCredentialLockTests.testDeadlinePassedThrowsTimedOut` |
| 1.2.9 | same test (message contains the path) |
| 1.2.10 | `Lock/ClaudeCredentialLockTests.testTimedOutWaiterNeverRunsItsBody`, `Engine/ClaudeAccountEngineLockingTests.testTimedOutRefreshReportsTheLockError` |
| 1.2.11 | `Engine/ClaudeAccountEngineLockingTests.testTimedOutSwitchWritesNothing` |
| 1.2.12 | `Lock/ClaudeCredentialLockTests.testKilledHolderFreesTheLock` |
| 1.2.13 | `Engine/ClaudeAccountEngineLockingTests.testSwitchTakesTheLock`, and the code: `ClaudeAccountEngine.switchTo` calls `lock.withLock` |
| 1.2.14 | `Engine/ClaudeAccountEngineLockingTests.testRefreshTakesTheLock`, and the code: `ClaudeAccountEngine.refresh` calls `lock.withLock` |
| 1.2.15 | `Lock/ClaudeCredentialLockTests.testThrowingBodyStillReleases`, `Engine/ClaudeAccountEngineLockingTests.testFailedSwitchReleasesTheLock` |
| 1.2.16 | `Lock/ClaudeCredentialLockTests.testSeveralChildWaitersEachProceedInTurn` |
| 1.2.17 | `Lock/ClaudeCredentialLockTests.testNestedWithLockIsReentrant` |
| 1.2.18 | `Lock/ClaudeCredentialLockTests.testMissingDirectoryIsCreated` |
| 1.2.19 | `Lock/ClaudeCredentialLockTests.testUnopenableLockThrowsUnavailableNamingIt` |
| 1.2.20 | the lock tests' location: `Lock/ClaudeCredentialLockTests.swift` in adhsdk |
| 1.3.1 | `Engine/ClaudeAccountEngineRefreshTests.testLoneRefreshCallsTheRefresherOnce` |
| 1.3.2 | `Engine/ClaudeAccountEngineRefreshTests.testRenewedMeanwhilePastLifetimeSkipsTheNetwork` |
| 1.3.3 | `Engine/ClaudeAccountEngineRefreshTests.testRenewedMeanwhileShortOfLifetimeStillRefreshes` |
| 1.3.4 | `Engine/ClaudeAccountEngineRefreshTests.testExpiryExactlyAtTheBoundaryIsFresh` |
| 1.3.5 | `Engine/ClaudeAccountEngineRefreshTests.testTwoSequentialRefreshesOfOneItemMakeOneCall` |
| 1.3.6 | `Engine/ClaudeAccountEngineRefreshTests.testTwoItemsMakeTwoCalls` |
| 1.3.7 | `Engine/ClaudeAccountEngineRefreshTests.testReReadHappensAfterTheLockIsTaken` |
| 1.3.8 | `Engine/ClaudeAccountEngineRefreshTests.testItemGoneThrowsWithNoRefresherCall` |
| 1.3.9 | `Engine/ClaudeAccountEngineRefreshTests.testRefresherFailureLeavesTheRecordUnchanged` |
| 1.3.10 | `Engine/ClaudeAccountEngineRefreshTests.testRenewedCredentialIsWrittenBeforeRelease` |
| 1.3.11 | `Engine/ClaudeAccountEngineRefreshTests.testSecondRequestReturnsTheFirstOnesWrite` |
| 1.4.1 | `CLI/ClaudeCommandLibraryRulesTests.testCommandRunLivesInTheLibrary` (adhsdk side; Stenographer's copy is deleted in phase 2) |
| 1.4.2 | `CLI/ClaudeCommandLibraryRulesTests.testLibraryHoldsEveryPortedPiece` (presentation) |
| 1.4.3 | same test (terminal) |
| 1.4.4 | same test (shell-init) |
| 1.4.5 | same test (transport protocol) |
| 1.4.6 | `CLI/ClaudeCommandProgramNameTests.testEntryPointTakesEverythingFromTheCaller` |
| 1.4.7 | same test |
| 1.4.8 | same test |
| 1.4.9 | same test |
| 1.4.10 | same test |
| 1.4.11 | same test (returns `Int32`) |
| 1.4.12 | `CLI/ClaudeCommandLibraryRulesTests.testLibraryNamesNoDaemonKitOrStenographerType` |
| 1.4.13 | same test |
| 1.4.14 | same test |
| 1.4.15 | same test |
| 1.4.16 | `CLI/ClaudeCommandLibraryRulesTests.testLibraryTargetDependsOnNoDaemonKitOrStenographerTarget` |
| 1.4.17 | `CLI/ClaudeCommandLibraryRulesTests.testNoStenoLiteralInLibrarySource` |
| 1.4.18 | `CLI/ClaudeCommandProgramNameTests.testTransportErrorIsNonzeroWithAMessage` |
| 1.5.1 | `CLI/ClaudeCommandProgramNameTests.testStenoHelpIsTodaysHelp` |
| 1.5.2 | `CLI/ClaudeCommandProgramNameTests.testClaudeAccountsHelpSaysNoSteno` |
| 1.5.3 | same test |
| 1.5.4 | `CLI/ClaudeCommandProgramNameTests.testSubcommandUsageWithEachName` (steno) |
| 1.5.5 | same test (claude-accounts) |
| 1.5.6 | `CLI/ClaudeCommandProgramNameTests.testUnknownOptionWithEachName` |
| 1.5.7 | same test |
| 1.5.8 | `CLI/ClaudeCommandProgramNameTests.testMissingArgumentWithEachName` |
| 1.5.9 | `CLI/ClaudeCommandProgramNameTests.testNoArgumentsWithEachName` |
| 1.5.10 | `CLI/ClaudeCommandProgramNameTests.testStenoShellInitIsTodays` |
| 1.5.11 | `CLI/ClaudeCommandProgramNameTests.testClaudeAccountsShellInitSaysNoSteno` |
| 1.5.12 | same test |
| 1.5.13 | 1.5.1 and 1.5.2 |
| 1.5.14 | 1.5.10 and 1.5.11 |
| 1.6.1 | `CLI/ClaudeInProcessTransportTests` as a whole: no daemon or app is started; the engine has fakes only |
| 1.6.2 | `testSavedWithNone` |
| 1.6.3 | `testSavedWithOne` |
| 1.6.4 | `testSavedWithSeveralMixedKinds` |
| 1.6.5 | `testSavedFieldsMatchTheCustodian` |
| 1.6.6 | `testSwitchToASavedLogin` |
| 1.6.7 | `testSwitchToAnUnsavedAccountIsRefused` |
| 1.6.8 | `testSwitchToTheActiveAccountIsANoOpSuccess` |
| 1.6.9 | `testSwitchFieldsMatchTheCustodian` |
| 1.6.10 | `testSaveTokenNew` |
| 1.6.11 | `testSaveTokenReplaces` |
| 1.6.12 | `testSaveTokenEmptyIsRefused` |
| 1.6.13 | `testSaveTokenFieldsMatchTheCustodian` |
| 1.6.14 | `testSaveLoginWithALogin` |
| 1.6.15 | `testSaveLoginWithNoLoginIsRefused` |
| 1.6.16 | `testSaveLoginReplaces` |
| 1.6.17 | `testSaveLoginFieldsMatchTheCustodian` |
| 1.6.18 | `testForgetLoginOnly` |
| 1.6.19 | `testForgetTokenOnly` |
| 1.6.20 | `testForgetBothWithNoKindIsRefused` |
| 1.6.21 | `testForgetBothWithKindLogin` |
| 1.6.22 | `testForgetBothWithKindToken` |
| 1.6.23 | `testForgetAlreadyForgotten` |
| 1.6.24 | `testForgetKindTheAccountLacks` ("is already forgotten", as the custodian answers) |
| 1.6.25 | `testForgetFieldsMatchTheCustodian` |
| 1.6.26 | `testTokenValid` |
| 1.6.27 | `testTokenNeedingRefreshGoesThroughTheLock` |
| 1.6.28 | `testTokenUnsavedIsRefused` |
| 1.6.29 | `testTokenFieldsMatchTheDaemon` |
| 1.6.30 | `testUsageForASavedAccount` |
| 1.6.31 | `testUsageForAnUnsavedAccountThroughTheCommand` (the command's own refusal, as today) |
| 1.6.32 | `testUsageWhenTheVaultFailsIsRefused` |
| 1.6.33 | `testUsageFieldsMatchTheDaemon` |
| 1.6.34 | `testKeychainFailureIsARefusalNotACrash` |
| 1.6.35 | the per-operation tests above (saved, switch, save_token, save_login, forget, token, usage, refresh) |
| 1.6.36 | `testUndecodableOperationIsADefinedRefusal` |
| 1.7.1 | `CLI/ClaudeCommandTests.swift` |
| 1.7.2 | phase 2 deletes Stenographer's copy (Stenographer is not edited in phase 1) |
| 1.7.3 | `CLI/ClaudeCommandTests.swift`, every test function of `28c87fc` present (diff) |
| 1.7.4 | same file, no `XCTSkip`, nothing disabled |
| 1.7.5 | `diff` against `28c87fc`'s file, recorded in notes.md |
| 1.7.6 | same diff |
| 1.7.7 | same diff |
| 1.7.8 | run in phase 4 (no tests run in phase 1) |
| 1.8.1 | notes.md keychain proof entry: the reader's output |
| 1.8.2 | notes.md entry: `kSecUseDataProtectionKeychain` and the access group in the writer |
| 1.8.3 | notes.md entry: writer and reader built from different sources |
| 1.8.4 | notes.md entry: service `claude-accounts-keychain-proof` |
| 1.8.5 | notes.md entry: the delete step's output |
| 1.8.6 | `docs/planning/claude-account-manager-keychain-proof/prove.py` deletes in a `finally` |
| 1.8.7 | notes.md entry: build commands |
| 1.8.8 | notes.md entry: signing commands |
| 1.8.9 | notes.md entry: output |
| 1.8.10 | `python3 docs/planning/claude-account-manager-keychain-proof/prove.py` re-run |
| 1.8.11 | notes.md entry: each refused variant's reason and what it would take |
| 1.8.12 | notes.md entry: the ad-hoc control variant refused |
| 1.9.1 | `cookr check --branch` (claims) |
| 1.9.2 | `cookr check --branch` (bumps) |
| 1.9.3 | `cookr check --branch` exits 0 |
| 1.9.4 | the cookbook-upkeep validation |
| 1.9.5 | `cookr check --branch`: the test directory and project.yml are under no root and need no claim |
| 1.9.6 | `cookr check --branch` before the claims (run while building, recorded in notes.md) |
| 1.9.7 | `cookr check --branch` before the bumps (same) |
