
`ClaudeCredentialLock` is the cross-process lock that makes two processes safe when both change saved Claude accounts. The menu-bar app, stenographerd, `steno` and `claude-accounts` all run as the user, unsandboxed, so all of them can reach the same lock file. Whoever holds the lock is the only process that switches the machine-wide login or refreshes a saved credential.

It is a type of its own in the new `AgenticDeveloperHubSDKClaudeAccounts` framework target, in `ClaudeAccounts/ClaudeCredentialLock.swift`. The engine (`adhsdk.ingredient.foundation.claude-accounts.claude-account-engine`) takes it through the `ClaudeCredentialLocking` protocol and holds it for `switchTo` and `refresh`, and a refresh that `token` makes also runs under it. The credential it protects is the one described in [adhsdk.ingredient.foundation.claude-accounts.claude-o-auth-credential](cookbook:2b552bde-d0bd-425a-9e79-fc624b52f516).

The design is `docs/planning/2026-12-06-claude-account-manager-phase-1-design.md`, section 3 (the lock), section 6 (the lock tests) and the Cases rows 1.2.x. The existing `flock` code in Core (`ClaudeHookInstaller`, `DetachedProcess`, `SystemWindowContextStore`) is the reference for the descriptor and polling idiom only; the lock is its own type.

