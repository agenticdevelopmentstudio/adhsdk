
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |

Notes: should-separate-ui-logic-and-data passes because
`ProjectScanProgressWindow.swift` does exactly one thing — present and
retire a progress panel — and holds no scan logic, no filesystem access, and
no knowledge of `GitRepoScanner`; the scan itself and the decision to show
this panel both live in `ProjectsCoordinator.swift`. must-unit-test-business-logic
fails because no test file exists for this type anywhere in the repository —
a repository-wide search found only `ProjectScanProgressWindow.swift` itself
and its one caller, `ProjectsCoordinator.swift`, with no
`ProjectScanProgressWindowTests.swift` or equivalent. should-return-typed-errors
passes because the file's one `Optional` unwrap, `guard let window else {
return }` in `present()`, is handled with an explicit guard rather than a
force-unwrap, and represents "no window to act on," not a swallowed error —
the file has no `throws` function and nothing that discards a thrown or
returned error. should-fail-gracefully-in-production-loudly-in-debug passes because that same guard means calling
`present()` on an instance with no window cannot crash; every other public
entry point (`finish()`) is unconditional and cannot fail regardless of
prior call order, as shown by test vectors 018-020. should-search-sdk-before-custom-control
passes because the panel is composed entirely from native AppKit controls —
`NSPanel`, `NSProgressIndicator`, `NSStackView` — with no custom-drawn
progress indicator or window chrome.

