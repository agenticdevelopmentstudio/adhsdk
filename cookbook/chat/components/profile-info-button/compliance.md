
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`must-fully-support-screen-readers`, `must-support-keyboard-and-switch-control` and `should-follow-wai-aria-authoring-practices` pass because the root is a native anchor with an `href`, an `aria-label`, and an `aria-hidden` glyph. `must-size-targets-for-accurate-input` is partial because the visible circle is 22px by default and the source adds no larger hit area. `should-separate-ui-logic-and-data` passes because the component holds only markup and a class name, and all styling lives in a separate opt-in stylesheet. `must-unit-test-business-logic` is partial because `ProfileInfoButton.test.tsx` covers vectors 001 to 007, 012 and 014, while 008 to 011 (placement, size, theme tokens, hover and focus highlight) and 013 (overflow clipping) are skipped: they depend on real layout, `var()` resolution and pseudo-class styling that jsdom does not provide.
