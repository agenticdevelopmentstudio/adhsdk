# Claude account manager: status (adhsdk side)

**State: done and merged.** adhsdk holds the saved-account engine, the credentials
lock and the `claude` account command, and both Stenographer and adtoolkit's
`claude-accounts` run them.

## What landed

- Phase 1, PR #107, range `83aa34a8a..4cbb39c11`: the
  `AgenticDeveloperHubSDKClaudeAccounts` and `...ClaudeAccountsCLI` frameworks, the
  `flock` credentials lock, the in-process transport, the test bundle (153 tests at the phase 1 run), the
  keychain proof, recipes, and ten review fixes (lock coverage for save, forget and
  reads; re-entrancy ends with the hold; refreshed pair kept on a failed store;
  honest refresh and token replies; renewer rule).
- Core decoupling, PR #112, range `7be57f4bb..58b6a2f1f`: the wire types and
  helpers moved to the SDK tier, both frameworks dropped Core, `accountFingerprintsPath`
  became required, `owner(ofToken:)` added, strict concurrency and lint restored.

- After the two PRs: fixes to the once-per-launch move of saved logins from the
  file keychain into the data-protection keychain (`97856d90d`, `5be3bd551`: the
  move no longer deletes a login already in the data-protection keychain, a locked
  keychain is retried on the next call, and the move runs under a lock), and the
  `claude-credential-lock` recipe brought to 1.1.0 (`dfc5af84f`).

The code is described in `../architecture/claude-accounts.md`; the decisions and
rejected alternatives are in `2026-12-07-claude-account-manager-decisions.md`. The
earlier `2026-12-06-claude-account-manager-phase-1-{design,plan}.md` are the
pre-code record.

## Other sides of the contract (not adhsdk)

Stenographer's phase 2 (XPC transport, app custodian, credential publisher, the
`steno claude` program value) and adtoolkit's phase 3 (`claude-accounts` app,
signing, install) are separate repos; their state is in the contract. adtoolkit
pins adhsdk at a commit containing both PRs.

## Open

Nothing in adhsdk. The keychain proof scripts under
`claude-account-manager-keychain-proof/` are kept for reference and not shipped.

## Provenance

Contract `claude-account-manager` notes; PR #107 (`83aa34a8a..4cbb39c11`) and PR
#112 (`7be57f4bb..58b6a2f1f`). Changed areas covered: `ClaudeAccounts/`,
`ClaudeAccountsCLI/`, `SDK/Sources/ClaudeAccounts/Wire`, `SDK/Sources/ClaudeAuth`,
`Core/Sessions/Wire`, `macOS/Features/ClaudeAccounts`, tests, `project.yml`,
`.abstractr.json`, `cookbook/foundation/claude-accounts`. Skipped as generated or
mechanical: `project.pbxproj`, `cookbook/index.json`, recipe version snapshots,
VERSION files.
