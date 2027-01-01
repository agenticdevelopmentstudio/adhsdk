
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

