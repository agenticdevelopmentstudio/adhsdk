
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

Notes: should-separate-ui-logic-and-data passes because `ProjectTabReconciler.swift`
does exactly one thing — decide keep/add/drop from given state — and
delegates walking the filesystem to the injected `existsOnDisk` closure,
persisting the result to `ProjectDatabase`, and presenting the reconciled
window to `ProjectController`, none of which leaks into this file.
must-unit-test-business-logic is partial: `ProjectTabReconcilerTests.swift` exercises
`plan(...)`'s add/keep/drop branches, the mounted-versus-unmounted boundary,
the symlink-resolution case, and both `makeRecords` invariants directly, but
`arrangement(of:activeTabID:)` has no dedicated test in this file at all,
and no test exercises the real, non-overridden
`volumeIsMounted(for:projectDirectory:)` against an actual resource-value
failure. should-return-typed-errors is partial because of the pending decision on
volume-lookup-failure-handling: `volumeURL(of:)`'s `try?` turns a thrown
resource-value error into the same `nil` that a legitimately absent volume
URL produces, and that ambiguity feeds directly into a permanent-deletion
decision. should-make-operations-safe-to-repeat passes: every function in this file is a
pure, synchronous computation over its arguments with no stored state, so
calling `plan(...)` again with the same stored tabs, checkouts, and
filesystem state MUST reproduce the same `Plan` (see
`reconciler-no-mutation-of-inputs`, `reconciler-synchronous-non-throwing`).
must-detect-corrupt-data is partial: the pending decision on
volume-lookup-failure-handling can permanently drop a record whose mount
status was never established, while duplicate checkout directories rest on
the caller precondition in **duplicate-checkout-directory-handling**.

