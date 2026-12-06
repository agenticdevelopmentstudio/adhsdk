# Claude account manager, phase 1 — plan

Design: `2026-12-06-claude-account-manager-phase-1-design.md` (same folder).
No tests and no code review run in this phase. Tests are written and left for
phase 4. Builds use `~/Library/Developer/Xcode/DerivedData/AgenticDeveloperHubSDK-claude-account-manager-phase-1`.

Paths below are relative to the adhsdk worktree root. `SDK` stands for
`packages/apple/AgenticDeveloperHubSDK`.

Recipe scope (`cookr scope`): both new directories are new code under no root
today, so they are adopted as roots in group `foundation/claude-accounts`.
The minimum is three new recipes (engine, lock, command). Further up, the Core
wire recipe `foundation.sessions.wire.claude-account-request-dt-os` moves,
because `ClaudeAccountRequestDTOs.swift` gains the named-instance sentence. No
siblings change.

### Task 1: Recipes scoped and written before the code

**Depends on:** none
**Files:**
- Modify: `.cookr.json`
- Create: `cookbook/foundation/claude-accounts/`
- Modify: `cookbook/index.json`

Steps:

1. Run `cookr adopt` for the two roots.
2. Run `cookr prompt extract` for `claude-account-engine`,
   `claude-credential-lock` and `claude-accounts-command`, written from the
   design, since the code does not exist yet.
3. Dispatch Sonnet writer subagents, then a verify pass.
4. Run `cookr implements … --planned` for each recipe.

### Task 2: Keychain proof

**Depends on:** none
**Files:**
- Create: `docs/planning/claude-account-manager-keychain-proof/prove.py`
- Create: `docs/planning/claude-account-manager-keychain-proof/writer.swift`
- Create: `docs/planning/claude-account-manager-keychain-proof/reader.swift`
- Create: `docs/planning/claude-account-manager-keychain-proof/proof.entitlements`

Steps:

1. Build the writer and reader with `swiftc`, outside any bundle.
2. Sign them as team K2NA732JAX with the access-group entitlement, trying:
   - no profile;
   - an embedded Info.plist;
   - the team profile;
   - the ad-hoc control.
3. Write, read and delete on scratch service `claude-accounts-keychain-proof`.
4. Record the commands and output with `devcontract note --phase 1`.

### Task 3: Targets, tiers and the file move

**Depends on:** none
**Files:**
- Modify: `SDK/project.yml`
- Modify: `.abstractr.json`
- Create: `SDK/ClaudeAccounts/` (git mv of the nine UI-free files)
- Create: `SDK/ClaudeAccounts/ClaudeLoginRenewal.swift`
- Create: `SDK/ClaudeAccounts/ClaudeAuthStoreError.swift`
- Modify: `SDK/macOS/Features/ClaudeAccounts/ClaudeAuthStoreDelegate.swift`
- Create: `SDK/macOS/Features/ClaudeAccounts/ClaudeAccountsReExports.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Engine/` (git mv of the four macOS tests)

Steps:

1. Add the targets `AgenticDeveloperHubSDKClaudeAccounts`,
   `AgenticDeveloperHubSDKClaudeAccountsCLI` and
   `AgenticDeveloperHubSDKClaudeAccountsTests`, plus a scheme and the
   aggregate entries.
2. The macOS target depends on the engine.
3. Add the `apple-claudeaccounts` and `apple-claudeaccountscli` tiers.
4. Run `cc-xcgen` and `abstractr check`.

### Task 4: The cross-process lock

**Depends on:** Task 3
**Files:**
- Create: `SDK/ClaudeAccounts/ClaudeCredentialLock.swift`

Steps:

- `ClaudeCredentialLocking` protocol.
- `ClaudeCredentialLock` with flock, a deadline poll, re-entrancy through a
  TaskLocal, and errors naming the path.

### Task 5: The engine

**Depends on:** Task 4
**Files:**
- Create: `SDK/ClaudeAccounts/ClaudeAccountEngine.swift`
- Create: `SDK/ClaudeAccounts/ClaudeAccountVault.swift`
- Create: `SDK/ClaudeAccounts/ClaudeAccountEngineError.swift`
- Modify: `SDK/ClaudeAccounts/ClaudeSavedAccount.swift` (public `Located` init)

Steps:

- The vault and live-login protocols and their live implementations.
- `listing`, `revealToken`, `saveToken`, `saveLogin` and `forget`.
- `switchTo` and `refresh` under the lock.
- `token`.

### Task 6: `ClaudeAuthStore` calls the engine

**Depends on:** Task 5
**Files:**
- Modify: `SDK/macOS/Features/ClaudeAccounts/ClaudeAuthStore.swift`

### Task 7: Named-instance refusal to Core

**Depends on:** none
**Files:**
- Modify: `SDK/Core/Sessions/Wire/ClaudeAccountRequestDTOs.swift`

### Task 8: The command library

**Depends on:** Task 3, Task 7
**Files:**
- Create: `SDK/ClaudeAccountsCLI/ClaudeCommand.swift`
- Create: `SDK/ClaudeAccountsCLI/ClaudeCommandProgram.swift`
- Create: `SDK/ClaudeAccountsCLI/ClaudeAccountsPresentation.swift`
- Create: `SDK/ClaudeAccountsCLI/ClaudeTerminal.swift`
- Create: `SDK/ClaudeAccountsCLI/ClaudeShellInit.swift`
- Create: `SDK/ClaudeAccountsCLI/ClaudeAccountsTransport.swift`
- Create: `SDK/ClaudeAccountsCLI/ClaudeCLIOutput.swift`

### Task 9: The in-process transport

**Depends on:** Task 5, Task 8
**Files:**
- Create: `SDK/ClaudeAccountsCLI/ClaudeInProcessTransport.swift`

### Task 10: Build the targets

**Depends on:** Task 6, Task 9
**Files:**
- Modify: `SDK/project.yml` (only if the build shows a missing dependency)

Steps:

1. Run `xcodebuild build` for the `AgenticDeveloperHubSDKClaudeAccounts` scheme
   and for the macOS framework, then `build-for-testing` for the new bundle.
2. Fix until green.

### Task 11: Lock tests

**Depends on:** Task 10
**Files:**
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Lock/ClaudeCredentialLockTests.swift`

### Task 12: Engine tests and fakes

**Depends on:** Task 10
**Files:**
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Support/ClaudeAccountsFakes.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Engine/ClaudeAccountEngineTests.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Engine/ClaudeAccountEngineLockingTests.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Engine/ClaudeAccountEngineRefreshTests.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/Engine/ClaudeAccountsSourceRulesTests.swift`

### Task 13: Command tests, moved and new

**Depends on:** Task 10
**Files:**
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/CLI/ClaudeCommandTests.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/CLI/ClaudeCommandProgramNameTests.swift`
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/CLI/ClaudeCommandLibraryRulesTests.swift`

### Task 14: Transport tests

**Depends on:** Task 12
**Files:**
- Create: `SDK/Tests/AgenticDeveloperHubSDKClaudeAccountsTests/CLI/ClaudeInProcessTransportTests.swift`

### Task 15: Tests compile, recipes current

**Depends on:** Task 1, Task 11, Task 13, Task 14
**Files:**
- Modify: `cookbook/index.json`

Steps:

1. Run `cc-xcgen`, then `build-for-testing` (the bundle compiles; it is not run).
2. Move the planned claims to real ones.
3. Bump the changed recipes.
4. Run `cookr check --branch` and validate.
