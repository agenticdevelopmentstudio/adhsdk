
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
| engine-040 | mark-stored | Decode a record with no `unattended` key, one with `true`, and ones with `"yes"`, `1` and `null` | False, true, and false for the last three; every record decodes |
| engine-041 | mark-set, mark-in-listing | `setUnattended(true, account: "a@x.com")` on one saved record, then a listing from a second engine over the same vault; then `false` | True returned and `unattended` true; then false |
| engine-042 | mark-set | `setUnattended` to the value the record has, and for a name with no record | False returned with no write; `noSuchAccount` thrown with no write |
| engine-043 | mark-set-only, mark-set | Recording vault, lock and refresher around `setUnattended` | Events acquire, read, write, read, release; every other field equal; no refresher call |
| engine-044 | mark-set-verified | A vault that drops the key when it stores | `markNotStored` thrown |
| engine-045 | mark-set, engine-error-type | A lock that times out; a vault whose write fails | The lock's error, the vault's error; the record unchanged |
| engine-046 | mark-new-record | `saveLogin` and `saveToken` with no record there; `forget` a marked record and save the name again | `unattended` false each time |
| engine-047 | mark-kept | A marked login through `refresh`, a switch to it, a switch away from it and a sync with the live login | `unattended` still true after each |
| engine-048 | mark-not-from-outside | A file-keychain item, a bare-name item and an item with both credentials, each with `"unattended": true`, through the function that prepares each for the protected keychain | Every resulting record has `unattended` false and is otherwise the same |
| engine-049 | switch-requires-mark, switch-target | A login that is not marked: `switchTo(account:)`, then with `requiringMark: true`; the live login with `requiringMark: true` | Switched; `notMarked(name)` with no refresher call and no write; `.alreadyCurrent` |
| engine-050 | token-requires-mark | An expired login that is not marked, `requiringMark: true`; the machine-wide login, not marked | `.notMarked` with no refresher call; `.machineLogin` |
| engine-051 | switch-renew-nil | `switchTo` with `renew` nil and an access token with hours left | One refresher call, and the renewed pair is installed |
| engine-052 | save-login-reporting | `saveLoginReporting` with no record, with a setup token only, and with the login saved | `wasSaved` false, false, true |
| engine-053 | mark-scope, mark-set | `setUnattended(true, account:)` and then `false` for an account with a login and a setup token, beside another account | Both of its records are marked, then neither; the other account's record is never written |
| engine-054 | mark-scope, mark-new-record | `saveToken` under a name whose login is marked; `saveLogin` under a name whose setup token is marked | The new record is unmarked and the old one keeps its mark |
| engine-055 | mark-scope, switch-requires-mark, token-requires-mark | An account with both records, only the setup token marked, then only the login | The switch is refused and the setup token handed out; then the switch goes ahead and the setup token is refused |
| engine-056 | mark-credential-change | `saveToken` over a marked setup token, with the same token and with another | The mark is kept, then cleared |
| engine-057 | mark-credential-change | `saveLogin` over a marked login whose uuid is `u-1`, with the live login's uuid `u-1`, `u-2` and empty; over a marked login with no uuid | Kept; refused with the record unchanged for `u-2`; cleared for the rest |
| engine-058 | mark-older-build | A marked record encoded by a type without the field, then decoded | `unattended` false |
| engine-059 | mark-set | `setUnattended` for an account with both records where the second write fails; the same call again | The vault's error with the first record written; then both hold the value |
| engine-060 | machine-login-match | An empty identity, or a file that cannot be read, with a live item holding the record's refresh token; its access token alone; another login's; none; and one that cannot be read | `.sameToken`, `.sameToken`, `.unknown`, `.notCurrent`, `.unknown` |
| engine-061 | machine-login-match | The file names another account: a live item holding the record's token; another's; one that cannot be read, for a record that names its account and for one that names none | `.sameToken`, `.notCurrent`, `.unknown`, `.unknown` |
| engine-062 | machine-login-one-answer, machine-login-unknown | An expired saved login that is `.sameToken` and one that is `.unknown`, through `refresh`, `token` and `switchTo` | `machineLogin`, `.machineLogin` and a switch that renews nothing; `currentLoginUnknown` from all three. No refresher call and no vault write |
| engine-063 | machine-login-match, token-held | A setup token, and a saved login on a Mac with no Claude Code login, while the file names no account | Both are handed out; the expired login is refreshed |
| engine-064 | live-profile | A file that is missing, names no account, holds half a document for good, and holds half a document until just after the first read | Empty; empty; `unreadable`; the account it then names |
| engine-065 | save-login-name | `saveLogin` with a file that cannot be read, and with one that names no account | The error and no write; a record under the macOS user name |
| engine-066 | vault-contents, listing-says-partial | Each location refused in turn, a location with no entitlement, and a login left in the file-based keychain with and without a protected copy | The other location's records beside the failure; no failure; the failure, then none |
| engine-067 | complete-read-to-conclude | A vault whose read is partial, through `saveToken`, `saveLogin`, `setUnattended` and `switchTo`, and `refresh`, `token` and `revealToken` for a record that was read and one that was not | The vault's failure and no write; the record that was read is used, the other gives the failure, which `token` answers as `.unavailable` |
| engine-068 | vault-partial-moves-nothing | A login of the live account in iCloud Keychain while this Mac's logins could not be read | It is not moved and not listed |
| engine-069 | cli-timeout-text | A program given a stand-in secret as an argument and stopped at its time limit | The error names the program and does not hold the secret |
| engine-070 | token-reporting | `tokenReporting` for a login that must be refreshed, with a vault whose save throws and with one that saves; then for a login with enough life, a setup token and an unknown item | The fresh token both times, `isUnstored` true only for the save that threw; false for the rest, whose answers are those of `token` |
| engine-071 | outranking-list, child-environment | A parent environment with the pin, every listed name, `LANG` and `ANTHROPIC_BASE_URL` | The pin and every listed name are gone; the other two are kept |
| engine-072 | login-window-environment | The login window's script run by `/bin/sh` with the pin and every listed name set, its command printing the environment | None of them is there; an unrelated variable still is |
| engine-073 | listing-login-unread | `listing()` and `completeListing()` with a live login whose profile cannot be read, then with one that names nobody | Every account, none current, and `currentLoginFailure` set with `readFailure` nil, from both; then `currentLoginFailure` nil |
| engine-074 | login-claim-settle, login-claim-expected, sync-live-login, switch-doubt | The file names A and the item holds B's new login, with B not saved, saved with an earlier token and saved with that token; the file turns to B during the wait. A sync, and a switch to C | No write, no refresher call, item and records as they were; the switch throws `changing` |
| engine-075 | login-claim-settle, save-login-claim | The same with a save; and the other order, the file already B while the item still holds A's login, saved or not | B's login is saved under B; A's record is untouched |
| engine-076 | login-claim-owner, switch-doubt, switch-same-token, save-login-claim | After a crash between the writes of a switch from A to B: a sync, a save, a switch to B and a switch to C | Nothing; `anotherAccounts(holder: B, named: A)`; the name put right with no renewal; switched, with A's and B's saved logins intact |
| engine-077 | sync-live-login, login-claim-newer | A saved login that is newer, with other tokens and with the same refresh token | Neither side written; written into the item with its other keys kept |
| engine-078 | sync-live-login | Claude Code refreshed its own login; an equal pair | Filed after one wait, the mark kept; no wait and no second read |
| engine-079 | login-claim-complete, complete-read-to-conclude | A partial read, through a sync, a switch and a save | Nil; the vault's failure from the other two; no write |
| engine-080 | switch-claims-first | The outgoing login is refreshed, and another account logs in, while the target is renewed | Filed, then switched; `changing` with the new login left in place and the renewed target saved |
| engine-081 | switch-doubt, save-login-claim | A live login older than the saved one with other tokens; nobody named, with another login under the user name | `savedCopyNewer` from a switch and a save; `nobodyNamed` |
| engine-082 | login-claim-settle | A login that changes at every look | `changing` after two waits, no write |
| engine-083 | machine-login-unknown | A switch while the live item cannot be read | `currentLoginUnknown`, no refresher call |
| engine-084 | login-claim-owner, unnamed-copy-dropped | A login saved and marked while nobody was named, then saved again once the file names A | One record, A's, unmarked |
| engine-085 | unnamed-copy-dropped | The same with a failed save, with another login in the record, by a sync, by a switch, and with A never saved | Kept; kept; dropped; dropped; kept |
| engine-086 | switch-noop-current | The file names A while the item holds B's saved login: a switch to A, marked or not, with and without a profile | A installed after one renewal, B's record intact; `notMarked`; `noSavedProfile` |
| engine-087 | switch-noop-current | A switch to the named account whose token is the saved one, was refreshed since, is changing, and cannot be read | `.alreadyCurrent` with no wait; after one wait; `changing`; `currentLoginUnknown` |
| engine-088 | save-login-claim, mark-credential-change | A save over a login of the same name with another known uuid, then again after `forget` | `savedForAnotherAccount`, nothing written; saved unmarked |
| engine-089 | auth-store-autosave-retry | Autosaves refused for an hour, then allowed; autosave switched off; a save the person asked for (`ClaudeAuthStoreAutosaveTests`) | Fewer than 20 tries with no change sent, then saved; not retried for the rest |
| engine-090 | auth-store-autosave-retry | The vault can't be read, from the first save or during the retries, and then can | Retried, the new reason shown with one change, then saved |
| engine-091 | auth-store-autosave-retry | A logout by the store, one that fails, and one in a terminal, noticed or not | Ended with no error; still retried; ended with no error |
| engine-092 | auth-store-no-retry-at-launch, auth-store-autosave-retry | A login not saved at launch; one saved another way during the retries and then forgotten | Not saved |
| engine-093 | switch-holds-owner | The file names A and the item holds B's saved login: a switch to A and to C, with B's login refreshed during the renewal and during the install's wait | `anothersLoginMoved(holder: B, named: A)`; B's new login still in the item, A's record without it, the renewal stored |
| engine-094 | sync-live-login, unnamed-copy-dropped | A sync with an unnamed copy of the live login, the saved pair equal and older; the same key in the other keychain | The deleted record is named and left out of `applied(to:)`; the other stays |
| engine-095 | sync-live-login | `applied(to:)` over an item under a bare name that holds a login and a setup token | Only the login is replaced |
| engine-096 | save-login-claim, auth-store-autosave-retry | An autosave refused because B's record holds the login, then B's login refreshed between retries, more than two minutes after the change of login or with none, and with and without another failure in between; then a new login and a save the person asks for | `anothersLoginMoved`, shown once, for as long as it is retried, and nothing saved under A; saved |
| engine-097 | auth-store-retry-end, auth-store-login-state | The login check fails from the start or during the retries | Retried until saved |
| engine-098 | auth-store-retry-end | The file names A with no login in the item and `claude` logged out: the login comes within two minutes; it never comes | Saved, no error shown; ended after a few tries, no error |
| engine-099 | auth-store-login-state | A stand-in for `claude` that prints each answer with exit 0 and 1, prints nothing, prints no such field, hangs, and is missing | Logged in; logged out; could not be told for the rest |
| engine-100 | auth-store-autosave-retry | The file goes from B to A while the item holds B's saved login, and A's login lands at once and after 90 seconds, with and without another failure or a save the person asks for in between | `anotherAccounts(holder: B, named: A)`; saved under A by the next retry, which ends them |

Vectors are for accounts with one saved record unless the row says otherwise.

