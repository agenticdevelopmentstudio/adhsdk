
**Decision**: The library takes every program name from a `ClaudeCommandProgram` and holds no `steno` literal, instead of keeping `steno claude` as the default.
**Rationale**: One library serves two program names; a default would let the standalone tool print `steno` and make the no-literal rule untestable. The design makes the `steno claude` value the caller's.
**Approved**: pending

**Decision**: The entry point returns an exit code and never calls `exit`.
**Rationale**: The same code runs under tests and under two binaries; only the binary's `main` decides how to exit, and a test can assert the code.
**Approved**: pending

**Decision**: Wording is kept byte for byte from Stenographer, including text that says `daemon` where the in-process transport has none.
**Rationale**: The moved Stenographer tests assert today's text, and changing wording would make phase 2 a behavior change. The in-process transport never produces those replies.
**Approved**: pending

**Decision**: `ClaudeAccountsTransportError` replaces `StenoDaemonError`, and the unreachable text takes a caller-supplied service name.
**Rationale**: The library may not name a DaemonKit type; Stenographer passes `the Stenographer daemon`, so its text is unchanged.
**Approved**: pending

**Decision**: The named-instance refusal moves to Core as `Sessions.ClaudeAccountRelay.namedInstanceRefusal(instance:)`.
**Rationale**: It is wire wording both ends compare on, so it belongs beside `noCustodianReason`; the request-DTO recipe owns it.
**Approved**: pending

**Decision**: The in-process `usage` has no quotas and no measurement time, and reports `custodianConnected: true` and `callerTrust: "in-process"`.
**Rationale**: Quota readings need the daemon's probe, which the standalone tool lacks; the two fixed values keep `doctor` and the usage table well-formed.
**Approved**: pending

**Decision**: The machine-wide login's token is never handed out, in process or by the daemon, and its refresh token is never spent.
**Rationale**: Its refresh token is shared with Claude Code's live login and is single use, so only Claude Code may spend it; a terminal pinned to an access token nobody refreshes stops working within hours (the daemon's `machineLoginReason`).
**Approved**: pending

**Decision**: Forgetting through a fragment is confirmed, and `use` refuses at a terminal.
**Rationale**: Forgetting deletes a keychain item, and the daemon trusts every caller, so a secret is printed only to a person at a terminal, and `use` only for a wrapper that captures it.
**Approved**: pending

