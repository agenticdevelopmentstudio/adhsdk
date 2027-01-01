
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Notes: should-separate-ui-logic-and-data passes because `GitRepo.swift` holds only data
shape and trivial, filesystem-free derived accessors (`url`, `defaultName`,
`leafName`, `found`, `summaryText`); scanning the disk lives in
`GitRepoScanner`, matching found results against known rows lives in
`ProjectReconciler`, and persisting rows lives in `ProjectDatabase` — none of
that infrastructure or business logic leaks into this file. must-unit-test-business-logic
is partial because `GitRepo.swift` has no dedicated test file of its own;
`GitRepoScannerTests.swift` exercises `ScannedGitRepo.leafName` incidentally and `ProjectReconcilerTests.swift` exercises
`ProjectScanSummary.summaryText` through two scenarios, but
`GitRepo.url`, `GitRepo.defaultName(forPath:)`, both types' `Equatable`
conformance, and the `removed`-excluded-from-`found` behavior have no test
anywhere in the given sources.

