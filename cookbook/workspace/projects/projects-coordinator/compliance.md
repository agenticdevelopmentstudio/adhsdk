
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | partial | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

Notes: should-separate-ui-logic-and-data passes because `ProjectsCoordinator` owns
exactly the `repos` list, the scan/reconcile/persist sequencing in
`finishScan`, and command/menu registration, while delegating every
directory walk to `GitRepoScanner`, all match/insert/update/delete
arithmetic to `ProjectReconciler`, all persistence to `ProjectDatabase`,
and all window presentation to `ProjectOpening`/`ProjectChooserWindow`/
`ProjectScanProgressWindow` — its own doc comment states it knows a
project only as "a row, not a file." must-unit-test-business-logic fails because no
test file exists anywhere in the repository for this type (no
`ProjectsCoordinatorTests.swift`), so every behavior documented above,
including the pending decisions and gaps above, is currently unverified by any
automated test. should-return-typed-errors is partial because four of the six
database-touching call sites (`rename`, `openProject`, and `finishScan`'s
insert/update/delete loops) catch and log their failure, but two — the
`database.allRepos()` reads in `init`/`reload()` and `database.checkpoint()`
in `stop()` — swallow through `try?` with no log call at all (see
**database-read-failure-unsignaled**, **stop-checkpoint-failure-unsignaled**).
must-restore-state-after-interruption is partial because `init`'s load and `reload()`'s refresh
from `database.allRepos()` are this feature's whole recovery mechanism
after a process restart, but a failed read on either path is
indistinguishable from a database that is genuinely empty — there is no
signal a caller or a future launch could use to tell the two apart.
must-detect-corrupt-data is partial because `finishScan`'s insert and delete loops
keep `summary`'s counts truthful to what was actually written on a caught
failure, but the update loop does not (see
**finish-scan-updates-no-decrement-on-failure**), so `lastScanSummary` can
overstate how many rows were actually updated whenever one `database.update`
call in a scan fails.

