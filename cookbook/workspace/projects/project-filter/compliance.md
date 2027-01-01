
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | Best Practices |

Notes: should-separate-ui-logic-and-data passes because `ProjectFilter.swift` contains
only the substring-search and repo-matching logic — no `NSView`, no
`NSOutlineView`/`NSTableView` code, and no persistence — leaving row
construction to `ProjectBrowserViewController`/`ProjectRowView` and
`BreadcrumbPopoverViewController`, and leaving the `GitRepo` data shape to
`GitRepo.swift`. must-unit-test-business-logic passes because
`ProjectFilterTests.swift` exercises both public functions with meaningful
assertions: anywhere-in-text matching, case-insensitivity, multiple
occurrences, an empty query on both functions, a non-matching query on both
`ranges(of:in:)` and `matches(_:query:)`, and both the name- and
path-matching branches of `matches(_:query:)` (see PF-001 through PF-009).
properties-of-good-tests passes because every test in `ProjectFilterTests.swift`
is a synchronous, in-memory `XCTAssertEqual`/`XCTAssertTrue`/`XCTAssertFalse`
call against a locally constructed `GitRepo` or literal string, with no
shared fixture, no I/O, and no ordering dependency between tests — each is
fast, isolated, repeatable, and self-validating on its own.

