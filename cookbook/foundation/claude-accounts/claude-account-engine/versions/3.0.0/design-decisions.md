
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

