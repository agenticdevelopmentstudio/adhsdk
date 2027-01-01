
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`must-fully-support-screen-readers` is partial because the component registers no
accessibility-grouping role for its row list (see Accessibility);
`must-support-keyboard-and-switch-control` passed because the source overrides
no key-view loop, first responder, or key-equivalent, leaving AppKit's
automatic tab order across the arranged rows intact.

`should-separate-ui-logic-and-data` is `passed` because `PermissionsPanelView` only arranges one `PermissionRowView` per permission and decides when to refresh (on appearing, on app reactivation and after an action); status reading belongs to the injected `PermissionChecking` and card rendering to the row. `must-unit-test-business-logic` is `failed` because no test references `PermissionsPanelView`: `PermissionRowViewTests.swift` covers only the row, so the panel's newest-refresh-wins serialization and its activation observer have no test.

