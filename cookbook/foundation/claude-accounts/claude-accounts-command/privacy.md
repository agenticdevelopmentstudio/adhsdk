
- **Data handled**: saved account names (emails), credential kinds and expiry times in tables; a saved account's bearer token, which `use`, `token` and a launch fetch; a setup token read by `save`; the machine-wide login's email.
- **Storage**: none by the command; a read token is held in memory only, and `readSecret` zeroes its buffer after use. Saved credentials live in the keychain behind the engine.
- **What a started `claude` carries**: the account's token and, in `CLAUDE_ACCOUNTS_STARTED_AS`, a fingerprint of that token and the account's name, in its environment. Processes of the same user can read both.
- **Transmission**: the command sends the request DTOs to its transport. In process, `usage` sends one probe per saved credential to the Anthropic API with that credential's token, and no output, error text or log holds a token. The token printed by `use` and `token` goes only to stdout, and only after a controlling terminal is confirmed (and, for `token`, after a typed `y`). That keeps out a process with no terminal; one that makes its own pseudo-terminal passes it (see the threat model). The machine-wide login's token is never handed out in-process.
- **Retention**: none beyond the process's lifetime; a launch replaces the process.

### Threat model

First written with the design of unattended starts, before the code, and brought up to date with the code for version 5.0.0. It is to be read again when a new caller, a new way for a record to reach the store or a new way to start `claude` is added.

**1. What is being built**

`claude-accounts` is a signed program that runs as the owner. The owner marks saved accounts at a terminal. A process with no terminal, such as a campaign, a model or a launchd job, may then start `claude` as a marked account or switch the Mac's login. It is never handed a token.

