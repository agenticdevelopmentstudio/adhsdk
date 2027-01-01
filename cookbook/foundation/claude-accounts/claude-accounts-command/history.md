
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 5.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 5.0.0 | 2027-01-01 | Mike Fullerton | save-login answers one sentence, Saved <account-name> OAuth login, whether or not the login was saved before; inproc-save-login-updated is gone |
| 4.0.0 | 2026-12-30 | Mike Fullerton | The owner marks accounts for unattended use: mark and unmark, starts without a terminal as a marked account, switch goes to marked logins unless --any; every start checks that claude is signed by Anthropic; which --json; save-login says whether it saved or updated; threat model |
| 3.0.0 | 2026-12-30 | Mike Fullerton | usage measures: the in-process transport answers with quota readings and burn rates from its own probe; every other command reads the accounts through accountStates, which never probes or refreshes |
| 2.0.0 | 2026-12-07 | Mike Fullerton | The library depends on the foundation framework, not Core; the program names the fingerprints file, a required initializer parameter with no default; the transport names a pinned token's account from the saved tokens, so claude-accounts names it with no fingerprints file, and which says unknown when no lookup could run |
| 1.0.1 | 2026-12-06 | Mike Fullerton | Code exists: implementation claimed; adds ClaudeCommandProgram.swift to the library's file list |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation, written from the phase 1 design before the code exists |
