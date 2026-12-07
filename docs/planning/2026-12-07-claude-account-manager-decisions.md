# Claude account manager: decisions and why (adhsdk side)

Contract `claude-account-manager` (project `stenographer`). The decisions file
(`notes.md` of the contract) is the authority for the why; this keeps the ones
that concern adhsdk, with what was rejected. Reference for the result:
`../architecture/claude-accounts.md`. The pre-code phase 1 design is
`2026-12-06-claude-account-manager-phase-1-design.md`; where it differs from the
code, the code and this note win (see the list at the end).

## Goal

Move the saved-Claude-account engine, the credentials lock and `steno claude`'s
command logic from Stenographer into adhsdk so adtoolkit's `claude-accounts` CLI
and Stenographer run the same code.

## Decisions

1. **The engine is its own framework, in a new abstractr tier.**
   `AgenticDeveloperHubSDKClaudeAccounts` (`ClaudeAccounts/`, tier
   `apple-claudeaccounts`); the UI-free keychain files were `git mv`d out of
   `macOS/Features/ClaudeAccounts`, plus `ClaudeLoginRenewal` and
   `ClaudeAuthStoreError`. The macOS target re-exports it
   (`@_exported import` in `ClaudeAccountsReExports.swift`).
   Why: the lowest tier that can hold it, history kept, no caller churn
   (`PartnerController` and Stenographer compile unchanged).
   Rejected: leaving it in the macOS target (links AppKit, so a daemon or the
   standalone CLI could not link it) and editing every caller.

