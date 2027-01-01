
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | Reliability |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |

Notes: should-separate-ui-logic-and-data passes because `ProjectController` owns exactly
the checkout list, the branch-controller lifecycle, and the tab-reconciliation
call sequence, while delegating every git read to `GitClient` through
`workspace.gitClient`, all tab-plan arithmetic to `ProjectTabReconciler`, all
persistence to `ProjectWorkspace`, and all rendering to `BranchController`'s
panes — per its own doc comment, it "knows nothing about views beyond vending
what a branch controller makes." must-unit-test-business-logic is partial because
`ProjectControllerTests.swift` exercises the open/refresh serialization
ordering under a deliberately racing fake git executable, an unchanged
refresh's no-op path, a removed worktree dropping its tab and commands, tab
vending for both hosted and stray records, single- and multi-window command
registration and teardown, symlink-resolving lookup, and a transient git
failure preserving the last known checkouts — but has no test for a close
landing mid-`readCheckouts()` (**branch-refresh-close-race**
is one instance of this gap), for `shutdown()`'s own effect, for the
onTabItemsNeedRefresh-only path (checkouts changing without the tab plan
changing), or for the arrangement-copying branch of
**new-checkout-tabs-copy-arrangement-or-blueprint** (vectors -016, -018,
-019, and -020 above are synthesized to describe what such tests would
assert). should-return-typed-errors is partial because `readCheckouts()`'s
`catch` does log the failure (unlike some sibling collaborators' silent
catches) but still answers with stale data without any signal a caller can
distinguish from a successful read that happened to see no change, and
because `reconcile()` cannot detect a swallowed `persistTabs` failure at all
(**persist-failure-signal**). must-degrade-gracefully passes
because a failed git read keeps the last known checkouts and branch
controllers rather than collapsing the window to a single fallback tab.
should-retry-transient-failures is partial because `ProjectController` performs no retry or
backoff of its own after a failed git read — recovery depends entirely on
some caller invoking `refreshCheckouts()` again. must-not-block-main-thread passes
because every git call and every branch-controller refresh reaches this
controller through `await`, an async suspension point that releases the main
actor while the subprocess runs.

