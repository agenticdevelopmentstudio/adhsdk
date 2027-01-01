
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |
| must-load-large-data-lazily ([adc.guideline.implementing.ui.data-display](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/704fef7e-0e8d-480c-8019-cf84b5fd851b)) | passed | Performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

should-separate-ui-logic-and-data passes because these four files are pure model/logic
— `FileTreeConfig` a passive value, `FileTreeNode` a tree node, `FileSystemWatcher`
an FSEvents wrapper, `DirectoryWatchCoordinator` the orchestrator — with no
view or presentation code of any kind. must-unit-test-business-logic is partial:
`FileTreeNodeTests` covers only package-extension detection, and
`DirectoryWatchCoordinatorTests` covers only the sync/merge-identity
lifecycle; neither `FileSystemWatcher` nor `FileTreeConfig` has a test file,
and `loadChildren`'s sorting, ignore-pattern filtering, and
`handleChanges`'s per-directory reload path are exercised by no given test.
should-return-typed-errors is partial because `attributesOfItem`,
`contentsOfDirectory`, and `resourceValues` failures are all discarded via
`try?` with no propagated error and no distinguishing signal between "empty"
and "failed to read" (`node-load-children-read-failure-empty`,
`node-attribute-read-tolerant`). must-not-block-main-thread passes because every
filesystem read in `fullSync()`, `handleChanges(_:)`, and
`loadChildrenIfNeeded()` is explicitly dispatched to
`DispatchQueue.global(qos: .userInitiated)`, with only pointer-swap
assignments happening back on the main queue. must-load-large-data-lazily passes because
`loadChildren` reads exactly one directory level per call by design, and
`loadChildrenIfNeeded()`/`childrenLoaded` gate every deeper read until a
caller actually asks for it. must-degrade-gracefully passes because a failed
`FSEventStreamCreate` call is logged and left retryable rather than crashing
the coordinator, and an unreadable directory degrades to an empty listing
rather than propagating a fatal error.

