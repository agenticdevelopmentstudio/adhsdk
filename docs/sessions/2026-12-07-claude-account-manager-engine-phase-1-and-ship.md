# Session: the Claude account engine and command library, phase 1 and the ship

- **Date:** 2026-12-07
- **Session:** `9cab7eff-a434-45c4-bf14-3723c02430ca`
- **Branch:** `stenographer/claude-account-manager-phase-1`, `stenographer/claude-account-manager-test`, `docs-update-mont`

## Orientation

This session ran development contract `claude-account-manager` from the
Stenographer repo. Its adhsdk part is phase 1: Stenographer's saved-account
engine and credentials lock moved into `AgenticDeveloperHubSDKClaudeAccounts`,
and `steno claude`'s command logic moved into
`AgenticDeveloperHubSDKClaudeAccountsCLI`. Phase 1 merged as PR #107, and the
Test phase's fixes merged as PR #112. Stenographer (phase 2) and adtoolkit's
`claude-accounts` CLI (phase 3) both run on this code now. The whole-contract
verification (T7) runs from the Stenographer session, and the full session
record lives in Stenographer's
`docs/sessions/2026-12-07-claude-account-manager-test-phase-and-ship.md`.

## Decisions

The decisions, each with its reasons, are in
[`../planning/2026-12-07-claude-account-manager-decisions.md`](../planning/2026-12-07-claude-account-manager-decisions.md).
They came from the contract's notes, which are the authority for the reasons.
This session added three:

- **Core keeps the `Sessions.*` account names as typealiases** of
  `ClaudeAccountsWire.*`. This keeps existing callers compiling without Core
  depending upward on the new modules.
- **No test touches the real keychain, the machine-wide login or a real refresh
  token.** Every test injects its stores and seams.
- **The command library takes its transport as a value.** Stenographer passes
  XPC, and `claude-accounts` passes `ClaudeInProcessTransport`. So one command
  table serves both, and there is no second copy.

## Open threads

- The whole-contract judge (T7) on main.

## Pointers

- Reference: [`../architecture/claude-accounts.md`](../architecture/claude-accounts.md)
- Status: [`../planning/claude-account-manager-status.md`](../planning/claude-account-manager-status.md)
- PRs: #107 (phase 1), #112 (Test-phase fixes)
