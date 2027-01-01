
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

Statuses rest on `GroupView.swift`: `should-search-sdk-before-custom-control` reflects the
card being built from `NSStackView`/`ThemedBox` rather than a custom-drawn
control; `should-make-operations-safe-to-repeat` is `partial` because `viewDidMoveToSuperview`
activates a fresh width constraint on every attach without removing one from
a prior superview (see Design Decisions); and `must-fully-support-screen-readers` is
`partial` because no accessibility grouping ties the header to
`cardView`/`rowStack` (see Accessibility).

should-separate-ui-logic-and-data is passed: `GroupView` owns only the card layout (a title header, rows with separators and self-hiding rows) via its private `CardRow`, while row content, explanations and visibility come from the views added to it. must-unit-test-business-logic is partial: no dedicated `GroupViewTests.swift` exists, but `EditableTableCardUpdateTests.swift` (rows reopening around a hidden `ExplanationView` and a `ConditionalView`), `SettingsSearchIndexTests.swift` and `KeyCommandsPanelHierarchyTests.swift` construct real `GroupView` cards and assert on their contents and nesting; separator updates and the width-constraint behavior are untested.

