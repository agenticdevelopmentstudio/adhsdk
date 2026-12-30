
### Target and tier

- **engine-target**: The engine MUST live in a framework target named `AgenticDeveloperHubSDKClaudeAccounts`, whose sources are `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/`.
- **engine-depends-on-adt-only**: The target MUST depend only on `AgenticDeveloperHubSDK-macOS`, the foundation framework; its sources MUST NOT import `AgenticDeveloperHubSDKCore` and MUST NOT name the bare identifier `com.agenticdevelopmentstudio.stenographer` (only the team-prefixed keychain access group `K2NA732JAX.com.agenticdevelopmentstudio.stenographer`).
- **engine-imports-no-ui**: No source file in the target's directory MUST import AppKit, SwiftUI or Combine, however the import is indented or attributed.
- **engine-abstractr-tier**: The target MUST sit in a new abstractr tier, `apple-claudeaccounts`, which depends on `apple-adt` only; `apple-macos` and `apple-tests` MUST add it to their `depends_on`.
- **engine-moved-files**: The keychain code (`ClaudeKeychain`, `ClaudeSavedAccount`, `ClaudeAccountsConfiguration`, `ClaudeCodeKeychainItem`, `ClaudeCredentialBlob`, `ClaudeLoginIdentity`, `ClaudeAccountRecord`, `ClaudeAuthCLI`, `ClaudeSetupTokenMinter`), `ClaudeLoginRenewal` (split out of `ClaudeAuthStoreDelegate.swift`) and `ClaudeAuthStoreError` (split out of `ClaudeAuthStore.swift`) MUST move into the target with `git mv`, so history is kept.
- **engine-new-files**: The target MUST add `ClaudeAccountEngine.swift`, `ClaudeAccountVault.swift` (the vault and live-login protocols and their live implementations), `ClaudeCredentialLock.swift` and `ClaudeAccountEngineError.swift`.
- **located-public-init**: `ClaudeAccountKeychainStore.Located` MUST gain a public memberwise initializer taking `account`, `location` and `itemKey`, so a fake vault can build listings.
- **macos-reexport**: `AgenticDeveloperHubSDKMacOS` MUST depend on the engine target and re-export it with `@_exported import AgenticDeveloperHubSDKClaudeAccounts` in `macOS/Features/ClaudeAccounts/ClaudeAccountsReExports.swift`, so existing users (`PartnerController`, Stenographer) compile unchanged against the macOS module.
- **auth-store-delegates**: `ClaudeAuthStore` MUST keep its observable and UI role (listing, busy state, Combine `changes`, the watcher, the snapshot, logout, minting, the login terminal) and hold an `engine: ClaudeAccountEngine`.
- **auth-store-calls-engine**: `ClaudeAuthStore.reload` MUST read `engine.listing()`; `revealToken` MUST read `engine.revealToken(itemKey:)`; `saveLongLivedToken` MUST call `engine.saveToken(name:token:)`; `saveCurrentLogin` MUST call `engine.saveLogin()`; `forget` MUST call `engine.forget(itemKey:)`.
- **auth-store-switch**: `ClaudeAuthStore.switchTo` MUST keep its refusal while busy ("Another account change is still finishing — try again in a moment.") and its `host.holdingCredentialRounds` wrapper, then call `engine.switchTo(account:renew:)` with a closure that calls `host.renewLogin`.
- **auth-store-no-keychain-call**: `ClaudeAuthStore` MUST make no `SecItem` call and no `ClaudeAccountKeychainStore` call.
- **auth-store-keeps-autosave-guard**: The store's `saveCurrentLogin(silentIfAlreadySaved:)` guard (return success when the listing already shows the current login saved) stays in the store, because it reads the store's listing.

### Engine and seams

- **engine-sendable-struct**: `ClaudeAccountEngine` MUST be a `public struct` conforming to `Sendable`.
- **engine-init-seams**: Its `public init` MUST take, each with a default: `vault: any ClaudeAccountVault = ClaudeKeychainVault()`, `liveLogin: any ClaudeLiveLogin = ClaudeMachineLogin()`, `refresher: any ClaudeCredentialRefresher = ClaudeOAuthRefresher()`, `lock: any ClaudeCredentialLocking = ClaudeCredentialLock()`, `lockTimeout: Duration = .seconds(30)` and `now: @escaping @Sendable () -> Date = Date.init`.
- **vault-seam**: `ClaudeAccountVault` MUST offer `all`, `save` and `delete`; its live implementation `ClaudeKeychainVault` MUST forward to `ClaudeAccountKeychainStore`.
- **live-login-seam**: `ClaudeLiveLogin` MUST offer `identity`, `credential`, `accountBlock` and `switchLogin`; its live implementation `ClaudeMachineLogin` MUST forward to `ClaudeLoginIdentity` and `ClaudeAccountKeychainStore`. In the reference code those are `ClaudeLoginIdentity.current()`, `ClaudeAccountKeychainStore.currentLogin()`, `ClaudeLoginIdentity.currentAccountBlock()` and `ClaudeAccountKeychainStore.switchLiveLogin(from:in:to:accountBlock:)`.
- **live-read-failure-text**: When `ClaudeCodeKeychainItem` cannot read Claude Code's login, its error MUST be worded from the keychain tool's error stream alone. The tool's output MUST NOT be quoted, even when the error stream is empty, because that output is the login itself.
- **refresher-seam**: `ClaudeCredentialRefresher` MUST be the network seam; its live implementation `ClaudeOAuthRefresher` MUST call the foundation framework's `ClaudeTokenRefresher.refresh`.
- **lock-seam**: The engine MUST take its lock as `ClaudeCredentialLocking`, whose single operation is `withLock(timeout:_:)`; the lock itself is specified by `adhsdk.ingredient.foundation.claude-accounts.claude-credential-lock`.
- **vault-fake-can-fail**: The test fake of the vault MUST be able to be told to fail, so a vault error path can be exercised.

