
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` and `must-support-keyboard-and-switch-control` rest on the `aria-label`/role wiring described in Accessibility and the delegation to `ListChooser`'s keyboard model (**delegate-list-behavior**); `must-size-targets-for-accurate-input` is `partial` (see **min-touch-target-controls**) because the source sets no explicit sizing for the trigger or chip-remove controls, so compliance depends on inherited styling this file can't verify. `should-separate-ui-logic-and-data` is `passed` because the list/keyboard/add-new logic lives entirely in `ListChooser`, leaving this file only the single/multi selection semantics; `must-unit-test-business-logic` is `passed` because `entityChooser.test.tsx` renders `EntityChooser` directly and exercises both single and multi selection.

