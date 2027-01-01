
### Location and reach

- **lock-file-path**: The default lock file MUST be `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock`.
- **lock-url-parameter**: `ClaudeCredentialLock(url:)` MUST take the lock file's location as `url`, so a caller or test can place the lock elsewhere.
- **lock-named-for-account-store**: The lock and its directory MUST be named for the shared account store (`claude-accounts`), not for Stenographer, because `claude-accounts` runs without Stenographer.
- **lock-reachable-by-every-caller**: The lock MUST be reachable by the menu-bar app, stenographerd, `steno` and `claude-accounts`, all running as the user and unsandboxed, so that no sandbox container or per-product path separates them.

### Protocol

- **locking-protocol**: The engine MUST take its lock as a `ClaudeCredentialLocking`, not as the concrete `ClaudeCredentialLock`, so engine tests can substitute a lock of their own.
- **locking-protocol-conformance**: `ClaudeCredentialLock` MUST conform to `ClaudeCredentialLocking`, and `ClaudeCredentialLocking` MUST expose `withLock(timeout:_:)`.
- **recording-lock**: Engine tests MUST be able to use a recording lock that notes acquire, the body's reads and writes, and release, to prove the order acquire, read, refresh, write, release.

### withLock

- **with-lock-signature**: `withLock(timeout:_:)` MUST take a timeout and a body, run the body while holding the lock, and return what the body returns.
- **create-directory**: `withLock` MUST first create the lock file's directory, with intermediate directories (`createDirectory(withIntermediateDirectories:)`), so a missing directory is created rather than refused.
- **open-lock-file**: `withLock` MUST open the lock file with `O_RDWR | O_CREAT | O_CLOEXEC` and mode 0600, so the file is created if absent, readable and writable by the owner only, and not inherited by a child process.
- **poll-interval**: `withLock` MUST poll `flock(LOCK_EX | LOCK_NB)` every 25 ms until it succeeds or the deadline passes.
- **deadline-from-timeout**: The deadline MUST be the `timeout` passed to `withLock`; the engine's default for it is `lockTimeout`, 30 seconds.
- **body-runs-after-acquire**: `withLock` MUST run the body only after `flock` has succeeded.
- **release-in-defer**: `withLock` MUST release with `LOCK_UN` and then `close`, in a `defer`, so a body that throws still releases the lock.
- **past-deadline-throws**: A waiter that reaches its deadline without the lock MUST throw and MUST NOT run its body.

### Errors

- **error-timed-out**: A waiter past its deadline MUST throw `.timedOut(path:waited:)`, whose message reads "Timed out after Ns waiting for the Claude accounts lock at <path> — another process is changing saved accounts."
- **error-unavailable**: A lock file that cannot be opened MUST throw `.unavailable(path:reason:)`, whose message reads "Couldn't open the Claude accounts lock at <path>: <strerror>."
- **errors-name-the-path**: Both messages MUST contain the lock file's path.
- **error-reason-is-strerror**: The `reason` of `.unavailable` MUST be the system's `strerror` text for the failure.

### Crash safety and process scope

- **crash-frees-lock**: A holder that dies, however it dies, MUST NOT leave the lock held, because the kernel frees an `flock` when its holder dies; no stale-lock cleanup exists or is needed.
- **open-file-description-scope**: Because `flock` locks belong to the open file description, two engines (two `ClaudeCredentialLock` instances, or two calls) in one process MUST also serialize; each `withLock` opens its own descriptor.

### Re-entrancy

- **reentrant-within-task-tree**: A nested `withLock` on the same path, inside the body of an outer `withLock` in the same task tree, MUST run its body directly, so the engine can call `refresh` from inside `switchTo` without deadlocking.
- **held-paths-task-local**: The held locks MUST be carried as a `@TaskLocal` list of holds, each naming its path and live only from taking the lock to letting it go, so re-entrancy follows the task tree and does not leak to an unrelated task.
- **reentrancy-ends-with-hold**: A nested `withLock` MUST be re-entrant only while the hold it inherited is still active; a `Task {}` spawned inside a locked body that runs after the outer `withLock` has returned MUST wait for the lock like any other waiter, because unstructured tasks inherit task-locals.
- **reentrancy-keyed-by-path**: Re-entrancy MUST be decided by the lock path; a nested `withLock` on a different path MUST take its own lock.

### Engine use

- **engine-switch-holds-lock**: `ClaudeAccountEngine.switchTo` MUST call `lock.withLock` and hold it across read, renew and write.
- **engine-refresh-holds-lock**: `ClaudeAccountEngine.refresh` MUST call `lock.withLock` and hold it across read, refresh and write.
- **engine-reads-after-lock**: Under the lock the engine MUST re-read the item through the vault; a value read before the lock is never trusted. The full refresh rule is in the claude-account-engine recipe.