2. **The command library is a second framework.**
   `AgenticDeveloperHubSDKClaudeAccountsCLI` (tier `apple-claudeaccountscli`).
   The entry point is `ClaudeCommandRun.run(...) -> Int32`;
   `ClaudeCommandProgram` carries the name, shell function, command words,
   env-variable names and the relaying app's name (nil = in-process).
   `StenoDaemonError` became `ClaudeAccountsTransportError` with the same
   messages (`unreachable` takes the service name; Stenographer passes "the
   Stenographer daemon").
   Why: no DaemonKit or Stenographer type in the library, and the `steno`
   wording stays byte for byte. The proof is the 20 `ClaudeCommandTests` moved
   from Stenographer at `28c87fc`, whose diff touches only imports, the program
   value, the entry point and type names; no expected string changed.

3. **The lock is `flock(2)` on a file named for the shared store.**
   `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock`;
   directory on demand, file 0600, `O_CLOEXEC`; polled `LOCK_NB` every 25 ms to a
   deadline (30 s default); `.timedOut` and `.unavailable` name the path;
   re-entrant per task tree through a `TaskLocal` so `refresh` can run inside
   `switchTo`.
   Why: the app, stenographerd, `steno` and `claude-accounts` all run unsandboxed
   as the user and reach that folder; it is named for the store, not Stenographer,
   since `claude-accounts` runs without it; the kernel frees an `flock` when its
   holder dies, so a crash never wedges it; polling keeps a waiter cancellable.
   Later fix: re-entrancy ends when the hold ends, so a `Task {}` that outlives
   the lock cannot skip it (`86ddb8e`).

4. **The engine never refreshes, or hands out, the machine-wide login.**
   `refresh` throws `ClaudeAccountEngineError.machineLogin` and `token` answers
   `.machineLogin`.
   Why: its refresh token is shared with Claude Code's live login and is single
   use (the daemon's `machineLoginReason` rule).

5. **Every engine operation, reads included, runs under the lock** (`8601ef7`,
   `1dfea83`). Why: `vault.all()` writes (it settles records into their home
   keychain location and splits legacy items), so an unlocked read could put back
   a copy read before another process's refresh and overwrite a fresh pair with a
   spent one. Save and forget take it so a refresh that already read an item
   cannot write a forgotten credential back.

6. **A switch's renewer must never take the lock.** The app's switch holds the
   lock and then asks its host to renew; if stenographerd's renewal also took it,
   it would wait on the app until a timeout failed the switch. Found in the
   phase 1 design and written into `ClaudeAccountEngine.Renewer` and
   `ClaudeInProcessTransport.renew` (`99efc52`); `ffe77f7` let the in-process
   transport take a renewer. An in-process switch always renews its target
   (`5d1dd33`), because only a refresh proves the refresh token alive.

7. **A refreshed pair is kept when storing it fails** (`a500327`): the refresh
   already spent the old refresh token, so the error is logged and the fresh pair
   is returned or installed anyway.

8. **Wire wording both ends compare on stays in Core.**
   `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)` sits beside
   `noCustodianReason`; the moved tests and Stenographer's XPC transport use it.

9. **`now` is a `@Sendable () -> Date`**, not a `Date`, so `usage --loop` counts
   each tick against the time it draws. **`ClaudeInProcessTransport.send(encoded:using:)`
   takes the caller's `JSONDecoder`** so the library names no Stenographer type
   (Stenographer passes `StenographerWire.decoder()`). Cross-module access the
   move needed: `ClaudeLoginIdentity.init(email:uuid:)` and
   `ClaudeAuthCLI.childEnvironment` became public.

10. **`ClaudeAuthStore` is a thin UI over the engine.** It calls the engine for
    reload, reveal, save, save-login, forget and switch and keeps no `SecItem` or
    keychain-store call. Its switch renewer captures the main-actor store and hops
    back to the main actor to reach the host, because the host existential is not
    Sendable.

11. **The keychain proof decided how `claude-accounts` ships.** A bare
    team-signed binary outside any bundle cannot use a keychain access group
    (SIGKILL before `main`, amfid "No matching profile found"); a binary inside
    its own minimal `.app` with `Contents/embedded.provisionprofile` can, also
    when run through a symlink. So `claude-accounts` must ship its executable in a
    profile-carrying bundle and symlink it onto PATH (done on the adtoolkit side),
    or ask a bundled process over XPC. Also found: the wildcard team profile
    accepted an explicit `kSecAttrAccessGroup`, contrary to a comment in
    Stenographer's entitlements. Scripts and the full output are in
    `claude-account-manager-keychain-proof/` (not shipped).

12. **Core decoupling (PR #112).** The standalone app embedded
    `AgenticDeveloperHubSDKCore`, the last carrier of Stenographer's bundle
    identifier, because the account targets used Core's five `Sessions.ClaudeAccount*`
    DTOs. They moved down into the SDK tier as `ClaudeAccountsWire` with Core
    keeping the `Sessions.` names as typealiases; both account targets dropped
    their Core dependency. Why: no Stenographer identity inside `claude-accounts`,
    and the wire format is untouched so Stenographer compiles unchanged.
    Rejected: loosening the adtoolkit check that no Stenographer path or id appears
    in the tool (the owner chose a code change over loosening it), and renaming the
    types (every caller spells `Sessions.`).

13. **A host must name its fingerprints file** (`fe7cc29`).
    `ClaudeCommandProgram.accountFingerprintsPath` has no default. With a nil
    default a host that kept the old initializer compiled cleanly and silently lost
    the pinned token's account. Recipe `claude-accounts-command` went to 2.0.0.

14. **The standalone command names a pinned token through the transport**
    (`0284304`). It has no fingerprints file, so `which` called every pinned token
    unrecognized and `doctor` the same. `ClaudeAccountsTransport.owner(ofToken:)`
    (default `.unknown`, so Stenographer's XPC transport and fakes compile
    unchanged) is answered in-process by `engine.accountName(holdingToken:)`.
    Rejected: letting the terminal read the keychain (it must stay out of it) and
    saying "unrecognized" without a lookup (a claim nobody checked).

## Where the phase 1 design differs from the code

- The engine depends on `apple-adt` only, not `apple-core` (decision 12).
- The engine's API grew `refreshReporting`, `accountName(holdingToken:)`,
  `ClaudeTokenAnswer.noSuchItem` and `.lockUnavailable`.
- `ClaudeCommandProgram` has `accountFingerprintsPath`; `now` is a closure.
- Reads and saves take the lock (decision 5); the design said only switch and
  refresh did.

## Provenance

`notes.md` of contract `claude-account-manager` (phase 1 and phase 3 entries) and
commits `83aa34a8a..4cbb39c11` (PR #107) and `7be57f4bb..58b6a2f1f` (PR #112).
