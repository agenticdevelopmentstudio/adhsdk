
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-support-keyboard-and-switch-control` passes because the source renders a native HTML `<input>`, which is keyboard-operable by default with no custom key handling to verify. `must-fully-support-screen-readers`, `must-meet-wcag-aa-contrast`, and `must-size-targets-for-accurate-input` are `partial`: the source itself provides no accessible name (an external `<label>` is required), its M3 color tokens are resolved outside this file so contrast can't be confirmed here, and its fixed 36px height meets the WCAG 2.5.8 minimum but not Android's or iOS's native minimums. `should-separate-ui-logic-and-data` passes because the component is a thin themed wrapper over the native `<input>` with no business logic beyond the `autoComplete`-precedence guard; `must-unit-test-business-logic` is `passed`: `packages/web/packages/ui/src/__tests__/input.test.tsx` has one passing test per vector (input-001 to input-018), and `autofill.test.tsx` adds depth on the autofill opt-out. Style vectors assert the Tailwind class tokens on the element, since jsdom computes no layout.

