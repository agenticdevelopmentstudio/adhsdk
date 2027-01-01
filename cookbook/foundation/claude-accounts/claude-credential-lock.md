---
id: 8c1c71c3-d0c0-45bd-bf70-ad9e383f10e3
title: "Claude Credential Lock"
type: ingredient
version: 1.1.1
status: review
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The flock(2) lock that serializes every change to saved Claude accounts across the app, daemon, steno and claude-accounts, with a deadline, path-naming errors and re-entrancy."
platforms:
  - swift
  - macos
tags:
  - foundation
  - claude-accounts
  - credentials
  - locking
depends-on: []
related:
  - 2b552bde-d0bd-425a-9e79-fc624b52f516
references: []
approved-by: ""
approved-date: ""
---

# Claude Credential Lock

## Overview

`ClaudeCredentialLock` is the cross-process lock that makes two processes safe when both change saved Claude accounts. The menu-bar app, stenographerd, `steno` and `claude-accounts` all run as the user, unsandboxed, so all of them can reach the same lock file. Whoever holds the lock is the only process that switches the machine-wide login or refreshes a saved credential.

It is a type of its own in the new `AgenticDeveloperHubSDKClaudeAccounts` framework target, in `ClaudeAccounts/ClaudeCredentialLock.swift`. The engine (`adhsdk.ingredient.foundation.claude-accounts.claude-account-engine`) takes it through the `ClaudeCredentialLocking` protocol and holds it for `switchTo` and `refresh`, and a refresh that `token` makes also runs under it. The credential it protects is the one described in [adhsdk.ingredient.foundation.claude-accounts.claude-o-auth-credential](cookbook:2b552bde-d0bd-425a-9e79-fc624b52f516).

The design is `docs/planning/2026-12-06-claude-account-manager-phase-1-design.md`, section 3 (the lock), section 6 (the lock tests) and the Cases rows 1.2.x. The existing `flock` code in Core (`ClaudeHookInstaller`, `DetachedProcess`, `SystemWindowContextStore`) is the reference for the descriptor and polling idiom only; the lock is its own type.

## Behavioral Requirements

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

## Appearance

Not applicable — this is a cross-process lock, not a visual component.

## States

Not applicable — this is a cross-process lock, not a visual component. Its runtime states are under Behavioral Requirements: waiting (polling every 25 ms), held (body running), released, and the two failures `.timedOut` and `.unavailable`.

## Accessibility

Not applicable — this is a cross-process lock, not a visual component.

## Conformance Test Vectors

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

## Edge Cases

