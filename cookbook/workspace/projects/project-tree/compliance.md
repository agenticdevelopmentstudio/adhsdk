
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | Best Practices |

Notes: should-separate-ui-logic-and-data passes because `ProjectTree.swift` builds and
sorts an in-memory node graph only — no `NSOutlineView`, no `NSView`, and no
persistence or network code — leaving the tree's rendering entirely to
`ProjectBrowserViewController` and the `GitRepo` data shape to `GitRepo.swift`.
must-unit-test-business-logic is partial because `ProjectTreeTests.swift` exercises
home-relative truncation, the outside-home leading slash, folder-before-project
sorting, registry-sourced naming, distinct-path folders, display order, and
the empty-input case (PT-001 through PT-008), but has no test for a duplicate
leaf path (PT-009) or for the folder/project path collision this recipe flags
as `project-tree-leaf-path-collision` (PT-010) — both are traced to the
source's control flow rather than to an assertion in the given suite.
properties-of-good-tests passes because every test in `ProjectTreeTests.swift` is
a synchronous, `@MainActor`-isolated `XCTAssertEqual`/`XCTAssertTrue` call
against a locally constructed `[GitRepo]` array and a fixed `home` URL, with
no shared fixture, no I/O, and no ordering dependency between tests.