### Reading and writing saved records

- **listing**: `listing() async throws -> ClaudeAccountListing` MUST read every record through the vault and the live identity through the live login, and return one `ClaudeAccountRecord` per saved credential with `isCurrentLogin` true exactly when `account.isLogin(of:)` the live identity, and `currentLogin` carrying that identity's email and uuid. A vault error MUST propagate.
- **listing-reads-no-secret-source**: `listing()` MUST NOT read Claude Code's own keychain item: drawing a list has no use for a credential.
- **reveal-token**: `revealToken(itemKey:) async throws -> String?` MUST return the `revealableToken` of the record whose `itemKey` matches, and nil when none matches. A vault error MUST propagate.
- **account-holding-token**: `accountName(holdingToken:) async throws -> String?` MUST read the vault under the lock and return the name of the first record whose `revealableToken` equals the token, nil when none does or the token is empty; a vault or lock error MUST propagate.
- **save-token**: `saveToken(name:token:) async throws -> ClaudeSavedAccount` MUST find the existing `.longLived` record for `name` (or start a new `.longLived` record), set its `longLivedToken`, save it through the vault and return it. A setup token already saved under that name MUST be replaced, and a login saved under the same name MUST be left as it was, because the two bill against different rate-limit buckets.
- **save-token-identity**: When the record has no identity and the live identity's `displayName` equals `name`, `saveToken` MUST copy that identity's email into `identity` and its uuid into `accountUUID`.
- **save-login**: `saveLogin() async throws -> ClaudeSavedAccount` MUST read the live login's credential and throw `ClaudeCredentialBlobError.noLogin` when there is none.
- **save-login-name**: `saveLogin` MUST file the login under the live identity's `displayName`, or `NSUserName()` when that is empty.
- **save-login-fields**: `saveLogin` MUST find the existing `.oauth` record for that name (or start a new one), set `oauth`, set `identity` to the identity's email, set `accountUUID` to its uuid, set `configAccount` to the live login's `accountBlock`, save through the vault and return the record. A setup token under the same name MUST be left exactly as it was.
- **forget**: `forget(itemKey:) async throws` MUST delete exactly that item through the vault. The other kind saved under the same name MUST stay, and the credential Claude Code itself is using MUST NOT be touched.

### Switch

