
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | partial | Reliability |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |

Notes: should-separate-ui-logic-and-data passes because `ProjectWindowManager` owns
exactly window/controller lifecycle bookkeeping — the `controllers`/
`openOrder`/`projectControllers`/`keyObservers`/`closeObservers` tables — and
delegates every git read and tab-reconciliation decision to
`ProjectController`, every persistence read/write to `ProjectDatabase` through
`ProjectWorkspace`, and every pane/tab render decision to
`ComposableTabsWindowController`; it never reads git output or a tab record
itself. must-unit-test-business-logic is partial because
`ProjectWindowManagerControllerTests.swift` exercises opening, reopening,
activation, key-observer refresh, adoption/fallback teardown routing, closing
mid-open-task, the two-writer debounce race, and synchronous `markClosed()`
timing — but `restorePlan`, `restoreOpenProjects`, and
`shutdownAllLanguageServices` have no test anywhere in the repository
(vectors -011 and -012 above are synthesized to describe what such tests
would assert). should-return-typed-errors is partial: the two
`ProjectDatabase`-setting paths and the missing-language-factory path all log
their failure, but `openProject(_:)`'s missing-database guard gives the
caller no signal beyond that log — see
**no-database-open-failure-signal**. must-degrade-gracefully passes because a
missing database, a missing language-service factory, and a missing-on-disk
folder at restore each fall back to a documented, reduced behavior (no
window, no completions, no reopen) rather than crashing or reopening a broken
window. must-restore-state-after-interruption is partial because `restoreOpenProjects()` correctly
separates "never opened" from "flagged open, folder gone," but
`isWindowOpen(repoID:)` maps a genuine database read failure to the identical
`false` result as "was never open," so a transient read error at launch
silently drops a window from the restore set with only a log line to show for
it. must-not-block-main-thread passes because every subprocess- or database-bound
wait this file starts (`ProjectController.open()`/`refreshCheckouts()`, each
service's `shutdown()` inside the task group, `PendingTeardowns.drain()`) is
reached through `await`, releasing the main actor for the suspension.
must-not-log-pii passes because every log call names only a repo's UUID,
name, or path — already visible to the user in the project browser and the
window's own title — and no credential, token, or other secret is logged
anywhere in this file.

