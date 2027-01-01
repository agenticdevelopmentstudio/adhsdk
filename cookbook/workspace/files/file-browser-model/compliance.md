
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes: `FileTreeManager` only orchestrates,
delegating directory scanning/watching to `DirectoryWatchCoordinator`, git
overlay to `GitStatusProvider`, and IDE detection to `IDEDetector`, while
`FileBrowserDirectories` and `FileBrowserRestorationState` are each a single,
independent model. `must-unit-test-business-logic` is partial: `FileBrowserRestorationStateTests`
covers `FileBrowserRestorationState` directly and `FileTreeManagerInjectedProviderTests`
covers `FileTreeManager`'s dependency-injection behavior, but no test file
exercises `FileBrowserDirectories`' `add`/`remove`/`normalize`/
`root(containing:)` methods directly, nor `FileTreeManager`'s debounce or
`apply(_:)` behavior. `should-return-typed-errors` is partial: `GitStatusRefreshResult.unavailable`
is an explicit, named failure case, but the two races recorded above as pending decisions show that a dropped or superseded result currently produces no
signal of any kind. `must-restore-state-after-interruption` passes: `FileBrowserRestorationState`
exists specifically so a host can persist and restore disclosure/selection
across a relaunch. `should-make-operations-safe-to-repeat` passes: `FileBrowserRestorationState.setExpanded`/
`setSelectedPath` and `FileBrowserDirectories.normalize`/`replaceAdditional`
all guard against reporting or reassigning when nothing actually changed.

