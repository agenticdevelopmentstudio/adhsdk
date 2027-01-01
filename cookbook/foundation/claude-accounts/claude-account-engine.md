---
id: 50bc989e-11ef-4580-883c-364e294583db
title: "Claude Account Engine"
type: ingredient
version: 4.0.0
status: review
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The headless engine that lists, saves, switches, forgets, refreshes and hands out saved Claude accounts under a cross-process lock, over injected vault, login, refresher and lock seams."
platforms:
  - swift
  - macos
tags:
  - foundation
  - claude-accounts
  - credentials
  - engine
depends-on:
  - d457c4d4-005c-4fcb-a3a6-3e1680bcb561
  - 2b552bde-d0bd-425a-9e79-fc624b52f516
related:
  - d457c4d4-005c-4fcb-a3a6-3e1680bcb561
  - 2b552bde-d0bd-425a-9e79-fc624b52f516
  - a2cb25cc-f3d1-4b82-8a32-52e727c317e1
references: []
approved-by: ""
approved-date: ""
---

# Claude Account Engine

## Overview

`ClaudeAccountEngine` is the headless engine that manages saved Claude accounts from a process with no UI. It lists the saved credentials, saves a setup token, saves the machine-wide login, switches the machine-wide login to a saved account, forgets a credential, refreshes a saved login, hands out a token, and marks a saved account for unattended use. Every effect goes through four injected seams: a vault (the saved-account store), a live login (Claude Code's own login on this Mac), a refresher (the token endpoint) and a lock (the cross-process lock). The switch and the refresh run under that lock, so the menu-bar app, stenographerd, `steno` and `claude-accounts` can change the same saved items without spending one single-use refresh token twice.

The code is the existing keychain files moved into the framework target, `AgenticDeveloperHubSDKClaudeAccounts`, plus the logic that used to live in `ClaudeAuthStore` (`reload`, `revealToken`, `saveLongLivedToken`, `saveCurrentLogin`, `forget`, `switchTo` and `renewed`). The lock is specified by the sibling recipe `adhsdk.ingredient.foundation.claude-accounts.claude-credential-lock`; the command library that calls the engine is specified by `adhsdk.ingredient.foundation.claude-accounts.claude-accounts-command`. Credential shapes come from [adhsdk.ingredient.foundation.claude-accounts.claude-credential-kind](cookbook:d457c4d4-005c-4fcb-a3a6-3e1680bcb561) and [adhsdk.ingredient.foundation.claude-accounts.claude-o-auth-credential](cookbook:2b552bde-d0bd-425a-9e79-fc624b52f516). The daemon-side evaluation that spends refresh tokens is [adhsdk.ingredient.foundation.claude-auth.claude-auth-evaluator](cookbook:a2cb25cc-f3d1-4b82-8a32-52e727c317e1).

## Behavioral Requirements

### Target and tier

- **engine-target**: The engine MUST live in a framework target named `AgenticDeveloperHubSDKClaudeAccounts`, whose sources are `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/`.
- **engine-depends-on-adt-only**: The target MUST depend only on `AgenticDeveloperHubSDK-macOS`, the foundation framework; its sources MUST NOT import `AgenticDeveloperHubSDKCore` and MUST NOT name the bare identifier `com.agenticdevelopmentstudio.stenographer` (only the team-prefixed keychain access group `K2NA732JAX.com.agenticdevelopmentstudio.stenographer`).
- **engine-imports-no-ui**: No source file in the target's directory MUST import AppKit, SwiftUI or Combine, however the import is indented or attributed.
- **engine-abstractr-tier**: The target MUST sit in a new abstractr tier, `apple-claudeaccounts`, which depends on `apple-adt` only; `apple-macos` and `apple-tests` MUST add it to their `depends_on`.
- **engine-moved-files**: The keychain code (`ClaudeKeychain`, `ClaudeSavedAccount`, `ClaudeAccountsConfiguration`, `ClaudeCodeKeychainItem`, `ClaudeCredentialBlob`, `ClaudeLoginIdentity`, `ClaudeAccountRecord`, `ClaudeAuthCLI`, `ClaudeSetupTokenMinter`), `ClaudeLoginRenewal` (split out of `ClaudeAuthStoreDelegate.swift`) and `ClaudeAuthStoreError` (split out of `ClaudeAuthStore.swift`) MUST move into the target with `git mv`, so history is kept.
- **engine-new-files**: The target MUST add `ClaudeAccountEngine.swift`, `ClaudeAccountVault.swift` (the vault and live-login protocols and their live implementations), `ClaudeCredentialLock.swift`, `ClaudeCredentialPrecedence.swift`, `ClaudeAccountEngineError.swift`, `ClaudeLiveLoginClaim.swift` (whose login Claude Code's item holds) and `ClaudeLiveLoginAccess.swift` (where the sync and a switch read and write, and their errors).
- **located-public-init**: `ClaudeAccountKeychainStore.Located` MUST gain a public memberwise initializer taking `account`, `location` and `itemKey`, so a fake vault can build listings.
- **macos-reexport**: `AgenticDeveloperHubSDKMacOS` MUST depend on the engine target and re-export it with `@_exported import AgenticDeveloperHubSDKClaudeAccounts` in `macOS/Features/ClaudeAccounts/ClaudeAccountsReExports.swift`, so existing users (`PartnerController`, Stenographer) compile unchanged against the macOS module.
- **auth-store-delegates**: `ClaudeAuthStore` MUST keep its observable and UI role (listing, busy state, Combine `changes`, the watcher, the snapshot, logout, minting, the login terminal) and hold an `engine: ClaudeAccountEngine`.
- **auth-store-calls-engine**: `ClaudeAuthStore.reload` MUST read `engine.listing()`; `revealToken` MUST read `engine.revealToken(itemKey:)`; `saveLongLivedToken` MUST call `engine.saveToken(name:token:)`; `saveCurrentLogin` MUST call `engine.saveLogin()`; `forget` MUST call `engine.forget(itemKey:)`.
- **auth-store-switch**: `ClaudeAuthStore.switchTo` MUST keep its refusal while busy ("Another account change is still finishing — try again in a moment.") and its `host.holdingCredentialRounds` wrapper, then call `engine.switchTo(account:renew:)` with a closure that calls `host.renewLogin`.
- **auth-store-no-keychain-call**: `ClaudeAuthStore` MUST make no `SecItem` call and no `ClaudeAccountKeychainStore` call.
- **auth-store-keeps-autosave-guard**: The store's `saveCurrentLogin(silentIfAlreadySaved:)` guard (return success when the listing already shows the current login saved) stays in the store, because it reads the store's listing.
- **auth-store-autosave-retry**: An autosave that failed, whatever the error, MUST be tried again from the store's watcher, which runs every three seconds: 10 seconds later, then after twice as long each time, up to 10 minutes. The retries end as `auth-store-retry-end` says and no other way. A retry that fails for the reason already shown MUST send no change, unless a logout took that reason off the screen (`auth-store-retry-end`): it is then shown again. One that fails for another reason MUST show it and send one change. Once a try was refused with `anotherAccounts`, every retry later than two minutes after the change of login that set the autosave off MUST pass that holder to `saveLogin(heldBy:)`, whatever failed in between. A retry within those two minutes MUST NOT pass it: a token that moved by then is the new login, landing after its name. The last of those retries MUST be due just before the two minutes end. An autosave that no change of login set off has no such time. `saveCurrentLogin` MUST NOT pass a holder, whatever its argument, because the app's own save command calls it and it is how the person says the login is theirs. So the save that `anothersLoginMoved` asks for works after a login with `claude`. It is there to be made because an autosave is only retried while the named account has no saved login; with one, `auth-store-keeps-autosave-guard` makes it a no-op. If the save is refused, the holder and the two minutes MUST still hold for the retries. While a retry is waiting, a reload whose read succeeds MUST leave the message last shown for it in `lastError`, because opening the accounts panel reloads, except while Claude Code is logged out (`auth-store-retry-end`). Once the retries end, a reload MUST NOT show it.
- **auth-store-retry-end**: The retries MUST end when one of these is so, and only then: the login is saved, by a retry or any other way; the login changes; autosave is off when a retry is due; Claude Code is logged out. Logged out means that the store's own logout succeeded, or that `auth-store-login-state` answers so. For two minutes after the change of login that set the autosave off, that second answer MUST NOT end them, because `/login` can write the name before the login. Neither a logout nor a login still on its way shows an error: while `auth-store-login-state` answers logged out, a reload MUST NOT show the message of a retry still waiting, and a retry that finds it so MUST take that message away. The message of a retry MUST NOT stay on screen once the retries have ended, whatever else was under way when it failed. What went wrong in the last operation or read is shown in its place, until the next reload.
- **auth-store-login-state**: The store MUST take the answer from the `loggedIn` field that `claude auth status --json` prints, whatever its exit status, because it exits 1 when it is logged out. No `claude`, no answer in time, or output without that field means it could not be told, and MUST NOT count as logged out. `isLoggedIn` is false then, as for a logout, so the Logout controls stay off.
- **auth-store-no-retry-at-launch**: A current login that is not saved when the store starts MUST NOT be saved until the next login, even with autosave on. Nothing records that the owner removed a saved login, so it may be one they removed on purpose. An autosave that was still being retried when the app quit is therefore not resumed.

### Engine and seams

- **engine-sendable-struct**: `ClaudeAccountEngine` MUST be a `public struct` conforming to `Sendable`.
- **engine-init-seams**: Its `public init` MUST take, each with a default: `vault: any ClaudeAccountVault = ClaudeKeychainVault()`, `liveLogin: any ClaudeLiveLogin = ClaudeMachineLogin()`, `refresher: any ClaudeCredentialRefresher = ClaudeOAuthRefresher()`, `lock: any ClaudeCredentialLocking = ClaudeCredentialLock()`, `lockTimeout: Duration = .seconds(30)`, `now: @escaping @Sendable () -> Date = Date.init` and `settle: @escaping @Sendable () async throws -> Void = ClaudeAccountEngine.settle`, the two-second wait of `login-claim-settle`, injected so that no test sleeps.
- **vault-seam**: `ClaudeAccountVault` MUST offer `all`, `contents`, `save`, `delete(itemKey:)` and `delete(_:)`, which removes one record from the location it was read from and by default calls `delete(itemKey:)`; its live implementation `ClaudeKeychainVault` MUST forward to `ClaudeAccountKeychainStore`. `contents` MUST have a default that wraps `all`, so a vault written before it still compiles.
- **live-login-seam**: `ClaudeLiveLogin` MUST offer `identity`, `credential`, `accountBlock`, `profile`, `switchLogin` and the `switchLogin` that also takes the login `switch-holds-owner` is about; its live implementation `ClaudeMachineLogin` MUST forward to `ClaudeLoginIdentity` and `ClaudeAccountKeychainStore`. In the reference code those are `ClaudeLoginIdentity.current()`, `ClaudeAccountKeychainStore.currentLogin()`, `ClaudeLoginIdentity.currentAccountBlock()` and `ClaudeAccountKeychainStore.switchLiveLogin(from:in:to:accountBlock:)`.
- **live-read-failure-text**: When `ClaudeCodeKeychainItem` cannot read Claude Code's login, its error MUST be worded from the keychain tool's error stream alone. The tool's output MUST NOT be quoted, even when the error stream is empty, because that output is the login itself.
- **cli-timeout-text**: When a command run through `ClaudeAuthCLI.run` is stopped at its time limit, the error MUST name the program and MUST NOT hold any of its arguments, whoever called. A long login is written with `/usr/bin/security` and passed as an argument, so an error that quoted them would hold every token in it.
- **outranking-list**: `ClaudeCredentialPrecedence` MUST be the one public list of the environment variables that make Claude Code use, or claim, another account than the one chosen for it. It is two lists. `outranking` names what MUST be gone for a given `CLAUDE_CODE_OAUTH_TOKEN` to be what Claude Code uses, and for the Mac's own login too. In it are: `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN`; the six switches that send requests to a cloud provider under that provider's own credentials, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX`, `CLAUDE_CODE_USE_FOUNDRY`, `CLAUDE_CODE_USE_MANTLE`, `CLAUDE_CODE_USE_ANTHROPIC_AWS` and `CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD`; `CLAUDE_CODE_SIMPLE`, which turns the token off; a gateway's switch, or a socket that signs requests with a credential of its own, `CLAUDE_CODE_USE_GATEWAY`, `CLAUDE_CODE_USE_GATEWAY_AUTH`, `CLAUDE_BG_GATEWAY_ROUTED` and `ANTHROPIC_UNIX_SOCKET`; another credential, or the file or descriptor to read it from, `CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR`, `CLAUDE_CODE_API_KEY_FILE_DESCRIPTOR`, `CLAUDE_CODE_GATEWAY_TOKEN_FILE_DESCRIPTOR`, `CLAUDE_CODE_WEBSOCKET_AUTH_FILE_DESCRIPTOR`, `CCR_OAUTH_TOKEN_FILE`, `CLAUDE_CODE_HFI_BEARER_TOKEN`, `CLAUDE_CODE_SESSION_ACCESS_TOKEN`, `CLAUDE_CODE_SESSIONS_OAUTH_TOKEN`, `CLAUDE_CODE_SESSION_IDENTITY_TOKEN`, `CLAUDE_SESSION_IDENTITY_TOKEN_FILE`, `CLAUDE_SESSION_INGRESS_TOKEN_FILE` and `CLAUDE_TRUSTED_DEVICE_TOKEN`; what an app that starts Claude Code sets to give it a credential, `CLAUDE_CODE_HOST_CREDS_FILE`, `CLAUDE_CODE_HOST_AUTH_ENV_VAR`, `CLAUDE_CODE_HOST_AUTH_ASK_AT_START`, `CLAUDE_CODE_HOST_AUTH_WAIT`, `CLAUDE_CODE_HOST_GATEWAY_KEY_HELPER`, `CLAUDE_CODE_HOST_GATEWAY_LINEAGE`, `CLAUDE_CODE_HOST_KEEPS_ROUTE`, `CLAUDE_CODE_HOST_ROUTES_TO_PROVIDER`, `CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST`, `CLAUDE_CODE_KEEP_LAUNCH_SIGN_IN`, `CLAUDE_CODE_LAUNCHER_RUNS_API_KEY_HELPER`, `CLAUDE_CODE_SDK_HAS_HOST_AUTH_REFRESH`, `CLAUDE_CODE_SDK_HAS_OAUTH_REFRESH` and `CLAUDE_CODE_SDK_HAS_SESSIONS_OAUTH_REFRESH`; and the account such a credential belongs to, which would label a run with it, `CLAUDE_CODE_ACCOUNT_UUID`, `CLAUDE_CODE_ACCOUNT_TAGGED_ID`, `CLAUDE_CODE_ORGANIZATION_UUID`, `CLAUDE_CODE_USER_EMAIL`, `CLAUDE_CODE_SUBSCRIPTION_TYPE` and `CLAUDE_CODE_RATE_LIMIT_TIER`. `outrankingLogin` is `outranking` with `ANTHROPIC_PROFILE` and `ANTHROPIC_FEDERATION_RULE_ID`, which Claude Code ranks after the token and before the Mac's login. Whatever clears the way for a given token MUST take the names from `outranking`: a start and the shell function (command recipe, `start-outranking` and `shell-use`). Whatever asks about or changes the Mac's login MUST take them from `outrankingLogin`: `child-environment` and `login-window-environment`. The command recipe's `start-outranking` gives the source of the lists and what is left out of them.
- **child-environment**: `ClaudeAuthCLI.childEnvironment` MUST remove `CLAUDE_CODE_OAUTH_TOKEN` and every name in `outrankingLogin` (`outranking-list`), set `ADH_SDK_HEADLESS` to `1`, put the program's own directory first in `PATH`, and pass everything else on. A child of the app then answers for the machine-wide login, not for the account or provider of whatever launched the app.
- **login-window-environment**: The script `ClaudeAuthTerminal` opens in a terminal for `claude auth login` MUST unset `CLAUDE_CODE_OAUTH_TOKEN` and every name in `outrankingLogin` (`outranking-list`) before it runs the command, for the same reason. It MUST keep `CLAUDE_CODE_OAUTH_REFRESH_TOKEN` and `CLAUDE_CODE_OAUTH_SCOPES`, which `claude auth login` signs in with when they are set. The file is in the macOS module, beside `ClaudeAuthStore`.
- **live-profile**: `profile() async throws -> ClaudeLoginProfile` MUST answer who `~/.claude.json` names and that account's block from one read of the file, for a caller about to act on the answer. A file that is missing, or that parses and names no account, is an empty identity. A file that is there and cannot be read or parsed MUST be read once more after a short pause (0.2 seconds), because Claude Code rewrites it whole, and MUST then throw `ClaudeLoginIdentity.ConfigError.unreadable`. `identity()` stays a single cheap read that answers empty for all of these, because it is called while drawing. The default `profile` pairs `identity` with `accountBlock`.
- **refresher-seam**: `ClaudeCredentialRefresher` MUST be the network seam; its live implementation `ClaudeOAuthRefresher` MUST call the foundation framework's `ClaudeTokenRefresher.refresh`.
- **lock-seam**: The engine MUST take its lock as `ClaudeCredentialLocking`, whose single operation is `withLock(timeout:_:)`; the lock itself is specified by `adhsdk.ingredient.foundation.claude-accounts.claude-credential-lock`.
- **vault-fake-can-fail**: The test fake of the vault MUST be able to be told to fail, so a vault error path can be exercised.

### Reading and writing saved records

- **listing**: `listing() async throws -> ClaudeAccountListing` MUST read every record through the vault and the live identity through the live login, and return one `ClaudeAccountRecord` per saved credential with `isCurrentLogin` true exactly when `account.isLogin(of:)` the live identity, and `currentLogin` carrying that identity's email and uuid. The identity comes from `live-profile`, and a file that stays unreadable counts as naming no account; the listing then says so (`listing-login-unread`). A vault error MUST propagate.
- **vault-contents**: `contents() async throws -> ClaudeVaultContents` MUST carry the records that were read and `failure`, the error of the first part that was not read, nil when every part was. A keychain location that refused is such a part, and so is a login that could not be moved out of the file-based keychain and has no protected copy. A location this build has no entitlement for is not: it is simply not there. `ClaudeAccountKeychainStore.all()` MUST keep answering the records alone, and throw only when none was read and a part failed.
- **vault-partial-moves-nothing**: While this Mac's own logins could not be read, the store MUST NOT claim a login from iCloud Keychain, because the local copy it would replace may be the newer one.
- **complete-read-to-conclude**: An operation that changes a record, or that concludes something from a record's absence, MUST fail with the vault's `failure` instead of acting on a partial read. That covers `saveToken`, both saves of the login, both reads of `setUnattended`, and `switchTo`. An operation that looks for one record (`refresh`, `token`, `revealToken`, `accountName`) MUST use it when it was read, and MUST report the failure instead of saying there is no such record.
- **listing-says-partial**: `listing()` MUST stay partial, because the app draws the accounts it can read, and MUST carry the vault's failure as `readFailure`. `completeListing()` MUST throw it, and is what the command library's transport uses for every request. `ClaudeAuthStore.reload` MUST show the failure as its `lastError` beside the accounts it did read.
- **listing-login-unread**: When the live identity could not be read, `ClaudeAccountListing.currentLoginFailure` MUST hold the error, apart from `readFailure`, and is nil otherwise. Every `isCurrentLogin` is false then and none of them was checked. `completeListing()` MUST NOT throw it: the accounts are all there, so a start with a setup token, `usage` and `forget` go on working while `~/.claude.json` cannot be read.
- **listing-reads-no-secret-source**: `listing()` MUST NOT read Claude Code's own keychain item: drawing a list has no use for a credential.
- **reveal-token**: `revealToken(itemKey:) async throws -> String?` MUST return the `revealableToken` of the record whose `itemKey` matches, and nil when none matches. A vault error MUST propagate.
- **account-holding-token**: `accountName(holdingToken:) async throws -> String?` MUST read the vault under the lock and return the name of the first record whose `revealableToken` equals the token, nil when none does or the token is empty; a vault or lock error MUST propagate.
- **save-token**: `saveToken(name:token:) async throws -> ClaudeSavedAccount` MUST find the existing `.longLived` record for `name` (or start a new `.longLived` record), set its `longLivedToken`, save it through the vault and return it. A setup token already saved under that name MUST be replaced, and a login saved under the same name MUST be left as it was, because the two bill against different rate-limit buckets.
- **save-token-identity**: When the record has no identity and the live identity's `displayName` equals `name`, `saveToken` MUST copy that identity's email into `identity` and its uuid into `accountUUID`.
- **save-login**: `saveLogin() async throws -> ClaudeSavedAccount` MUST read the live login's credential and throw `ClaudeCredentialBlobError.noLogin` when there is none.
- **save-login-name**: `saveLogin` MUST file the login under the live identity's `displayName`, or `NSUserName()` when `~/.claude.json` is missing or names no account. A file that could not be read (`live-profile`) MUST fail the save with that error and write nothing: it says nothing about who is logged in.
- **save-login-fields**: `saveLogin` MUST find the existing `.oauth` record for that name (or start a new one), set `oauth`, set `identity` to the identity's email, set `accountUUID` to its uuid, set `configAccount` to the live login's `accountBlock`, save through the vault and return the record. A setup token under the same name MUST be left exactly as it was.
- **save-login-reporting**: `saveLoginReporting() async throws -> ClaudeSaveLoginResult` MUST do what `saveLogin` does and also say whether the record existed (`account`, `wasSaved`). `wasSaved` MUST be decided under the same hold of the lock as the write, by the `.oauth` record of that name the save updated; a setup token alone is not a saved login. `saveLogin` MUST be this call without the report.
- **save-login-claim**: `saveLogin` MUST claim the live login (`login-claim`) and MUST refuse with `ClaudeLiveLoginError.anotherAccounts(holder:named:)` when another account's record holds it, whoever the file names. It MUST refuse with `savedForAnotherAccount(name)` when the record it would update holds a login and both uuids are known and differ, because a name has room for one login and that one may exist nowhere else. When the record it would update holds other tokens, it MUST refuse with `savedCopyNewer(name)` if that saved login is newer, and with `nobodyNamed(name)` if the file names no account, because nothing then shows the two are one account's. Given a holder (`saveLogin(heldBy:)`, the account an earlier try showed the login to be), it MUST refuse with `anothersLoginMoved(holder:named:)` when no record holds the login any more. When both hold the same token, the newer pair is kept. A refusal writes nothing.
- **forget**: `forget(itemKey:) async throws` MUST delete exactly that item through the vault. The other kind saved under the same name MUST stay, and the credential Claude Code itself is using MUST NOT be touched.
- **writes-under-lock**: `saveToken`, `saveLogin`, `forget` and `setUnattended` MUST each hold the lock from their first read to their last write.

### The unattended mark

The mark says the owner lets an account be used with no terminal. The command recipe ([adhsdk.ingredient.foundation.claude-accounts.claude-accounts-command](cookbook:762008bf-160b-4b64-abc5-c317a382ce90)) says when a mark is asked for, and holds the threat model.

- **mark-stored**: `ClaudeSavedAccount` MUST carry `unattended` (`Bool`, default false in the initializer), stored under the key `unattended` in the record's own JSON in its keychain item. No file, preference or cache MUST hold it. A record with no such key, or with a value there that is not a JSON boolean, MUST decode as false and MUST NOT fail to decode.
- **mark-scope**: Each saved record MUST hold its own mark, and a record *counts as marked* exactly when its own `unattended` value is true. Marking is by account: `setUnattended` MUST set the value on every record saved under the name at that moment, a login and a setup token alike. A start and a switch MUST look at the mark of the record they actually use. A start uses the setup token when there is one and a switch uses the login (`resolve-rules` and `switch-target`); a mark never changes which one is chosen. A record added later starts unmarked even when the other one under the name is marked. One function of the engine, `countsAsMarked(_:)`, MUST hold the rule, and the listing, the switch and the token answer MUST all ask it. (Decided by the owner, Q6 of the claude-accounts-unattended contract.)
- **mark-set**: `setUnattended(_ marked: Bool, account: String) async throws -> Bool` MUST, under one hold of the lock, read the records, set the value on the records `mark-scope` names, save each through the vault, and return whether anything changed. A name with no saved record MUST throw `ClaudeAccountEngineError.noSuchAccount(name)`. When every one already has the value it MUST write nothing and return false.
- **mark-set-only**: `setUnattended` MUST leave every other field as it was read (tokens, identity, uuid, account block, `addedAt`) and the record in the keychain its kind belongs in, and MUST NOT refresh, probe or read Claude Code's login item. Because it reads under the lock, it cannot write back a token pair another process has renewed, and a renewal cannot bring back a mark that was removed.
- **mark-set-verified**: After writing, `setUnattended` MUST read the records again before it releases the lock and throw `ClaudeAccountEngineError.markNotStored(name)` when one it wrote does not hold the value asked for. A host that keeps its logins in the file-based keychain, whose records always read as unmarked, therefore gets an error and not a false success.
- **mark-new-record**: A record that did not exist MUST be stored with `unattended` false, whoever saves it: a login from `saveLogin`, a setup token from `saveToken`, and an account saved again after `forget`.
- **mark-kept**: A write that brings a record's own credential up to date MUST keep its value: a refresh, a switch's renewal, the filing of the outgoing login, the sync of the saved copy with the live login, and the move of a setup token between the protected keychain's local and iCloud halves. A switch, with or without `requiringMark`, MUST NOT change the value of the target or of the outgoing login.
- **mark-credential-change**: `saveToken` MUST clear the mark when the setup token it stores differs from the saved one. `saveLogin` MUST clear it unless the live login's account uuid is known and is the record's. When either uuid is missing, sameness is not shown and the mark MUST be cleared. When both are known and differ, the save is refused (`save-login-claim`) and the mark stays with the login it was given to; a record with no login in it is replaced, and its mark goes. Saving the setup token already saved, or a login whose uuid is the record's, keeps the mark, and so does everything `mark-kept` lists. The rule MUST be applied to the record read under the same hold of the lock as the write. The uuid comes from `~/.claude.json`, which any process of the owner can edit, so an equal uuid does not prove an unchanged account; the owner accepted that. (Decided by the owner, Q8.)
- **mark-older-build**: A build that does not know the field re-encodes only the keys it knows, so when it rewrites a record (Stenographer 1.4.305 does on a sync or a refresh of a login) the mark is lost. The record then reads as unmarked, and starts and default switches are refused until the owner marks it again. That is accepted, and nothing MUST restore a lost mark from anywhere else. (Decided by the owner, Q7.)
- **mark-not-from-outside**: A record that reaches the protected keychain from the file-based login keychain, or out of a legacy item, MUST arrive with `unattended` false whatever its JSON says. This MUST hold for the move of the file-based keychain's items (`moveLoginItemsToDataProtection`), which removes the key from the bytes before it stores them; for an item under a bare account name (`migrate`); and for an item that holds both credentials (`split`), which gives two unmarked records. A record read from the file-based keychain and left there MUST be reported unmarked too. When the protected keychain already has the record, that one and its own value stay, as today. The `security` tool writes to the file-based keychain, so this is what stops it from planting a mark.
- **mark-synced**: The mark MUST NOT be kept apart from its record, so it goes where the record goes. A setup token's record is in iCloud Keychain, so marking or unmarking it on one Mac does so on every Mac that shares it, once the item syncs. A login's record, and its mark, stay on this Mac. (Recorded in the contract as an assumption, Q10.)
- **mark-in-listing**: `ClaudeAccountRecord` MUST carry `unattended`, true exactly when the record counts as marked among the records of that read.

### Which record is the Mac's current login

A saved login and Claude Code's own can hold the same single-use refresh token. Whoever spends it second is signed out, so this question has one answer in the engine, and it leans towards not spending.

- **machine-login-match**: `machineLoginMatch(_:) async -> ClaudeMachineLoginMatch` MUST answer, for a saved record:
  - `.notCurrent` for a setup token, without reading anything;
  - `.named` when `isLogin(of:)` the identity of `live-profile`;
  - `.sameToken(live)` when the record holds the same non-empty refresh token or access token as Claude Code's live keychain item;
  - `.unknown` when the live item holds a login that is not the record's and `~/.claude.json` names no account or cannot be read;
  - `.unknown` when the live item cannot be read, whoever the file names: the name may be the half of a login that was written last, and the token that would show it is what cannot be read;
  - `.notCurrent` otherwise, which includes a Mac whose live item is absent or holds no login.
- **machine-login-one-answer**: `refresh`, `token`, the renewal in `switchTo` and the quota probe's measurer MUST all ask `machineLoginMatch`, under the same hold of the lock as what they do next. The live item is read as `live-login-seam` says, through `/usr/bin/security`, so asking never shows a dialog.
- **machine-login-unknown**: For `.unknown`, a login MUST NOT be refreshed, renewed or handed out. A throwing operation throws `ClaudeAccountEngineError.currentLoginUnknown(itemKey)` and `token` answers `.currentLoginUnknown`.

### Whose login Claude Code's item holds

Claude Code writes its keychain item and `~/.claude.json` apart. During a `/login`, or after a crash between the two, the file names one account while the item holds another's login. What is then filed under the name, or written over the item, can be the end of a refresh token that exists nowhere else.

- **login-claim**: `ClaudeLiveLoginClaim` MUST be the one answer to whose login the item holds, and the sync, `switchTo`, `switchLiveLogin` and `saveLogin` MUST each ask it before they file that login or write over it. No other code MUST decide it from the name.
- **login-claim-owner**: The claim MUST look for the live login's non-empty refresh token or access token in every saved login. A record of the account the file names makes the owner `named`; when no such record holds it and another account's does, the owner is `another`; when none does, `unrecorded`. A holder that names no account (a login with no email and no uuid, under a name that is no email: one saved while the file named nobody) proves nothing and MUST NOT count as another's. A record is the named account's by `isLogin(of:)`, so a second record of the same account is not another's. With nobody named, it is the record under the macOS user name.
- **login-claim-settle**: Each look MUST read the item first and the file after it. A `named` owner needs no second look. An `unrecorded` one, and an `another`, MUST be accepted only when a look taken after a wait of two seconds finds the same identity (email and uuid) and the same login. Three looks that do not agree MUST throw `ClaudeLiveLoginError.changing`. File dates MUST NOT be compared. The sync does not wait for `another`, because it writes nothing then.
- **login-claim-expected**: A caller that has already acted on who is logged in, which is the sync and a switch, MUST pass that identity, and any look that finds another one MUST throw `changing` at once. `saveLogin` passes none: it saves the login that settles, under that login's own name.
- **login-claim-complete**: The records given to a claim MUST be all of them (`complete-read-to-conclude`), because the one that was not read may be the one that says whose the login is.
- **login-claim-newer**: One pair is newer than another only when both expiries are known and its own is later. A saved login that is newer MUST NOT be replaced by the live one.
- **sync-live-login**: `syncSavedCopyOfLiveLogin(_:in:)` MUST return the record unchanged, with no wait and no second read of the vault, when it already equals the live login. Otherwise it MUST read every saved record again and claim the login: `another` changes nothing; a live login that is not older is filed in the named account's record; a saved login that is newer is written into Claude Code's item only when both hold the same refresh token, and otherwise both sides stay as they are. A partial read and any `ClaudeLiveLoginError` MUST be logged, with no token, and answered with nil. Other errors propagate. `syncLiveLogin(_:in:)` MUST do the same and answer with a `ClaudeLiveLoginSync`: the record, and every record `unnamed-copy-dropped` deleted, with its location. `applied(to:)` MUST give the records the caller read without the deleted ones and with the record of that name and kind as now stored, not every record at its item key: an item under a bare name can hold a login and a setup token. A caller that goes on with those records MUST use it, or it pushes a deleted login and can store a rotation back under it.
- **login-claim-limit**: A wrong name in the file that outlasts the two-second wait, while the item holds a token no record knows, looks like an ordinary refresh, and the login is filed under the wrong name. Only Anthropic could say whose the token is, and the engine MUST NOT send it anywhere to ask.
- **unnamed-copy-dropped**: When a save, a switch or a sync has the live login stored in a record that names an account, it MUST delete each record that names none and shares a token with it, because the refresh token is single use. It MUST do so after the named record is stored, in the keychain location the record was read from and nowhere else, and MUST keep a record that is the only saved copy or the newer one. A failed delete is logged and fails nothing. The named record is not marked by it.

### Switch

- **switch-under-lock**: `switchTo(account:requiringMark:renew:) async throws -> ClaudeSwitchOutcome` (`requiringMark` false and `renew` nil by default) MUST answer `.switched` when it installed the login or `.alreadyCurrent` when nothing had to change, and MUST run its whole body inside `lock.withLock(timeout: lockTimeout)`, so the lock is held from the read through the renewal to the write.
- **switch-target**: Inside the lock, the target MUST be the record read through the vault whose name equals `account` and whose kind is `.oauth` with a non-nil `oauth`; otherwise it MUST throw `ClaudeAuthStoreError.noSavedLogin(name)`. A login is accepted whether it counts as marked or not, unless the caller passed `requiringMark: true` (`switch-requires-mark`). A setup token is never a target.
- **switch-noop-current**: When the target is already the live login (`target.account.isLogin(of:)` the identity the live login reports now, read inside the lock and not taken from any earlier read), the switch MUST ask the claim whether Claude Code's item holds its login. A token the target's record also holds settles it at once. When another account's record holds the login, the target MUST be installed like any other, held to the same mark and profile checks. Otherwise (`named`, `unrecorded` once it settles, or no login at all) the switch MUST answer `.alreadyCurrent` without renewing or writing. In doubt it MUST throw `changing`, or `currentLoginUnknown` when the item cannot be read.
- **switch-same-token**: When the target is `.sameToken`, the credential is already Claude Code's and only the account named is not. The switch MUST install the live credential with the target's account block, and MUST NOT renew it.
- **switch-login-unknown**: When the target is `.unknown`, the switch MUST throw `currentLoginUnknown` before anything is renewed or written: the target may be the current login, and the outgoing login could not be filed under a name. A `~/.claude.json` that cannot be read (`live-profile`) fails the switch with that error at the same point, whatever the target is, because the account it names is part of what a switch replaces.
- **switch-requires-mark**: `switchTo(account:requiringMark:renew:)` MUST default `requiringMark` to false, which is what every host's menu and `steno claude switch` use. With it true, a target that does not count as marked MUST be refused with `ClaudeAccountEngineError.notMarked(name)`, read from the same records as the target and under the same hold of the lock, after `switch-noop-current` and before anything is renewed or written. The engine holds no default of its own about marks: which switches ask for one is the command recipe's `switch-marked-default`.
- **switch-needs-profile**: A target with no `configAccount` MUST be refused with `ClaudeAuthStoreError.noSavedProfile(name)` before anything is renewed or written.
- **switch-renew-closure**: The `renew` parameter of `switchTo` MUST have the type `(@Sendable (ClaudeOAuthCredential) async -> ClaudeLoginRenewal)?`.
- **switch-renew-nil**: With `renew` nil the engine MUST renew through its own refresher every time, also when the saved access token still has hours left. Only a refresh proves the refresh token alive, and a login installed with a dead one reports "login expired" as soon as its access token lapses.
- **switch-claims-first**: Before the target is renewed, `switchTo` MUST claim the outgoing login (`login-claim`) and store it in its record when that is out of step, so that doubt ends the switch with no refresh token spent. `switchLiveLogin` MUST claim it again from the bytes it is about to edit, because a renewal takes seconds.
- **switch-doubt**: A switch MUST stop with `ClaudeLiveLoginError.changing` when the login does not hold still, and with `savedCopyNewer(name)` when the outgoing account's saved login is newer and holds none of the live tokens: the live one may then be another account's only copy. Claude Code's item and file stay as they were. An outgoing login whose refresh token another record holds is saved already, so nothing is filed and the switch goes ahead; that is the way out after a crash between the two writes. An outgoing account that was never saved is not saved by a switch, as before, so the switch writes over its login.
- **switch-keeps-held-login**: When the item already holds the login being installed, `switchLiveLogin` MUST leave the item alone and only write the account block.
- **switch-install**: After renewal the engine MUST call the live login's `switchLogin` with the outgoing identity, the records read, the renewed credential and the target's `configAccount`. The reference `switchLiveLogin` files the outgoing login's current pair into its record first, and a failure to file it stops the switch before anything is written.
- **switch-holds-owner**: When the login in Claude Code's item was shown to be another account's before the target was renewed, the install MUST be given that account's name. If no record holds the login at the item's last read before the write, the switch MUST throw `switchLoginMoved(holder:named:isNamedSaved:)` and file and write nothing: Claude Code has refreshed the login or another one has come in, and no record says which. The error MUST ask for a login with `claude` now, MUST say that the login in use may otherwise be saved under the named account and that the holder may need a new login too, and MUST NOT say to try again. It MUST ask for a save only when the named account has no saved login: when it has one, the app has nothing to save, and a sync, which knows nothing of the holder, can file the moved login there with no switch at all. The target's renewal is kept in its record. The proof lasts for this one call, as it does for one chain of autosave retries, and MUST NOT be stored: a real new login of the named account's looks the same and would be refused for good. A later call is back at `login-claim-limit`.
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
- **refresh-machine-login**: `refresh(itemKey:ensuringLifetime:)` never refreshes the saved login that is the machine-wide login: when the re-read record is short of the lifetime and is `.named` or `.sameToken` (`machine-login-match`), it throws `ClaudeAccountEngineError.machineLogin(itemKey)` and makes no refresher call, because that refresh token is shared with Claude Code's live login and single use. `token(itemKey:minimumLifetime:)` answers `.machineLogin` for it. A record with enough life left is returned as it is.
- **token-answer**: `token(itemKey:minimumLifetime:requiringMark:) async -> ClaudeTokenAnswer` MUST NOT throw and MUST answer `.token(String)`, `.machineLogin`, `.currentLoginUnknown`, `.notMarked`, `.noSuchItem`, `.unavailable` or `.lockUnavailable(String)`, the last with the lock error's text.
- **token-machine-login**: A saved login that is the machine-wide login, `.named` or `.sameToken`, MUST answer `.machineLogin`: its token is never handed out and its refresh token is never spent. One that is `.unknown` MUST answer `.currentLoginUnknown`, after `token-requires-mark` and however much life its access token has.
- **token-requires-mark**: `requiringMark` MUST default to false. With it true, a record that does not count as marked MUST answer `.notMarked`, decided from the same read as the token, after `token-machine-login` and before any refresh, so no refresh token is spent for it.
- **token-held**: A setup token, or a login whose access token passes the `fresh` rule for `minimumLifetime`, MUST answer `.token` with the held secret.
- **token-refresh**: A login with less than `minimumLifetime` left MUST be refreshed under the lock, and the refreshed access token answered.
- **token-reporting**: `tokenReporting(itemKey:minimumLifetime:requiringMark:) async -> ClaudeTokenResult` MUST give the same `answer` as `token`, which returns that answer alone, and MUST say in `isUnstored` whether the token came from a refresh whose new pair could not be stored. The saved login is then dead, and only the caller can tell the user. It is false for every other answer. It is a struct beside the enum, so a program that switches over `ClaudeTokenAnswer` needs no change.
- **token-unavailable**: An unknown item MUST answer `.noSuchItem`, but only from a complete read; after a partial one it answers `.unavailable` and the failure is logged (`complete-read-to-conclude`). A refresh that failed, a record with no token, or a vault that could not be read MUST answer `.unavailable`.

### Errors and ordering

- **engine-error-type**: `ClaudeAccountEngineError` MUST carry the cases `noSuchItem`, `noLogin`, `machineLogin`, `currentLoginUnknown`, `noSuchAccount`, `notMarked` and `markNotStored`; `noLogin` is a refresh of a login record that holds no login. `ClaudeLiveLoginError` is a type of its own, with the cases `changing`, `anotherAccounts`, `savedCopyNewer`, `nobodyNamed`, `savedForAnotherAccount`, `anothersLoginMoved` and `switchLoginMoved`, so a program that switches over `ClaudeAccountEngineError` needs no change; its texts name accounts and MUST hold no token. The lock's own errors (`timedOut`, `unavailable`) MUST reach the caller of every throwing operation unchanged, naming the lock path.
- **lock-timeout-never-runs**: When the lock cannot be taken, the switch or refresh MUST write nothing and MUST NOT call the refresher.
- **lock-release-on-failure**: A switch or refresh that throws MUST still release the lock.
- **lock-ordering**: A refresh MUST order its effects acquire, read, refresh, write, release; a switch MUST order them acquire, read, renew, write, release.
- **lock-reentrant**: Because the lock is re-entrant within a task tree, `refresh` MAY be called from inside `switchTo` without deadlocking.
- **engine-concurrency**: Two engines in one process, or in two processes, MUST serialize their switches and refreshes through the shared lock file.

## Appearance

Not applicable — this is a headless engine, not a visual component.

## States

Not applicable — this is a headless engine, not a visual component. The engine holds no state of its own between calls; every call reads the vault afresh, so there is no state machine to tabulate.

## Accessibility

Not applicable — this is a headless engine, not a visual component.

## Conformance Test Vectors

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
| engine-071 | outranking-list, child-environment | A parent environment with the pin, every name of `outrankingLogin`, `LANG`, `ANTHROPIC_BASE_URL`, `CLAUDE_CODE_OAUTH_REFRESH_TOKEN` and `CLAUDE_CODE_OAUTH_SCOPES` | The pin and every listed name are gone; the other four are kept |
| engine-072 | login-window-environment | The login window's script run by `/bin/sh` with the pin, names from every group of `outrankingLogin` and the two variables `claude auth login` signs in with set, its command printing the environment | None of the pin and the listed names is there; the two sign-in variables and an unrelated one still are |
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
| engine-093 | switch-holds-owner | The file names A and the item holds B's saved login: a switch to A and to C, with B's login refreshed during the renewal and during the install's wait, with A saved and, for the switch to C, not | `switchLoginMoved(holder: B, named: A)`, asking for a save only when A isn't saved; B's new login still in the item, A's record without it, the renewal stored |
| engine-094 | sync-live-login, unnamed-copy-dropped | A sync with an unnamed copy of the live login, the saved pair equal and older; the same key in the other keychain | The deleted record is named and left out of `applied(to:)`; the other stays |
| engine-095 | sync-live-login | `applied(to:)` over an item under a bare name that holds a login and a setup token | Only the login is replaced |
| engine-096 | save-login-claim, auth-store-autosave-retry | An autosave refused because B's record holds the login, then B's login refreshed between retries, more than two minutes after the change of login or with none, and with and without another failure in between; then a new login and a save the person asks for | `anothersLoginMoved`, shown once, for as long as it is retried, and nothing saved under A; saved |
| engine-097 | auth-store-retry-end, auth-store-login-state | The login check fails from the start or during the retries | Retried until saved |
| engine-098 | auth-store-retry-end | The file names A with no login in the item and `claude` logged out: the login comes within two minutes; it never comes | Saved, no error shown; ended after a few tries, no error |
| engine-099 | auth-store-login-state | A stand-in for `claude` that prints each answer with exit 0 and 1, prints nothing, prints no such field, hangs, and is missing | Logged in; logged out; could not be told for the rest |
| engine-100 | auth-store-autosave-retry | The file goes from B to A while the item holds B's saved login, and A's login lands at once and after 90 seconds, with and without another failure or a save the person asks for in between | `anotherAccounts(holder: B, named: A)`; saved under A by the next retry, which ends them |
| engine-101 | auth-store-autosave-retry | Reloads while a refused autosave waits, one of them with a read that fails; then the login is saved, or Claude Code is logged out | The refusal after each, and the read's failure while it lasts; no error |
| engine-102 | auth-store-retry-end, auth-store-autosave-retry | Within two minutes of a change of login, a refused autosave waits and `claude` is logged out in a terminal, noticed by a reload or by a retry; then it is logged in again, first with the same refusal and then with the login (`testARefusalIsNotShownWhileClaudeCodeIsLoggedOut`) | No error while logged out, and still retried; the refusal again; saved |
| engine-103 | auth-store-retry-end | A retry fails for the reason already shown while the store's own logout runs (`testARetryThatFailsDuringALogoutLeavesNoErrorBehind`), or while the reload that finds `claude` logged out waits for its answer (`testARetryThatFailsDuringTheReloadThatEndsItLeavesNoErrorBehind`) | No error, no retry left |

Vectors are for accounts with one saved record unless the row says otherwise.

## Edge Cases

- **Empty vault** (listing, MUST): `listing()` returns an empty account list and the live identity; it does not throw.
- **Unknown item** (reveal, MUST): `revealToken` returns nil and `refresh` throws `noSuchItem`; `token` answers `.noSuchItem`.
- **Empty name or token** (SHOULD): the engine does no check of its own on `name` or `token`; the in-process transport validates them before calling, per the design's `save_token` row. The sibling command recipe owns that wording.
- **Boundary lifetime** (MUST): expiry exactly `now + ensuringLifetime` is fresh; one second less refreshes.
- **A partly readable vault** (MUST): `complete-read-to-conclude` says which operations fail. Unmarking an account whose setup token could not be read therefore fails and names the keychain's error, instead of saying the account is no longer marked.
- **Vault failure** (MUST): `listing`, `revealToken`, `accountName(holdingToken:)`, `saveToken`, `saveLogin` and `forget` propagate the vault's error; `ClaudeAuthStore` catches it, sets `lastError` and, for a reveal, returns nil, as it does today.
- **Refresher failure** (MUST): the record is unchanged and the error propagates; the refresh token's state is the refresher error's `leftTokenUntouched`.
- **Renewal store fails** (MUST): a renewed credential that cannot be saved is logged and still installed, because the renewer already voided the saved one.
- **Lock timeout or unopenable lock** (MUST): the lock's error reaches the caller and nothing is written; a nil renewal and a closure renewal behave the same.
- **Concurrent switch and refresh** (MUST): they serialize through the lock. In-process busy refusal stays in `ClaudeAuthStore`; the engine itself has none.
- **Nested refresh inside a switch** (MUST): runs without waiting on itself because the lock is re-entrant.
- **Cancellation** (SHOULD): the engine has no cancellation handling of its own, and the design names none.
- **A mark removed while a start is under way** (MUST): `token` with `requiringMark` reads the mark under the lock, so an unmark that came first stops it. One that comes after the token was handed out stops the next start only.
- **A second write that fails** (MUST): an account with a login and a setup token takes two writes. When the second throws, the error reaches the caller and the first stays written; the same call again finishes it.
- **A leftover copy** (MUST): a file-keychain or legacy copy of a forgotten account may bring the account back into the list, as today, but never marked.
- **Offline** (MUST): a refresher whose request never left the Mac reports an untouched refresh token, so a switch installs the saved credential; a lost reply is uncertain and stops the switch.
- **A login being written** (MUST): `login-claim-settle` waits for it. Claude Code can still write between the last look and the engine's own write; the lock is not Claude Code's, so that gap of milliseconds stays.
- **A name that stays wrong past the wait** (MUST): `login-claim-limit`. The usual way there, a crash during a switch, is caught as long as the renewed target could be saved, because its record then holds the token.
- **An unreadable live item** (MUST): a saved login is neither refreshed nor handed out until it can be read, whoever the file names. A setup token still is. A switch could never go through then, since it edits that item; it now stops before renewing.
- **Machine-wide login** (MUST): `token` answers `.machineLogin` and `refresh` throws `machineLogin`; neither spends its refresh token (`refresh-machine-login`).

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `vault` | `any ClaudeAccountVault` | `ClaudeKeychainVault()` | The saved-account store |
| `liveLogin` | `any ClaudeLiveLogin` | `ClaudeMachineLogin()` | Claude Code's login on this Mac |
| `refresher` | `any ClaudeCredentialRefresher` | `ClaudeOAuthRefresher()` | The token endpoint |
| `lock` | `any ClaudeCredentialLocking` | `ClaudeCredentialLock()` | The cross-process lock |
| `lockTimeout` | `Duration` | `.seconds(30)` | How long a switch or refresh waits for the lock |
| `now` | `@Sendable () -> Date` | `Date.init` | The clock for the `fresh` rule |
| `renew` (per call) | optional closure | `nil` | The host's renewal for `switchTo`; nil means the engine renews |

## Deep Linking

Not applicable: the engine is a library with no URL entry point.

## Localization

The engine's user-facing text is hardcoded English in `ClaudeAuthStoreError` and the lock errors; it does no localization.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (literal) | "“\(name)” has no saved login to switch to — only a long-lived token, which bills against the account but can't sign this Mac in as it." | `noSavedLogin` |
| none (literal) | "\(name) is not marked for unattended use." | `notMarked` |
| none (literal) | "Couldn't tell whether \(itemKey) is the login Claude Code uses on this Mac, so it was neither refreshed nor handed out. Either ~/.claude.json names no account or Claude Code's login couldn't be read. Try again; if it goes on, log in with `claude`." | `currentLoginUnknown` |
| none (literal) | "Couldn't read ~/.claude.json, so there is no telling who Claude Code is logged in as. Claude Code may have been writing it: try again." | `ClaudeLoginIdentity.ConfigError.unreadable`. It names no app, because a command that relays to one has no configuration to ask |
| none (literal) | "\(count) saved login(s) are still in the login keychain, because they couldn't be moved: \(keys). Allow access when macOS asks, or delete them in Keychain Access." | A login left in the file-based keychain |
| none (literal) | "Claude Code was changing its login while it was being read, so its login was left as it was. Try again in a moment." | `ClaudeLiveLoginError.changing` |
| none (literal) | "Claude Code holds the login saved as “\(holder)”, but ~/.claude.json names “\(named)”, so nothing was saved. Switch to “\(holder)”, or log in with `claude`, then try again." | `anotherAccounts`; "no account" in place of an empty name, "another account of that name" when the two are equal, and "Log in with `claude`" alone when the holder was saved without its profile, because no switch to it can work |
| none (literal) | "Claude Code holds an earlier login than the one saved as “\(name)”, and it may be another account's, so neither was replaced. Log in with `claude`, then try again." | `savedCopyNewer` |
| none (literal) | "~/.claude.json names no account, and another login is already saved as “\(name)”, so it was not replaced. Log in with `claude`, or forget “\(name)”, then try again." | `nobodyNamed` |
| none (literal) | "The login already saved as “\(name)” belongs to another account of that name, so it was not replaced. If you no longer need it, forget the saved login “\(name)”, then try again." | `savedForAnotherAccount` |
| none (literal) | "Claude Code held the login saved as “\(holder)” while ~/.claude.json named “\(named)”, and that login has changed since, so it was left as it was. Log in with `claude`, then save that login, before you switch accounts, or a login could be saved under the wrong one." | `anothersLoginMoved`; the name is worded as for `anotherAccounts` |
| none (literal) | "Claude Code held the login saved as “\(holder)” while ~/.claude.json named “\(named)”. That login has changed since, so the account was not switched. Log in with `claude` now, or the login in use may be saved under “\(named)”. “\(holder)” may need a new login too." | `switchLoginMoved`; "Log in with `claude` now, then save that login, or …" when the named account has no saved login; the name is worded as for `anotherAccounts`, and the second time "the wrong account" when it is empty or the holder's |
| none (literal) | "Nothing is saved for \(name)." | `noSuchAccount` |
| none (literal) | "Couldn't change whether \(name) may run unattended: the keychain did not keep the change." | `markNotStored` |
| none (literal) | "“\(name)” was saved without its Claude Code profile, so switching to it would leave Claude Code naming the wrong account. Log in as \(name) with `claude` once to save it again; you're still logged in as before." | `noSavedProfile` |
| none (literal) | "The saved login for “\(name)” no longer works — it was signed out or refreshed elsewhere. Log in as \(name) with `claude` to save it again; you're still logged in as before." | `savedLoginSpent` |
| none (literal) | "Couldn't confirm the saved login for “\(name)” still works (\(reason)). You're still logged in as before — try the switch again." | `renewalUncertain` |

## Accessibility Options

Not applicable: the engine has no visual output.

## Feature Flags

Not applicable: no flag is read in the design or the reference code.

## Analytics

Not applicable: the engine emits no events.

## Privacy

- **Data collected**: Saved credentials: access and refresh tokens, setup tokens, the account email and uuid, and the account block from `~/.claude.json`.
- **Storage**: In the vault (the keychain), the unattended mark included, in the record it belongs to; the engine keeps nothing beyond a call.
- **Transmission**: A refresh sends the refresh token to the token endpoint through the refresher, over the foundation framework's `ClaudeTokenRefresher`; nothing else leaves the Mac.
- **Retention**: A record lives until `forget` deletes it. `ClaudeAccountRecord` carries only the revealable token's length, never the secret.

## Logging

The engine logs through the SDK's logger, as `ClaudeAuthStore` does today, with account names public and no secret.

| Event | Level | Message |
|-------|-------|---------|
| Renewer unreached | error | `accounts: renewer unreachable; installing <name> as saved` |
| Renewal not stored | error | `accounts: renewed <name> but couldn't store it (<error>); installing it anyway` |
| Renewal failed, token untouched | error | `accounts: couldn't renew <name> (<reason>); installing it as saved` |
| Sync skipped, whose login unsure | error | `accounts: left <item key> out of step with Claude Code's login: <reason>` |
| Sync skipped, partial read | error | `accounts: left <item key> out of step with Claude Code's login, not every saved account could be read: <error>` |

## Platform Notes

- **SwiftUI**: The engine has no UI. A SwiftUI app holds it behind an `@Observable` or `ObservableObject` model that calls the async methods from a `Task`, as `ClaudeAuthStore` does with `@MainActor` state and Combine.
- **Compose**: Hold the engine in a `ViewModel` and call it from `viewModelScope`; suspend functions replace `async throws`, and a sealed class replaces `ClaudeTokenAnswer`.
- **React/Web**: A browser has no Keychain or `flock`, so a port is a server-side or desktop-shell service. Use `async` functions and a `Promise`; a lock needs a file lock or a database row lock.
- **AppKit / UIKit**: `AgenticDeveloperHubSDKMacOS` re-exports the engine, and `ClaudeAuthStore` (`@MainActor`, AppKit, Combine) is the UI layer; the engine's source files are the ones moved under `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/` plus `ClaudeAccountEngine.swift`, `ClaudeAccountVault.swift`, `ClaudeCredentialLock.swift`, `ClaudeCredentialPrecedence.swift`, `ClaudeAccountEngineError.swift`, `ClaudeLiveLoginClaim.swift` and `ClaudeLiveLoginAccess.swift`.
- **WinUI 3**: Write the engine as a plain .NET class library (no WinUI reference) with `async Task<T>` methods and interfaces `IClaudeAccountVault`, `IClaudeLiveLogin`, `IClaudeCredentialRefresher` and `IClaudeCredentialLocking`. Use `Windows.Security.Credentials.PasswordVault` or the Credential Locker for the vault, `System.Text.Json` for records, `HttpClient` for the refresher, and a named `Mutex` or a `FileStream` opened with `FileShare.None` and polled every 25 ms against a `CancellationToken` for the lock. Model the outcomes as a `record` or an abstract class with sealed subclasses (`ClaudeTokenAnswer`, `ClaudeLoginRenewal`). The XAML view model implements `INotifyPropertyChanged` and calls the engine from the UI thread's `DispatcherQueue`; `ObservableCollection<ClaudeAccountRecord>` holds the listing.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/` | confirmed (4.0.0) |

## Design Decisions

**Decision**: The engine is a new target below the macOS target, depending only on the foundation framework (`AgenticDeveloperHubSDK`), not on Core.
**Rationale**: A process with no UI (`stenographerd`, `steno`, `claude-accounts`) must link the logic without AppKit. The lowest tier that can hold it is a new abstractr tier, and the macOS target re-exports it so current callers compile unchanged. It stays off Core so a host links it without Core's Stenographer identity: what it needs from below (`ClaudeOAuthCredential`, `ClaudeCredentialKind`, `ClaudeTokenRefresher`, `CommandRunner`, `BlockingWork` and the account wire types in `ClaudeAccountsWire`) lives in the foundation framework, which Core re-exports.
**Approved**: pending

**Decision**: Renewal stays the host's; the engine is handed a closure, and with nil it renews itself.
**Rationale**: The app's renewal goes to the daemon, the in-process case has no daemon. The outcome mapping moved unchanged so both paths protect the single-use refresh token the same way. The nil path expressing its result as a `ClaudeLoginRenewal` is inferred from "moved unchanged", not stated by the design.
**Approved**: pending

**Decision**: A value read before the lock is never trusted.
**Rationale**: Another process may have refreshed the same single-use token while this one waited, so `refresh` re-reads inside the lock and skips the network when the fresh rule is already met.
**Approved**: pending

**Decision**: The `fresh` rule is `expiry - now >= lifetime`, with an unknown expiry counted as fresh.
**Rationale**: It is the daemon's `fresh` rule in `ClaudeAccountService` (which refuses when `expiry - now < floor`); unknown expiry avoids spending a refresh token on a guess, as `ClaudeTokenRefresher.isAccessTokenUsable` does.
**Approved**: pending

**Decision**: `token` never hands out the machine-wide login and never spends its refresh token.
**Rationale**: Its refresh token is shared with Claude Code's live login and is single use, so only Claude Code may spend it; `ClaudeAccountService.machineLoginReason` states this for the daemon.
**Approved**: pending

**Decision**: Phase 2 risk: the app's switch holds the lock, then asks the host to renew; if the daemon's renewal also takes the lock, it waits on the app.
**Rationale**: The lock is re-entrant only within one task tree, not across processes. Phase 2 must renew inside the holder, or have the daemon renew without the lock while the app holds it for that call. Phase 1 does not resolve it.
**Approved**: pending

**Decision**: The mark is a field of the saved record, and a record from outside the protected keychain arrives without it.
**Rationale**: The owner's rule is that only the signed tool can change the mark. A file or a preference could be edited by any process; the protected keychain cannot, but the file-based one can, and the store still takes records in from there.
**Approved**: pending

**Decision**: Each record holds its own mark, `mark` and `unmark` set every record under the name, and a changed credential clears the mark.
**Rationale**: The owner decided it in the claude-accounts-unattended contract (Q6, Q7 and Q8). A mark on one record then never vouches for a credential the owner had not saved when marking. A build that drops the mark leaves an account that has to be marked again, which the owner accepted.
**Approved**: yes

**Decision**: The engine checks a mark only when a caller asks it to (`requiringMark`), and has no rule about when to ask.
**Rationale**: The same engine serves a host's menu and `steno claude switch`, which take any saved login. The check is still the engine's, because only it reads the record and acts on it under one hold of the lock.
**Approved**: pending

**Decision**: Which record is the current login is decided by the account named and by the tokens held, and doubt counts against spending.
**Rationale**: The identity alone fails open. `~/.claude.json` can name nobody, or be half written while Claude Code rewrites it, and a login saved then carries no identity to match later. Refreshing such a record spends the token Claude Code is about to use and signs the Mac out, with nobody watching. Reading the live item costs one run of `security` per question, so the listing, which is drawn, does not ask.
**Approved**: pending

**Decision**: Whose login the item holds is shown by a saved token or by a second look, and doubt changes nothing.
**Rationale**: The sync, the switch and the save each went by the name in `~/.claude.json`, and a name read between Claude Code's two writes filed one account's login over another's. The wait costs two seconds when a token is new, about three times a day for a login Claude Code refreshes, and nothing otherwise. The case it cannot see needs a call to Anthropic with the token, which the engine does not make.
**Approved**: pending

**Decision**: A newer saved login goes into Claude Code's item only over a pair with the same refresh token.
**Rationale**: That write was made for logins several Macs shared through iCloud Keychain: another Mac's refresh voided this one's pair. Logins are kept on one Mac now. An earlier pair with other tokens may be an account saved nowhere, and the cost of leaving it is one login with `claude`: until then a save of the account and a switch away from it are refused (`savedCopyNewer`).
**Approved**: pending

**Decision**: The listing stays partial and says so; everything that acts or concludes needs a complete read.
**Rationale**: The app draws the listing, and hiding every account because iCloud Keychain did not answer would be worse than drawing the rest. A command that answers "not marked", "not saved" or "no such account" states a fact about all the records, so it needs them all.
**Approved**: pending

**Decision**: A switch with no host renewer always spends a refresh.
**Rationale**: It is what the code does and says why; this recipe had said it renewed only an unusable access token.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | security |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | passed | security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | security |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The engine separates the logic from the UI and the keychain by tier and by four injected seams, so that check passes. Test coverage is partial: `engine-032` and the `renewal-*` vectors are traced to the reference code and name no test. Storage stays in the keychain through the vault and logs carry names but no secret. Token lifecycle passes: refresh is serialized and written before release, and neither `refresh` nor `token` spends the machine-wide login's refresh token (`refresh-machine-login`). Timeout handling is partial: the lock wait is bounded by `lockTimeout`, but the refresher's own 15 s timeout belongs to the foundation framework's `ClaudeTokenRefresher` and the engine adds none. The error strings are hardcoded English, so the hardcoded-strings check fails.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 4.0.0 | 2027-01-01 | Mike Fullerton | The list of variables that make Claude Code use another account is complete for claude 2.1.358: gateways, handed-over credentials, host apps and account labels; the app's children and the login window also lose a named profile and a federation rule |
| 3.0.0 | 2026-12-31 | Mike Fullerton | One answer to which saved record is the Mac's current login, partial keychain reads reported, and no arguments in a timed-out command's error; a token says when the refresh behind it could not be stored; a listing says when it could not read who is logged in; one list of the variables Claude Code prefers to the token or that turn it off, used by the app's children and the login window; one check of whose login Claude Code's item holds before a sync, a switch or a save files it or writes over it; a save never replaces another account's login, a login saved while nobody was named moves to its account, a sync says which records it deleted, and a failed autosave is tried again |
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-30 | Mike Fullerton | The unattended mark in the saved record: where it is kept, how it is set, what drops it; switchTo and token can require it; saveLoginReporting; a switch with no host renewer always renews, as the code does |
| 1.2.0 | 2026-12-30 | Mike Fullerton | A failed read of the live login is worded without the output of the keychain tool |
| 1.1.0 | 2026-12-07 | Mike Fullerton | The engine depends on the foundation framework, not Core; accountName(holdingToken:) names the saved account a token belongs to, under the lock |
| 1.0.1 | 2026-12-06 | Mike Fullerton | Code exists: implementation claimed; refresh never spends the machine-wide login's token (throws machineLogin), settling the NEEDS REVIEW marker; token lifecycle passes |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation, written from the phase 1 design before the code exists |
