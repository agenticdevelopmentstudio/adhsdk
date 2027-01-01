
**Decision**: The library takes every program name from a `ClaudeCommandProgram` and holds no `steno` literal, instead of keeping `steno claude` as the default.
**Rationale**: One library serves two program names; a default would let the standalone tool print `steno` and make the no-literal rule untestable. The design makes the `steno claude` value the caller's.
**Approved**: pending

**Decision**: The entry point returns an exit code and never calls `exit`.
**Rationale**: The same code runs under tests and under two binaries; only the binary's `main` decides how to exit, and a test can assert the code.
**Approved**: pending

**Decision**: Under `steno claude` the wording is kept byte for byte from Stenographer. A program without an app gets other words where Stenographer's name its daemon, its app or its menu.
**Rationale**: The moved Stenographer tests assert its text. `claude-accounts` has no daemon and no app, so a sentence that names one would be false there.
**Approved**: pending

**Decision**: `ClaudeAccountsTransportError` replaces `StenoDaemonError`, and the unreachable text takes a caller-supplied service name.
**Rationale**: The library may not name a DaemonKit type; Stenographer passes `the Stenographer daemon`, so its text is unchanged.
**Approved**: pending

**Decision**: The named-instance refusal moves to Core as `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)`.
**Rationale**: It is wire wording both ends compare on, so it belongs beside `noCustodianReason`; the request-DTO recipe owns it.
**Approved**: pending

**Decision**: The in-process `usage` measures each saved account itself, and reports `custodianConnected: true` and `callerTrust: "in-process"`.
**Rationale**: Unattended work chooses an account by its quota on a Mac where Stenographer may not run, so the standalone tool sends the shared probe. The two fixed values keep `doctor` and the usage table well-formed. The owner decided this in the claude-accounts-unattended contract.
**Approved**: yes

**Decision**: Measuring is separated from reading the accounts by a second transport function, `accountStates()`, and not by a new field on the request.
**Rationale**: Starting `claude`, `use`, `token` and `doctor` send `usage` only to learn which accounts exist. A field would change the wire and every daemon that reads it; a function with a default changes neither, as `owner(ofToken:)` already showed. Sending `saved` instead would launch the host app for a daemon transport.
**Approved**: pending

**Decision**: `usage <name>` measures only the named account.
**Rationale**: A probe spends a little quota and starts an idle account's 5-hour window, so an account nobody asked about is left alone.
**Approved**: pending

**Decision**: The machine-wide login's token is never handed out, in process or by the daemon, and its refresh token is never spent.
**Rationale**: Its refresh token is shared with Claude Code's live login and is single use, so only Claude Code may spend it; a terminal pinned to an access token nobody refreshes stops working within hours (the daemon's `machineLoginReason`).
**Approved**: pending

**Decision**: Forgetting through a fragment is confirmed, and `use` refuses at a terminal.
**Rationale**: Forgetting deletes a keychain item, and the daemon trusts every caller, so a secret is printed only where a terminal is attached, and `use` only for a wrapper that captures it. The threat model says what an attached terminal does not prove.
**Approved**: pending

**Decision**: The mark gates a start without a terminal, `switch` goes to marked logins unless `--any` is passed, and a started `claude` must be signed by Anthropic.
**Rationale**: The owner decided all three in the claude-accounts-unattended contract, with the risk recorded in the threat model. Nobody is handed a token without a terminal, because no agent or campaign needs one.
**Approved**: yes

**Decision**: `mark` and `unmark` need a controlling terminal and nothing more, and set every record saved under the name.
**Rationale**: The owner decided both in the claude-accounts-unattended contract (Q9 and Q6), and accepted that a process can make itself a terminal. The threat model records it.
**Approved**: yes

**Decision**: Whether a program offers unattended use is a field of `ClaudeCommandProgram`, false unless the caller says otherwise.
**Rationale**: `steno claude` keeps the terminal rule for marked accounts, and one library serves both names. A default of false means a host that has not been changed gains no way to start `claude` unattended.
**Approved**: pending

**Decision**: Marking is a function of the transport with a refusing default, and not a ninth wire operation.
**Rationale**: A wire operation could be relayed, and only the command run at a terminal may change a mark. It also keeps an older decoder from meeting an operation it cannot read.
**Approved**: pending

**Decision**: The command looks at the mark in the listing, and asks the engine to look again with the token or the switch (`requiresMark`).
**Rationale**: The first look gives a clear message and sends no token request. The second closes the gap in which the owner unmarks an account. The default stays the command's: the engine checks a mark only when asked.
**Approved**: pending

**Decision**: The signature is checked before the token is fetched, the resolved file is started by its path, and the check runs at a terminal too.
**Rationale**: A refused program then costs no refresh and never coincides with a token in memory. Searching `PATH` a second time could find another file. A stand-in is no safer for having a person in front of it. Checking the installed `claude` took about 0.2 seconds with `codesign`.
**Approved**: pending

**Decision**: A start removes every variable known to make Claude Code use, or claim, another account than the token's, and `BUN_OPTIONS` and `NODE_OPTIONS`. It passes on the caller's other environment variables, `ANTHROPIC_BASE_URL` included.
**Rationale**: The first group would run `claude` as somebody else, or as nobody. The two runtime options have no known use in a start and could load other code into a `claude` that was just checked. `ANTHROPIC_BASE_URL` has a use, a router on the Mac itself; the owner accepted that it is passed on (F3-I2 in the threat model). None of this protects a marked account from a hostile caller, which can read the token from the started process.
**Approved**: pending

**Decision**: The name of a refreshed login's process comes from a variable the start leaves in it, bound to its token by a fingerprint.
**Rationale**: The store keeps only a login's current access token. Keeping earlier fingerprints would mean a file or more in the keychain record; the variable needs neither, and the fingerprint keeps it from naming a token pinned later.
**Approved**: pending

