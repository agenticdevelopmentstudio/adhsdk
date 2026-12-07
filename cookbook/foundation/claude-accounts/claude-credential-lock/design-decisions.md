
**Decision**: The lock is named for the shared account store (`com.agenticdevelopmentstudio.claude-accounts/credentials.lock`), not for Stenographer.
**Rationale**: `claude-accounts` runs without Stenographer and must serialize with it; a Stenographer-named path would make a standalone tool look like a guest.
**Approved**: pending

**Decision**: Use `flock(2)` and not a PID or marker file.
**Rationale**: The kernel frees an `flock` when the holder dies, so a crashed holder never wedges the lock, and `flock` locks belong to the open file description, so two engines in one process serialize too.
**Approved**: pending

**Decision**: Poll `LOCK_EX | LOCK_NB` every 25 ms to a deadline, and do not block on `LOCK_EX`.
**Rationale**: A waiter past its deadline must throw and name the lock, not hang on a process someone stopped in a debugger; this follows the `ClaudeHookInstaller` polling idiom, at 25 ms in place of 50 ms.
**Approved**: pending

**Decision**: The lock is re-entrant within one task tree, and only while the hold lasts, through a `@TaskLocal` list of holds whose active flag is cleared when the outer hold releases.
**Rationale**: The engine calls `refresh` from inside `switchTo`; without re-entrancy the inner call waits on its own task and deadlocks. `flock` alone cannot answer this, since the inner open is a second description of the same file.
**Approved**: pending

**Decision**: The engine takes the lock as the `ClaudeCredentialLocking` protocol.
**Rationale**: Engine tests need a recording lock to prove ordering (acquire, read, refresh, write, release); the real lock is tested against child processes.
**Approved**: pending

**Decision**: Open the file `O_RDWR | O_CREAT | O_CLOEXEC`, mode 0600, and release in a `defer` with `LOCK_UN` then `close`.
**Rationale**: `O_CLOEXEC` stops a spawned child process from inheriting the descriptor and holding the lock after the parent releases; the `defer` releases on a throwing body.
**Approved**: pending

**Decision**: The phase 2 deadlock risk is recorded, not solved here: the app's switch holds the lock then asks the host to renew, and a daemon renewal that also takes the lock would wait on the app.
**Rationale**: The design says phase 2 must renew inside the holder (re-entrant) or have the daemon renew without the lock while the app holds it for that call.
**Approved**: pending

**Decision**: The SHOULD in Edge Cases (zero timeout, and the follow of the `ClaudeHookInstaller` rule for a non-contention `flock` failure) is written from the polling rule and the Core idiom.
**Rationale**: The design is silent on both; they are inferred from the described loop and the reference code, and a port may deviate if it documents the deviation.
**Approved**: pending

