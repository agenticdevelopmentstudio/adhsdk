
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| trig-001 | periodic-init, periodic-reason, periodic-fixed-delay | Construct a periodic source with `interval` 0.02; await two elements from one iterator (`testPeriodicTicks`) | Both elements are `.periodic` |
| trig-002 | periodic-first-tick-delay | Construct with `interval` 0.5; record the time of the first element | First element arrives no sooner than 0.5 s after construction |
| trig-003 | periodic-stop-cancels, periodic-stop-finishes, finish-ends-iteration | Interval 0.02; await one tick; call `stop()`; drain the iterator (`testPeriodicStopFinishesContinuation`) | Any already-buffered tick is returned, then iteration returns end-of-sequence instead of hanging |
| trig-004 | periodic-deinit-stops, periodic-no-self-capture | Hold the only strong reference in a box; await one tick; set the box to nil; drain (`testPeriodicDeinitStopsTicking`) | Iteration ends; the instance is deallocated while the task was running |
| trig-005 | periodic-stop-idempotent | Call `stop()` twice, then release the instance | No crash; the stream stays finished |
| trig-006 | periodic-cancel-check, periodic-sleep-error | Interval 10; call `stop()` 0.01 s later | Iteration ends promptly; no `.periodic` is ever yielded; no error surfaces to the consumer |
| trig-007 | connectivity-stop-finishes, connectivity-stop-cancels | Construct a connectivity source; call `stop()` immediately; drain (`testConnectivityStopFinishesContinuation`) | Iteration returns end-of-sequence without any element |
| trig-008 | connectivity-no-initial-kick | Path update sequence: satisfied | No element yielded |
| trig-009 | connectivity-transition-only, connectivity-reason, connectivity-init | Path update sequence: unsatisfied, satisfied | Exactly one `.connectivityRestored` |
| trig-010 | connectivity-repeat-satisfied | Path update sequence: unsatisfied, satisfied, satisfied | Exactly one `.connectivityRestored` |
| trig-011 | connectivity-transition-only | Path update sequence: satisfied, unsatisfied, satisfied, unsatisfied, satisfied | Exactly two `.connectivityRestored` |
| trig-012 | connectivity-unsatisfied-definition | Path update sequence: requires-connection, satisfied | Exactly one `.connectivityRestored` |
| trig-013 | connectivity-default-queue | Construct with no `queue` argument | Path updates are delivered on a serial queue labelled `ConnectivityTriggerSource` |
| trig-014 | manual-fire, manual-fire-before-subscribe | Create a manual source; make an iterator; `fire(.manual)`; await `next()` (`testManualFires`) | Returns `.manual` |
| trig-015 | manual-fire, manual-no-validation, kick-reason-equality | `fire(.hostSpecific("push"))` then `fire(.hostSpecific(""))` | Consumer receives `.hostSpecific("push")` then `.hostSpecific("")`, in that order; the first is not equal to `.hostSpecific("other")` |
| trig-016 | unbounded-buffer, stream-created-at-init | Manual source; fire 1,000 `.manual` before any iteration; then drain 1,000 | All 1,000 elements are delivered |
| trig-017 | manual-fire-any-thread | Fire 100 reasons concurrently from 10 tasks | Consumer receives exactly 100 elements; no crash |
| trig-018 | engine-stop-does-not-stop-source | Attach a periodic source to an engine; call `SyncEngine.stop()`; iterate the source directly | The source keeps yielding `.periodic` until its own `stop()` is called |
| trig-019 | kick-reason-cases, trigger-protocol, trigger-sendable | Enumerate every case of `SyncKickReason` with no default branch; share each source across concurrent tasks as a `SyncTriggerSource` | Exactly six cases are handled; each source is safely shared across threads and concurrency domains |
| trig-020 | single-consumer | Iterate one source's `kicks` from one task and fire three reasons | That task receives all three in fire order |
| trig-021 | connectivity-no-deinit | Release a connectivity source without calling `stop()` | No explicit `stop()` runs; the source has no `deinit` |
| trig-022 | manual-no-stop | Inspect the manual source's public surface | Exposes `kicks`, `init()` and `fire(_:)` only; no `stop()` |
| trig-023 | stream-stale-kicks | A connection that yields `.stale` twice | Consumer receives `.remoteChange` twice |
| trig-024 | stream-clean-close-reconnect | A connection that delivers a signal, then ends cleanly | Source sleeps 1 s, then calls `connect` again |
| trig-025 | stream-error-backoff, stream-backoff-reset | `connect` throws repeatedly, then a connection delivers a signal | Waits 1 s, 2 s, 4 s plus jitter (capped at 60 s); after the signal the next wait is 1 s again |
| trig-026 | stream-ready-polls | A connection that yields `.ready` | No kick; source sleeps 600 s before reconnecting |
| trig-027 | stream-stop, stream-cancel-exits | Call `stop()` while the source is sleeping | The loop exits and the `kicks` stream finishes |
| trig-028 | stream-error-backoff | Eight connections in a row that deliver nothing and close at once | Waits 1 s, 2 s, 4 s, 8 s, 16 s, 32 s, 60 s, 60 s plus jitter |
| trig-029 | stream-clean-close-reconnect, stream-backoff-reset | Two connections that deliver nothing but stay open over 30 s each | Each is followed by a 1 s wait |
| trig-030 | stream-unauthorized-parks | `connect` throws unauthorized three times, then another error, then unauthorized again | Waits 1 s, 600 s, 600 s, 2 s, 4 s (plus jitter on the backoff waits) |
