
The engine's user-facing text is hardcoded English in `ClaudeAuthStoreError` and the lock errors; it does no localization.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (literal) | "“\(name)” has no saved login to switch to — only a long-lived token, which bills against the account but can't sign this Mac in as it." | `noSavedLogin` |
| none (literal) | "\(name) is not marked for unattended use." | `notMarked` |
| none (literal) | "Nothing is saved for \(name)." | `noSuchAccount` |
| none (literal) | "Couldn't change whether \(name) may run unattended: the keychain did not keep the change." | `markNotStored` |
| none (literal) | "“\(name)” was saved without its Claude Code profile, so switching to it would leave Claude Code naming the wrong account. Log in as \(name) with `claude` once to save it again; you're still logged in as before." | `noSavedProfile` |
| none (literal) | "The saved login for “\(name)” no longer works — it was signed out or refreshed elsewhere. Log in as \(name) with `claude` to save it again; you're still logged in as before." | `savedLoginSpent` |
| none (literal) | "Couldn't confirm the saved login for “\(name)” still works (\(reason)). You're still logged in as before — try the switch again." | `renewalUncertain` |

