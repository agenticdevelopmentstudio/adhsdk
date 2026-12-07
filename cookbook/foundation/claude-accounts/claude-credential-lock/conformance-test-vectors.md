
The tests are in `AgenticDeveloperHubSDKClaudeAccountsTests` under `Lock/ClaudeCredentialLockTests.swift` and `Engine/ClaudeAccountEngineLockingTests.swift`; they are written in phase 1 and run in phase 4. Child processes are `/usr/bin/python3` running `fcntl.flock` on the same file.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| lock-001 | open-lock-file, body-runs-after-acquire | Free lock; `withLock` with a body that returns a value (`Lock/ClaudeCredentialLockTests.testFreeLockIsTakenAtOnce`, case 1.2.1) | The body runs at once and `withLock` returns the body's value |
| lock-002 | engine-switch-holds-lock | Recording lock; `engine.switchTo` (`Engine/ClaudeAccountEngineLockingTests.testSwitchTakesTheLock`, cases 1.2.1, 1.2.13) | The recording lock saw one acquire around the switch |
| lock-003 | engine-refresh-holds-lock | Recording lock; `engine.refresh` (`testRefreshTakesTheLock`, cases 1.2.2, 1.2.14) | The recording lock saw one acquire around the refresh |
| lock-004 | recording-lock, engine-reads-after-lock | Recording lock; `switchTo` (`testSwitchHoldsTheLockAcrossReadRenewWrite`, case 1.2.3) | Event order is acquire, read, renew, write, release |
| lock-005 | recording-lock, engine-reads-after-lock | Recording lock; `refresh` (`testRefreshHoldsTheLockAcrossReadRefreshWrite`, case 1.2.4) | Event order is acquire, read, refresh, write, release |
| lock-006 | poll-interval, open-file-description-scope | A child process holds `flock` on the file; this process calls `withLock` (`testChildProcessHolderBlocksThisProcess`, case 1.2.5) | The body does not run while the child holds the lock |
| lock-007 | poll-interval | The child releases (same test, case 1.2.6) | The body runs after the release |
| lock-008 | open-file-description-scope | This process holds the lock; a child tries `flock` with `LOCK_NB` (`testThisProcessBlocksAChildProcess`, case 1.2.5) | The child's attempt fails while this process holds it, and succeeds after release (case 1.2.6) |
| lock-009 | body-runs-after-acquire | A waiter queued behind a holder that writes (`testWaiterWorkFollowsHolderWrite`, case 1.2.7) | The waiter's work runs after the holder's write, never between |
| lock-010 | past-deadline-throws, error-timed-out | Lock held; `withLock` with a short timeout (`testDeadlinePassedThrowsTimedOut`, case 1.2.8) | Throws `.timedOut` once the deadline passes |
| lock-011 | errors-name-the-path | The same error (case 1.2.9) | The message contains the lock file's path |
| lock-012 | past-deadline-throws | A timed-out waiter with a body that records a side effect (`testTimedOutWaiterNeverRunsItsBody`, case 1.2.10) | The side effect is absent |
| lock-013 | error-timed-out, engine-refresh-holds-lock | Lock held elsewhere; `engine.refresh` (`testTimedOutRefreshReportsTheLockError`, case 1.2.10) | The engine throws the lock's `.timedOut` error |
| lock-014 | past-deadline-throws, engine-switch-holds-lock | Lock held elsewhere; `engine.switchTo` (`testTimedOutSwitchWritesNothing`, case 1.2.11) | The vault and live login are unchanged |
| lock-015 | crash-frees-lock | A child holds the lock and is killed (`testKilledHolderFreesTheLock`, case 1.2.12) | `withLock` then succeeds without waiting for the full timeout |
| lock-016 | release-in-defer | The body throws (`testThrowingBodyStillReleases`, case 1.2.15) | The error propagates and a later `withLock` acquires at once |
| lock-017 | release-in-defer | `engine.switchTo` fails (`testFailedSwitchReleasesTheLock`, case 1.2.15) | A later `withLock` acquires at once |
| lock-018 | poll-interval | Several child waiters on one file (`testSeveralChildWaitersEachProceedInTurn`, case 1.2.16) | Each proceeds in turn; no two hold it at once |
| lock-019 | reentrant-within-task-tree | `withLock` nested on the same path (`testNestedWithLockIsReentrant`, case 1.2.17) | The inner body runs directly, with no timeout |
| lock-020 | create-directory | Lock directory does not exist (`testMissingDirectoryIsCreated`, case 1.2.18) | The directory and file exist after the call and the body ran |
| lock-021 | error-unavailable, errors-name-the-path | A lock path that cannot be opened (`testUnopenableLockThrowsUnavailableNamingIt`, case 1.2.19) | Throws `.unavailable` whose message names the path and the `strerror` text |
| lock-022 | lock-url-parameter, lock-file-path | `ClaudeCredentialLock()` with no `url` | The path is `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock` |
| lock-023 | locking-protocol-conformance | Engine built with a recording lock | Engine compiles against `ClaudeCredentialLocking` alone |
| lock-024 | reentrancy-keyed-by-path, held-paths-task-local | Nested `withLock` on a different path | The inner call takes its own lock |
| lock-025 | lock-named-for-account-store, lock-reachable-by-every-caller | Inspect the path | The directory is `com.agenticdevelopmentstudio.claude-accounts`, with no `stenographer` in it |
| lock-026 | reentrancy-ends-with-hold, held-paths-task-local | A `Task {}` spawned inside a locked body asks for the lock after the outer hold has ended, while another process holds it (`testTaskOutlivingTheHoldTakesTheLockForReal`); and a structured child of a live hold asks for it (`testStructuredChildOfALiveHoldIsReentrant`) | The escaped task throws `.timedOut`; the structured child runs its body at once |

Case 1.2.20 is the location of the lock tests (`Lock/ClaudeCredentialLockTests.swift` in adhsdk) and is covered by this table's source.

