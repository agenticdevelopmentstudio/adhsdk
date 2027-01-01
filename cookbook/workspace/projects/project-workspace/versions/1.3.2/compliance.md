
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | partial | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

Notes: should-separate-ui-logic-and-data passes because `ProjectWorkspace` owns exactly
the tab tree, the pane-state/setting bag, the extra-directory list, and the
lifecycle of its two per-directory object caches, while delegating every
actual read and write to `ProjectDatabase`, all tab-arithmetic to
`ComposableTabsLayout.spec` and `ProjectTabReconciler`, and all rendering to
whatever hosts a `TabRecord` — it constructs no view of its own. unit-test-
coverage is partial because `ProjectWorkspaceTabsTests.swift` exercises
`storedTabs()`'s nil-before-persist and round-trip paths, both weak caches'
per-key identity and eviction, and the directory-addition fan-out and
primary-re-add merges — but has no test for `initialTabs()`'s spec-repair,
arrangement-reshape, or stale-focus-clearing paths, for `update(repo:)`'s id
guard, for `allocatePaneNumber()`, or for any pane-state/setting failure path
(vectors -008 through -014 and -016 through -018 above are synthesized to
describe what such tests would assert). should-return-typed-errors is partial
because every failing database call except `storedTabs()` is caught and
logged; `storedTabs()`'s bare `try?` lets its error vanish with no log line
at all (the pending decision on stored-tabs-load-failure-signal).
must-degrade-gracefully passes because every failure path here degrades to a
safe, documented default — `nil`, `[]`, or the previous cache value — rather
than crashing or propagating. must-restore-state-after-interruption is partial for the same reason
should-return-typed-errors is: `initialTabs()` is this project's must-restore-state-after-interruption
path after a restart, and a transient `loadTabs` failure on that path is
currently indistinguishable from a project that never saved anything, so
recovery silently resets to one default tab instead of surfacing the
failure. must-detect-corrupt-data is partial because `paneStateList` treats an unset
key and a key holding corrupt JSON identically (both `[]`), so corrupt pane
state is never detected or reported as such, only masked as "unset."

