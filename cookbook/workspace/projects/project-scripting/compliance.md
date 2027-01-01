
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

Notes: should-separate-ui-logic-and-data passes because
`ProjectWindowManager+Scripting.swift` and its three wrapper types own only
enumeration, lookup, and Cocoa Scripting addressing; they delegate every
piece of domain behavior to a collaborator — git branch resolution to
`ProjectController`/`BranchController`, pane mutation to `pane.host`, window
mutation to `ComposableTabsWindowController` — and, per `ScriptablePane.swift`'s
own doc comment, exist as wrappers specifically so that "KVC scripting keys"
never get "pinned onto the view controller" itself. must-unit-test-business-logic
is partial: `ProjectScriptingTests.swift` (30 test methods) exercises window,
tab and pane enumeration and lookup including unknown-id misses, branch
resolution both matching and unmatched, the one-tab-two-panes multi-edge
case, pane property reporting (name, selection, project, tab, minimized,
zoomed), the unrecognized-edge-name restore path, and a host-declined
minimize — but no test deallocates a `ScriptableProjectWindow`'s `controller`
and reads its properties afterward (see **window-degrades-when-controller-is-gone**),
so that specific fallback path is verified only by reading the source, not by
a passing test. must-degrade-gracefully passes because every optional chain in
these four files — a deallocated window controller, a missing project
controller, a missing branch controller, a detached-HEAD branch, an unknown
lookup id, a malformed edge name — resolves to a documented default
(`""`, `false`, `"no"`, or `nil`) rather than crashing or propagating an
error.