- **switch-under-lock**: `switchTo(account:renew:) async throws -> ClaudeSwitchOutcome` MUST run its whole body inside `lock.withLock(timeout: lockTimeout)`, so the lock is held from the read through the renewal to the write.
- **switch-target**: Inside the lock, the target MUST be the record read through the vault whose name equals `account` and whose kind is `.oauth` with a non-nil `oauth`; otherwise it MUST throw `ClaudeAuthStoreError.noSavedLogin(name)`.
- **switch-noop-current**: When the target is already the live login (`target.account.isLogin(of:)` the identity the live login reports now, read inside the lock and not taken from any earlier read), the switch MUST return without renewing or writing, and MUST NOT fail.
- **switch-needs-profile**: A target with no `configAccount` MUST be refused with `ClaudeAuthStoreError.noSavedProfile(name)` before anything is renewed or written.
- **switch-renew-closure**: The `renew` parameter MUST have the type `(@Sendable (ClaudeOAuthCredential) async -> ClaudeLoginRenewal)?`.
- **switch-renew-nil**: With `renew` nil the engine MUST renew through its own refresher, and only when the saved access token is not usable by `ClaudeTokenRefresher.isAccessTokenUsable`; a usable token is installed as saved with no refresher call.
- **switch-install**: After renewal the engine MUST call the live login's `switchLogin` with the outgoing identity, the records read, the renewed credential and the target's `configAccount`. The reference `switchLiveLogin` files the outgoing login's current pair into its record first, and a failure to file it stops the switch before anything is written.
- **renewal-unreached**: Outcome `.unreached` MUST install the saved credential as saved and log an error naming the account.
- **renewal-lost**: Outcome `.lost(reason)` MUST throw `ClaudeAuthStoreError.renewalUncertain(name, reason)`.
- **renewal-refreshed**: Outcome `.refreshed(fresh)` with a non-nil `fresh` MUST save the account with `oauth` set to `fresh` through the vault before returning `fresh`; if that save throws, the engine MUST log an error and still return `fresh` (it lives on in Claude Code's item and the next round files it back).
- **renewal-refreshed-empty**: Outcome `.refreshed(nil)` MUST throw `ClaudeAuthStoreError.renewalUncertain(name, "the renewal came back with no login")`.
- **renewal-spent**: Outcome `.spent` MUST throw `ClaudeAuthStoreError.savedLoginSpent(name)`.
- **renewal-failed-untouched**: Outcome `.failed(reason, leftTokenUntouched: true)` MUST log an error and install the saved credential as saved.
- **renewal-failed-uncertain**: Outcome `.failed(reason, leftTokenUntouched: false)` MUST throw `ClaudeAuthStoreError.renewalUncertain(name, reason)`, because a timeout or 5xx may have rotated the token server-side and installing the old pair would hand `claude` a dead login.
- **switch-error-text**: The four `ClaudeAuthStoreError` cases MUST keep the reference wording: `noSavedProfile`, `renewalUncertain`, `savedLoginSpent` and `noSavedLogin` each read as their `errorDescription` in `ClaudeAuthStoreError.swift`, and each failure of a switch states that the caller is still logged in as before, except `noSavedLogin`.

### Refresh and tokens

- **refresh-under-lock**: `refresh(itemKey:ensuringLifetime:) async throws -> ClaudeSavedAccount` MUST run inside `lock.withLock(timeout: lockTimeout)`.
- **refresh-reread**: Inside the lock, `refresh` MUST re-read the item through the vault; a value read before the lock MUST NOT be trusted.
- **refresh-item-gone**: When the item is gone, `refresh` MUST throw `ClaudeAccountEngineError.noSuchItem` and MUST make no refresher call.
- **refresh-setup-token**: A `.longLived` record MUST be returned as is.
- **refresh-fresh-skip**: A login whose access token has at least `ensuringLifetime` seconds left (`expiry - now >= lifetime`, the daemon's `fresh` rule) MUST be returned with no refresher call, and an unknown expiry MUST count as fresh. `expiry` is `oauth.expirySeconds` and `now` is the engine's injected clock.
- **refresh-call**: Otherwise `refresh` MUST call the refresher with the saved credential.
- **refresh-failure-propagates**: A refresher throw MUST leave the saved record unchanged and MUST propagate to the caller.
- **refresh-write-before-release**: A refresher success MUST be saved through the vault before the lock is released, and the saved record returned.
- **refresh-machine-login**: `refresh(itemKey:ensuringLifetime:)` never refreshes the saved login that is the machine-wide login: when the re-read record is short of the lifetime and `isLogin(of:)` the live identity, it throws `ClaudeAccountEngineError.machineLogin(itemKey)` and makes no refresher call, because that refresh token is shared with Claude Code's live login and single use. `token(itemKey:minimumLifetime:)` answers `.machineLogin` for it. A record with enough life left is returned as it is.
- **token-answer**: `token(itemKey:minimumLifetime:) async -> ClaudeTokenAnswer` MUST NOT throw and MUST answer `.token(String)`, `.machineLogin` or `.unavailable`.
- **token-machine-login**: A saved login that is the machine-wide login MUST answer `.machineLogin`: its token is never handed out and its refresh token is never spent.
- **token-held**: A setup token, or a login whose access token passes the `fresh` rule for `minimumLifetime`, MUST answer `.token` with the held secret.
- **token-refresh**: A login with less than `minimumLifetime` left MUST be refreshed under the lock, and the refreshed access token answered.
- **token-unavailable**: An unknown item, or a refresh that failed, MUST answer `.unavailable`.

### Errors and ordering

- **engine-error-type**: `ClaudeAccountEngineError` MUST carry the case `noSuchItem`; the lock's own errors (`timedOut`, `unavailable`) MUST reach the caller unchanged from `switchTo` and `refresh`, naming the lock path.
- **lock-timeout-never-runs**: When the lock cannot be taken, the switch or refresh MUST write nothing and MUST NOT call the refresher.
- **lock-release-on-failure**: A switch or refresh that throws MUST still release the lock.
- **lock-ordering**: A refresh MUST order its effects acquire, read, refresh, write, release; a switch MUST order them acquire, read, renew, write, release.
- **lock-reentrant**: Because the lock is re-entrant within a task tree, `refresh` MAY be called from inside `switchTo` without deadlocking.
- **engine-concurrency**: Two engines in one process, or in two processes, MUST serialize their switches and refreshes through the shared lock file.

