
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | Reliability |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |

Notes: should-separate-ui-logic-and-data passes because `BranchController` owns exactly
one checkout's status provider, branch, panes, and commands, delegates all
git work to the injected `GitClient`, delegates status broadcast entirely to
the injected `GitStatusProvider`, and — per its own doc comment — "never
touches the window"; command registration and unregistration with
`CommandRegistry` is `ProjectController`'s responsibility, not this file's.
must-unit-test-business-logic is partial because `BranchControllerTests.swift` exercises
pane reuse and edge/tabID distinctness, a successful branch refresh reloading
panes, checkout-namespaced and cross-checkout-distinct command ids and
categories, and context-menu construction with target retention, but has no
test for `refresh()`'s failure path (see
**refresh-preserves-branch-on-failure**), for overlapping `refresh()` calls
(the pending decision on refresh-ordering), or for the
weak-pane-table eviction (**weak-pane-table**). should-return-typed-errors is
partial because `refresh()`'s `catch` block does nothing beyond a comment
explaining why (the failure is recorded in `GitCommandLog` by `GitClient`,
not by this file) — the error is not silently lost system-wide, but this
file's own handling of it is a deliberate no-op rather than an explicit
mapping onto a result the caller can inspect. must-degrade-gracefully passes
because a failed branch read leaves the last-known branch and still reloads
every pane, rather than crashing or blanking the display.
should-retry-transient-failures is partial because `BranchController` performs no retry or
backoff of its own after a failed `refresh()` — recovery depends entirely on
some caller invoking `refresh()` again (a worktree rescan, another Refresh
Status command). must-not-block-main-thread passes because every git subprocess
call reaches this controller through `await gitClient.currentBranch(in:)`,
an async suspension point that does not block the main actor while the
subprocess runs.