| Flow | From | To | What crosses | Why it is a trust boundary |
|------|------|----|--------------|----------------------------|
| F1 | any process running as the owner | `claude-accounts` | arguments, environment, stdin, the working directory, a terminal or none | The caller may be a person, a model or a program the owner never looked at |
| F2 | `claude-accounts` | the keychain (saved accounts, and Claude Code's own login item) | tokens, refresh tokens, identities, the mark | Saved accounts are readable only by programs signed for the owner's keychain group; setup tokens also sync to the owner's other Macs |
| F3 | `claude-accounts` | the `claude` it starts | the token in the environment, the caller's arguments and the rest of its environment | A file found through the caller's `PATH`, which receives a secret |
| F4 | `claude-accounts` | Anthropic's API and token endpoint | an access token (`usage`), a refresh token (a refresh, a switch) | The network |

What is protected: the saved tokens, the accounts' quota, and which accounts may be used with nobody watching.

**2 and 3. What can go wrong, and what is done about it**

*Mitigated* names the requirement that does it. *Accepted* is used only for what the owner accepted. *Not addressed* means nothing is done and no acceptance is recorded.

| ID | Flow | STRIDE | Threat | Response |
|----|------|--------|--------|----------|
| F1-S1 | F1 | Spoofing | A process with no person behind it makes a pseudo-terminal (`script`, `pty.spawn`), so `/dev/tty` opens, and runs `token` or `use`. | Not addressed: this is so today and is unchanged. `token`'s question is typed at that same terminal, so the process can answer it. |
| F1-S2 | F1 | Spoofing | The same trick runs `mark` or `unmark`, so a model marks an account itself. | Accepted by the owner (Q9): an attached terminal is enough, with no Touch ID or password (`mark-terminal`). |
| F1-T1 | F1 | Tampering | A fragment or a flag makes the command act on another account than the caller meant. | Mitigated: one match or a refusal (`resolve-rules`), full names in every reply, strict arguments for `mark` (`mark-arguments`), exact `--any` (`switch-any`). |
| F1-T2 | F1 | Tampering | The caller edits `~/.claude.json`, which names who the machine's login is, so `save-login` files a credential under another account's record or a login looks current when it is not. | Not addressed here: any process of the owner can write that file. A login that holds Claude Code's own token counts as current whatever the file names, and one that cannot be told apart from it is not refreshed or handed out (`machine-login-match` in the engine recipe). For a marked record: an edited uuid that no longer matches clears the mark, and one edited to match keeps it, which the owner accepted (Q8, `mark-credential-change` in the engine recipe). |
| F1-R1 | F1 | Repudiation | Nobody can tell afterwards who marked an account or which unattended starts ran. | Not addressed: the command keeps no record. It prints what it did to its caller only. |
| F1-I1 | F1 | Information disclosure | A caller learns account names, expiry times and which accounts are marked. | By design: a model is meant to see which accounts are marked. No output holds a token (`which-json`, `summary-no-secret` in the wire recipe). |
| F1-D1 | F1 | Denial of service | A process holds the credentials lock, spends an account's quota through starts or `usage`, forgets a saved account by its exact name, or switches the Mac's login. | Partly mitigated: a waiter gives up after 30 seconds. The quota is in the accepted risk below. The rest is not addressed. |
| F1-E1 | F1 | Elevation of privilege | A process that could not get a token starts `claude` as a marked account and reads the token from it. | Accepted by the owner, in the words below. |
| F1-E2 | F1 | Elevation of privilege | A caller reaches an unmarked login with `switch --any`. | By design, decided by the owner: the mark is a default for `switch` and not a barrier (`mark-is-a-default-for-switch`). |
| F1-E3 | F1 | Elevation of privilege | A caller starts an unmarked account without a terminal through `--any`, `steno claude`, a relayed request or an unmark that lands between the check and the token. | Mitigated: `launch-fallthrough`, `terminal-gate`, `mark-one-way-in`, `start-rechecks-mark`. |
| F2-S1 | F2 | Spoofing | Something writes a saved account with the `security` tool into the file-based login keychain, readable by all (`-A`), and the move into the protected keychain picks it up. | Mitigated for the mark: a record that comes that way arrives unmarked (`mark-not-from-outside` in the engine recipe). The record itself is still taken in and listed, as today. |
| F2-S2 | F2 | Spoofing | The same with an old bare-name item, or one holding both credentials. | Mitigated the same way (`mark-not-from-outside`). |
| F2-T1 | F2 | Tampering | A process changes the mark in place. | Mitigated by the keychain access group: a program not signed for the group can neither read nor write the item. Any program the team signs for the group can, Stenographer among them; its code has no path that sets a mark. |
| F2-T2 | F2 | Tampering | An older build that does not know the mark rewrites a record and drops it. | Fails closed: the account counts as unmarked until the owner marks it again. Accepted by the owner (Q7, `mark-older-build` in the engine recipe). |
| F2-T3 | F2 | Tampering | `save` or `save-login`, which need no terminal, put another credential under a marked name, so later unattended runs work as whoever supplied it. | Mitigated: another setup token, another account uuid or a missing one clears the mark (`mark-credential-change` in the engine recipe). What is left, a caller that edits `~/.claude.json` to keep the uuid, is accepted by the owner (Q8). |
| F2-R1 | F2 | Repudiation | A record does not say when, by whom or on which Mac it was marked. | Not addressed: the record holds the mark alone. |
| F2-I1 | F2 | Information disclosure | An error quotes keychain bytes. | Mitigated: errors carry status text and item keys only (`live-read-failure-text` in the engine recipe). |
| F2-I2 | F2 | Information disclosure | A setup token, and its mark, reach every Mac on the owner's Apple Account through iCloud Keychain, so marking on one Mac allows unattended starts on all of them. | Not addressed: it follows from where setup tokens are kept, and is recorded in the contract as an assumption (Q10), not as the owner's decision. Logins and their marks stay on their Mac. |
| F2-D1 | F2 | Denial of service | The keychain is locked or refuses. | Fails closed: nothing starts, nothing switches and nothing is reported as unmarked or unsaved (`start-marked-only`, `which-json-unreadable`). A partial read of the saved accounts counts as a refusal here. |
| F2-E1 | F2 | Elevation of privilege | A mark is guessed from a value that is not a clear yes. | Mitigated: a missing or malformed value is unmarked (`mark-stored` in the engine recipe). |
| F3-S1 | F3 | Spoofing | A stand-in `claude` earlier on the caller's `PATH` receives the token. | Mitigated: `program-check`, `program-find-once`, before any token is fetched. |
| F3-S2 | F3 | Spoofing | An older `claude` that Anthropic did sign, with a known fault, is put first on the path. | Not addressed: the requirement names the signer and the program, not a version, and revocation is not asked for. |
| F3-S3 | F3 | Spoofing | `claude` uses a credential other than the token it was given, so the run is billed elsewhere and whoever recorded it names the wrong account. | Mitigated for the variables known to do it in `claude` 2.1.358: `start-outranking`. Not addressed for an `Authorization` header in `ANTHROPIC_CUSTOM_HEADERS`, which is passed on and may be sent in place of the token. Not addressed for Claude Code's own settings, which a start does not read: an `apiKeyHelper` comes before the token in the documented order, the `env` block of a settings file can set the removed variables again, and a gateway sign-in replaces the token. |
| F3-T1 | F3 | Tampering | The checked file is replaced between the check and the start. | Narrowed, not closed: the checked path itself is started and `PATH` is not searched again (`program-resolve`, `terminal-exec`). The owner accepted what remains, in the words below. |
| F3-T2 | F3 | Tampering | Inherited `BUN_OPTIONS` or `NODE_OPTIONS` make the signed `claude` load the caller's code. | Mitigated: a start removes both (`start-runtime-options`). |
| F3-T3 | F3 | Tampering | Inherited `DYLD_*` variables load a library into the signed `claude`. | Not removed by this command. macOS is documented to ignore them for a program with the hardened runtime and without the entitlement that allows them, and `claude` 2.1.358 is signed that way. It does carry `disable-library-validation`, so a library it is led to load need not be Anthropic's. The check does not require either property of a later version. |
| F3-T4 | F3 | Tampering | `claude`'s own settings, hooks, plugins and MCP servers, or the caller's arguments, make it run other code. | Not addressed: they are the owner's files and the caller's arguments, passed through on purpose. |
| F3-R1 | F3 | Repudiation | A run cannot be traced to the account it used. | Partly mitigated: the start says `Running claude as <account>` on stderr and the child carries `CLAUDE_ACCOUNTS_STARTED_AS`. Neither is a record. |
| F3-I1 | F3 | Information disclosure | The token is read from the running process's environment. | Accepted by the owner, in the words below. |
| F3-I2 | F3 | Information disclosure | `ANTHROPIC_BASE_URL`, a proxy variable or an added certificate authority (`NODE_EXTRA_CA_CERTS`) sends the token to another server. | Accepted by the owner for `ANTHROPIC_BASE_URL` (2027-01-01): it is passed on, because it is how a router on the Mac itself is put in front of `claude`. Not addressed for the proxy variables and `NODE_EXTRA_CA_CERTS`, which are passed on too. |
| F3-D1 | F3 | Denial of service | `claude` is missing, being updated, or installed as a script. | Fails closed with a message naming the path or the lack of one (`program-none`, `program-refusal`). |
| F3-E1 | F3 | Elevation of privilege | The started `claude` does more than the caller could. | Not applicable beyond the account: it runs as the same user with the same rights. |
| F4-S1 | F4 | Spoofing | Another server answers as Anthropic. | Mitigated by TLS and the system's trust settings, to fixed addresses that no variable changes. The certificate is not pinned. |
| F4-T1 | F4 | Tampering | A reply is altered to report a false quota or plant a token pair. | Mitigated by TLS, as F4-S1. |
| F4-R1 | F4 | Repudiation | The two sides disagree on what was sent. | Not applicable: nothing here is evidence of an order or a payment. |
| F4-I1 | F4 | Information disclosure | A token reaches a log or an error through a failed request. | Mitigated: failures carry a status or a fixed text (the quota-probe recipe). |
| F4-D1 | F4 | Denial of service | Anthropic is unreachable or rate-limits, or a lost reply leaves a spent refresh token. | Mitigated by the engine's renewal rules (`renewal-lost`, `renewal-failed-uncertain`), which stop a switch rather than install a dead login. |
| F4-E1 | F4 | Elevation of privilege | A reply gives a caller rights it lacked. | Not applicable: a reply carries a quota or a fresh pair for the account that asked. |

**Accepted risk.** Accepted by the owner, Mike Fullerton, in the claude-accounts-unattended contract, in these words:

> any process running as the owner can start Claude as a marked account, spend its quota, and read that account's token from the running process's environment. The signature check only keeps a stand-in `claude` out; it does not close the gap between the check and the start.

The owner also accepted three things about the mark itself:

- Any process can allocate a pseudo-terminal and so run `mark` itself (Q9).
- The identity that decides whether a saved login is still the same account comes from `~/.claude.json`, which any of the owner's processes can edit (Q8).
- A build that does not know the mark may drop it when it rewrites a record; the account then reads as unmarked until it is marked again (Q7).

The owner also accepted that `ANTHROPIC_BASE_URL` is passed on to the `claude` a start runs (F3-I2).

The owner accepted those and nothing further. Every row that says *not addressed* is a statement of what the design leaves, for the owner to see.

The mark is a default for `switch` and not a barrier.

**4. Is that enough?**

For what the design claims: a token is not handed to a caller with no terminal, an account nobody marked is not started without one, and a `claude` that Anthropic did not sign gets no token. It does not protect a marked account from a hostile process running as the owner, and does not claim to. Nor does the mark prove that a person set it: a process that makes its own terminal can. It stops a caller that follows the rules, such as a campaign or a model, from using an account the owner did not mean, and it makes a changed credential ask for a new mark.

The mitigations for marks, unattended starts and the `switch` default are in the code. Tests exercise them with stand-ins for the keychain, the terminal and the signature check (the vectors above say which), and the signature check itself against files made for the purpose.

Not tested when version 5.0.0 was written:

- The full test suites had not been run over this code.
- That `claude` honours `BUN_OPTIONS` or `NODE_OPTIONS` was not tried. The row assumes it may, and a start removes both either way. Nor was `ANTHROPIC_BASE_URL` tried with a saved account's token.
- That `claude` prefers a cloud provider's switch to the token rests on its documentation. No start with a switch set was tried.
- What the gateway, hand-over, host app and account label variables do is read from their names and from messages in `claude` 2.1.358. No start with one of them set was tried, and a newer `claude` may have more of them.
- That `DYLD_*` is ignored rests on Apple's documentation and on the entitlements `codesign` prints for version 2.1.358, not on an attempt.
- That the `security` tool cannot write into the keychain group was not tried.
- A swap of the file between the check and the start was not attempted.
- Starting the installed `claude` by its resolved path, instead of through the link on `PATH`, is the live test's in adtoolkit (`test_a_marked_account_starts_the_real_claude_without_a_terminal`). No run of it is recorded here.