- **Null and empty input**: There is no nullable input; `timeout` is a duration and the body is required. A timeout of zero gives one `LOCK_NB` attempt, then the deadline has passed; the waiter throws `.timedOut` if the lock is held. This follows from the polling rule; the design names no test for it. The behavior SHOULD be kept.
- **Boundary values**: The poll interval is 25 ms, so a waiter may notice a release up to 25 ms late, and the deadline is checked between polls. The engine's default timeout is 30 seconds. A MUST: a waiter past its deadline throws and never runs its body.
- **Concurrent access**: Many waiters in one process or many processes serialize on the kernel's `flock`; there is no queue and no fairness rule, each waiter polls on its own. A MUST: two holders never run bodies at once. Waiters in a task tree that already holds the path are the exception under re-entrancy.
- **Re-entrancy across tasks**: A task spawned outside the holder's task tree does not see the inherited holds and MUST wait for the lock like any other waiter.
- **Missing directory**: The directory is created with intermediates before the open. MUST.
- **Unopenable file**: A lock file that cannot be opened (permission, read-only volume, a directory in place of the file) throws `.unavailable` with the `strerror` text and the path. MUST. The design names no error for a directory that cannot be created; the Core idiom in `ClaudeHookInstaller` lets the `FileManager` error propagate.
- **Throwing body**: The error propagates to the caller after the lock is released. MUST.
- **Crashed or killed holder**: The kernel frees the lock; the next waiter acquires on its next poll. MUST.
- **Holder that never lets go**: A live process that holds the lock without end makes every waiter throw `.timedOut` at its deadline, naming the path. There is no steal or force option.
- **Non-contention `flock` failure while polling**: The design says what happens on contention and on an open failure; it does not say what a `flock` failure other than contention does. The existing Core idiom in `ClaudeHookInstaller` throws on any `errno` other than `EWOULDBLOCK` or `EINTR`, and the lock SHOULD follow it; the design does not state it.
- **Offline or disconnected state**: Not applicable: the lock touches only a local file and makes no network call.
- **Cancellation**: The design states no cancellation behavior. The design's loop has no cancellation step, so a cancelled task is not described as stopping early; it polls until it acquires or reaches its deadline.
- **Sleeping while polling**: Between polls the waiter sleeps 25 ms; whether the wait blocks a thread or suspends the task is the implementation's choice, and this recipe states no requirement for it.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `url` | file URL | `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock` | Lock file; the same path for every product that shares the account store |
| `timeout` (`withLock`) | `Duration` (the engine's `lockTimeout` is a `Duration`) | none; the engine passes its `lockTimeout`, `.seconds(30)` | How long a waiter polls before it throws `.timedOut` |
| poll interval | milliseconds | 25 | Fixed; not configurable |
| file mode | octal | 0600 | Fixed; the open flags are `O_RDWR`, `O_CREAT` and `O_CLOEXEC` |
| `lock` (engine) | `any ClaudeCredentialLocking` | `ClaudeCredentialLock()` | The injected lock; tests pass a recording lock |

## Deep Linking

Not applicable: the lock is a file lock with no URL or screen to link to.

## Localization

The two error messages are English sentences hardcoded in the error type, with the path, the seconds waited and the `strerror` text interpolated; the source has no localization table.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `timedOut` | Timed out after Ns waiting for the Claude accounts lock at <path> — another process is changing saved accounts. | `.timedOut(path:waited:)` |
| `unavailable` | Couldn't open the Claude accounts lock at <path>: <strerror>. | `.unavailable(path:reason:)` |

## Accessibility Options

Not applicable: the lock has no visual output, so Reduce Motion, Increase Contrast and Differentiate Without Color do not touch it.

## Feature Flags

Not applicable: the design defines no flag; the engine always takes the lock for switch and refresh.

## Analytics

Not applicable: the design names no analytics event; the lock records nothing.

## Privacy

- **Data collected**: None. The lock file holds no data; it is opened only to be locked, and its content is never read or written.
- **Storage**: An empty file, mode 0600, in the shared account store's directory under Application Support.
- **Transmission**: None; the lock never leaves the device.
- **Retention**: The file is never deleted by the lock; it persists, empty, between runs.

## Logging

Not applicable: the design names no log call for the lock; failures surface as thrown errors that name the path.

## Platform Notes

- **SwiftUI**: Not a view; no SwiftUI type is involved. A SwiftUI app reaches the lock through the engine and `ClaudeAuthStore`, never directly.
- **Compose**: Android has no shared account store, so there is no equivalent contract. A port that needs inter-process exclusion would start from `FileChannel.tryLock()` on a file in the app's own directory, polled every 25 ms with a deadline. `FileChannel` locks are held per JVM, so two engines in one process need their own mutex; this differs from `flock`, which also serializes two descriptors in one process.
- **React/Web**: A browser cannot lock across processes. In Node, a port would use a lock-file library or `fs.open` with the `wx` flag; neither frees on a crash like `flock`, so a stale-lock rule would be needed. Within one tab, the Web Locks API (`navigator.locks.request`) is the nearest native control, and it is re-entrant only if the caller tracks it.
- **AppKit / UIKit**: This is the source platform. The file is `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/ClaudeCredentialLock.swift`, in the headless `AgenticDeveloperHubSDKClaudeAccounts` target, which imports no AppKit. It uses Foundation and `flock(2)` from Darwin. Re-entrancy uses a Swift `@TaskLocal`. `AgenticDeveloperHubSDKMacOS` re-exports the target, so `ClaudeAuthStore` and Stenographer reach it through the macOS module. The existing `flock` code in Core is of the same family: `ClaudeHookInstaller.withSettingsLock` polls `LOCK_EX | LOCK_NB` every 50 ms and opens read-only, `DetachedProcess` opens `O_RDWR | O_CREAT | O_CLOEXEC` mode 0600 for a single try, and `SystemWindowContextStore` blocks on `LOCK_EX`. This lock keeps the `DetachedProcess` open flags and the `ClaudeHookInstaller` polling, at 25 ms.
- **WinUI 3**: Windows has no `flock`. Use a `FileStream` opened with `FileMode.OpenOrCreate`, `FileAccess.ReadWrite` and `FileShare.None`, under `Environment.GetFolderPath(SpecialFolder.LocalApplicationData)` (or `Windows.Storage.ApplicationData.Current.LocalFolder` for a packaged app, which is per package and so would not be shared between a packaged app and a console tool; prefer the plain path). A failed open with an `IOException` whose HResult is `ERROR_SHARING_VIOLATION` (0x80070020) is contention; poll it every 25 ms with `Task.Delay` until a `Stopwatch` deadline, then throw a `TimeoutException` subclass whose `Message` is the design's sentence. Other `IOException` or `UnauthorizedAccessException` failures map to `.unavailable`, with `Exception.Message` in place of `strerror`. Windows frees the handle when its process dies, as the kernel does for `flock`, so no stale-lock rule is needed. Use `Directory.CreateDirectory` for the intermediate directories. A `FileStream` handle is per open, so two engines in one process also serialize, matching the open-file-description rule. For re-entrancy use `AsyncLocal<ImmutableHashSet<string>>` in place of `@TaskLocal`, and release in `try`/`finally` in place of `defer`. A named `Mutex` is a poor substitute: it is owned by a thread, not a task, and `await` inside the body can resume on another thread.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/ClaudeAccounts/ClaudeCredentialLock.swift` | confirmed (1.1.0) |

## Design Decisions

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

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The lock does one thing, mutual exclusion on one file, and holds no account logic; the engine, the vault and the refresher own that, so separation of concerns passes. Unit test coverage passes on the written tests: every Cases row 1.2.x names a test, with real child processes for the lock and a recording lock for the engine, though the tests are written in phase 1 and run in phase 4. Error handling is explicit: two typed errors carry the path and a reason, and a waiter past its deadline throws and never runs its body. Timeout handling passes because every wait has a deadline. Fault tolerance passes because the kernel frees the lock when its holder dies and a throwing body still releases. must-make-user-facing-strings-localizable fails: both messages are English literals in the error type with no localization table, as the Localization section records.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-12-07 | Mike Fullerton | Re-entrancy ends with the hold: a task-local list of live holds replaces the set of paths, so a Task {} that outlives the hold takes the lock (review finding f7). |
| 1.0.1 | 2026-12-06 | Mike Fullerton | Code exists: implementation claimed at ClaudeAccounts/ClaudeCredentialLock.swift; prose no longer says planned |
| 1.0.0 | 2026-12-06 | Mike Fullerton | Initial creation, written from the phase 1 design before the code exists |
