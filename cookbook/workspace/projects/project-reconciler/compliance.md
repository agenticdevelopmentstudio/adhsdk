
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

Notes: should-separate-ui-logic-and-data passes because `ProjectReconciler.swift` does
exactly one thing — match scan results against known rows — and delegates
walking the filesystem to `GitRepoScanner`, persisting rows to
`ProjectDatabase`, and presenting progress to `ProjectsCoordinator` and its
progress window, none of which leaks into this file. must-unit-test-business-logic is
partial: `ProjectReconcilerTests.swift` exercises every branch of `plan(...)`
directly (inserts, unchanged, remote updates, remote-based moves,
name-based moves, ambiguous moves, move-before-insert ordering, deletes, and
the summary counts) and `uniqueName(forPath:taken:)`'s escalation directly,
but `repositoryExists(atPath:)` is only ever exercised incidentally, as the
default `isStillARepository` argument hitting the real filesystem at
ephemeral test paths, never by a dedicated test asserting its true/false
contract against a constructed `.git` entry, and `uniqueName`'s
exhausted-fallback branch has no test at all. should-make-operations-safe-to-repeat
passes: the doc comment and `testAnUnchangedRepoProducesNoWrite`'s own name
tie the exact-path pass's "no update when nothing changed" behavior directly
to re-running a scan over an unchanged tree producing no database write.
must-detect-corrupt-data is partial because of the pending decision on
duplicate-scanned-path-handling: overlapping scan roots can report one
directory twice and silently produce two rows for it, with nothing in this
file detecting it. Duplicate `existing` rows are excluded by the `git_repo`
table's `UNIQUE` path constraint rather than by this file.

