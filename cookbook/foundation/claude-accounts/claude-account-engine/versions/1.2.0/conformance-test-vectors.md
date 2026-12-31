
Tests are named as the design names them, under `packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/`. Existing tests that move with the code (`ClaudeAuthCLITests`, `ClaudeCodeKeychainItemTests`, `ClaudeCredentialPlacementTests`, `ClaudeLiveLoginRecordTests`) keep covering the moved keychain code. The vectors below for the `switch-error-text` and `renewal-*` requirements are traced to the reference `ClaudeAuthStore.renewed`; the design names no test for them, so they are indirect evidence.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| engine-001 | engine-target | Read `project.yml` (`Engine/ClaudeAccountsSourceRulesTests.testEngineIsAnAdhsdkFrameworkTarget`) | A framework target `AgenticDeveloperHubSDKClaudeAccounts` exists with sources `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/` |
| engine-002 | engine-imports-no-ui | Scan the directory for AppKit imports (`testEngineSourcesImportNoUIFramework`) | No match |
| engine-003 | engine-imports-no-ui | Scan for SwiftUI and Combine imports (same test) | No match |
| engine-004 | engine-imports-no-ui | Indented and attributed imports, such as one preceded by an attribute on the same line (`testIndentedAndAttributedImportsCount`) | Counted as imports, so the scan catches them |
| engine-005 | engine-target, engine-imports-no-ui | Every source directory of the target (`testEverySourceDirectoryOfTheEngineIsScanned`) | All are scanned, none skipped |
| engine-006 | engine-depends-on-adt-only | Read the target's dependencies and sources (`testEngineTargetDependsOnlyOnTheFoundationFramework`, `testEngineSourcesImportNoCore`, `testEngineNamesNoBareStenographerIdentifier`) | Only `AgenticDeveloperHubSDK-macOS`; no source imports Core or names the bare identifier; `xcodebuild -scheme AgenticDeveloperHubSDKClaudeAccounts build` links no AppKit and `otool -L` on the built framework lists no `AgenticDeveloperHubSDKCore` |
| engine-007 | vault-seam | Fake vault: save a record, read all, delete it (`ClaudeAccountEngineTests.testVaultReadWriteDelete`) | The record is read back, then gone |
| engine-008 | listing | Fake vault with none, one, several records (`testListingNoneOneSeveral`) | An empty listing, one record, several records |
| engine-009 | save-token | `saveToken(name: "a@x.com", token: "T")` (`testSaveTokenStoresALongLivedRecord`) | A `.longLived` record named `a@x.com` holding `T` is in the vault and returned |
| engine-010 | save-login, save-login-name, save-login-fields | Fake live login with a credential, identity and account block (`testSaveLoginStoresTheMachineLogin`) | An `.oauth` record named for the identity's `displayName` holds the credential, email, uuid and account block |
| engine-011 | switch-under-lock, switch-install | A saved login that is not the live one (`testSwitchInstallsTheSavedLogin`) | `switchLogin` is called with the renewed credential and the saved account block |
| engine-012 | forget | `forget(itemKey:)` on a saved item (`testForgetDeletesTheItem`) | That item is deleted and the other kind under the same name stays |
| engine-013 | token-held | A saved setup token (`testTokenHandsOutASavedToken`) | `token` answers `.token` with the secret |
| engine-014 | auth-store-no-keychain-call | Scan `ClaudeAuthStore.swift` (`ClaudeAccountsSourceRulesTests.testAuthStoreHasNoSecItemCall`) | No `SecItem` call |
| engine-015 | auth-store-no-keychain-call | Scan the same file (`testAuthStoreHasNoKeychainStoreCall`) | No `ClaudeAccountKeychainStore` call |
| engine-016 | auth-store-calls-engine | Scan for the engine calls (`testAuthStoreMutationsCallTheEngine`) | `saveToken`, `saveLogin`, `switchTo`, `forget` and `engine.listing` are each called |
| engine-017 | switch-under-lock, refresh-under-lock, lock-ordering | Recording lock around a switch (`ClaudeAccountEngineLockingTests.testSwitchTakesTheLock`, `testSwitchHoldsTheLockAcrossReadRenewWrite`) | Events in order: acquire, read, renew, write, release |
| engine-018 | refresh-under-lock, lock-ordering | Recording lock around a refresh (`testRefreshTakesTheLock`, `testRefreshHoldsTheLockAcrossReadRefreshWrite`) | Events in order: acquire, read, refresh, write, release |
| engine-019 | lock-timeout-never-runs | Lock that times out, then `switchTo` (`testTimedOutSwitchWritesNothing`) | The lock error is thrown and the vault has no write |
| engine-020 | engine-error-type, lock-timeout-never-runs | Lock that times out, then `refresh` (`testTimedOutRefreshReportsTheLockError`) | The lock error naming the path is thrown, no refresher call |
| engine-021 | lock-release-on-failure | A switch that fails (`testFailedSwitchReleasesTheLock`) | The recording lock shows a release |
| engine-022 | refresh-call | An expired login, one refresh (`ClaudeAccountEngineRefreshTests.testLoneRefreshCallsTheRefresherOnce`) | The refresher is called once and its credential is saved |
| engine-023 | refresh-fresh-skip, refresh-reread | Another process renewed the item before the lock, past the lifetime (`testRenewedMeanwhilePastLifetimeSkipsTheNetwork`) | No refresher call; the renewed record is returned |
| engine-024 | refresh-call | Renewed meanwhile but short of the lifetime (`testRenewedMeanwhileShortOfLifetimeStillRefreshes`) | The refresher is called |
| engine-025 | refresh-fresh-skip | Expiry exactly `now + ensuringLifetime` (`testExpiryExactlyAtTheBoundaryIsFresh`) | No refresher call |
| engine-026 | refresh-fresh-skip, refresh-write-before-release | Two sequential refreshes of one item (`testTwoSequentialRefreshesOfOneItemMakeOneCall`, `testSecondRequestReturnsTheFirstOnesWrite`) | One refresher call; the second returns the first's write |
| engine-027 | refresh-call | Two items (`testTwoItemsMakeTwoCalls`) | Two refresher calls |
| engine-028 | refresh-reread | Vault changes between the call and the lock (`testReReadHappensAfterTheLockIsTaken`) | The value read after acquiring is the one used |
| engine-029 | refresh-item-gone | Item absent from the vault (`testItemGoneThrowsWithNoRefresherCall`) | `ClaudeAccountEngineError.noSuchItem`, zero refresher calls |
| engine-030 | refresh-failure-propagates | Refresher throws (`testRefresherFailureLeavesTheRecordUnchanged`) | The error propagates and the saved record equals the original |
| engine-031 | refresh-write-before-release | Refresher succeeds (`testRenewedCredentialIsWrittenBeforeRelease`) | The vault write precedes the lock release |
| engine-032 | refresh-setup-token | `refresh` on a `.longLived` record | The record is returned with no refresher call (traced to the design's step 3; no test is named) |
| engine-033 | renewal-spent | Renew closure returns `.spent` | `savedLoginSpent(name)` thrown; nothing installed |
| engine-034 | renewal-lost | Renew closure returns `.lost(reason: "timed out")` | `renewalUncertain(name, "timed out")` thrown |
| engine-035 | renewal-failed-untouched, renewal-failed-uncertain | `.failed` with `leftTokenUntouched` true, then false | True installs the saved credential; false throws `renewalUncertain` |
| engine-036 | renewal-refreshed-empty | `.refreshed(nil)` | `renewalUncertain(name, "the renewal came back with no login")` thrown |
| engine-037 | switch-needs-profile, switch-target | A target with no `configAccount`, and a name with only a setup token | `noSavedProfile(name)` and `noSavedLogin(name)`, with no write |
| engine-038 | account-holding-token | A vault with logins `a@x.com`, `b@x.com` and setup token `t@x.com`, asked for `access-b@x.com`, `setup-t@x.com`, a stranger and `""`; a failing vault (through `ClaudeInProcessTransportTests.testOwner*`) | `b@x.com`, `t@x.com`, nil, nil; the failing vault's error propagates; the lock is taken once per lookup |
| engine-039 | live-read-failure-text | A failed read whose output holds a stand-in token, with an empty error stream and with one line on it | "Couldn't read Claude Code's login from the keychain.", and the same with that line; the token is in neither |

