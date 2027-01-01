
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | failed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The native `<button>` element with rest-prop passthrough satisfies must-fully-support-screen-readers, must-support-keyboard-and-switch-control and should-follow-wai-aria-authoring-practices. `must-size-targets-for-accurate-input` is `failed`: the shipped stylesheet gives a height of about 35px, under the 44px target of WCAG 2.5.5 (it does meet the 24px minimum of WCAG 2.5.8). `must-meet-wcag-aa-contrast` is `partial`: with the default tokens, primary text on its accent background is about 8:1, but destructive text on its dim red fill is about 4:1, under 4.5:1. `should-separate-ui-logic-and-data` passed: `SettingsButton.tsx` is pure presentation over props. `must-unit-test-business-logic` is `partial`: `SettingsButton.test.tsx` covers settings-button-001 to 011, 013 and 014; settings-button-012 (the closed variant set) is skipped because it is a compile-time check and vitest does not type-check.
