
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` rests on the shared `Label` giving the control a
meaningful, programmatic name from the caption (**associate-label-implicitly**)
and on `errorId` naming the error line for `aria-describedby`
(**name-error-line**); `should-follow-wai-aria-authoring-practices` rests on `Field` composing native
`<label>` and text elements rather than custom ARIA roles.
`should-separate-ui-logic-and-data` passes: `field.tsx` has no logic beyond choosing
which layout classes to apply and composes `Label`/`FieldFootnote` rather
than reimplementing them. `must-unit-test-business-logic` is passed — `field.test.tsx` carries one test per
conformance vector (T1–T11), covering hint/error swapping, `errorId`, the
omit-when-empty case, click-to-focus, the inline grid layout and the stacked
default, and the CSS-driven uppercase caption.
