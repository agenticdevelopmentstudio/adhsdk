
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The three accessibility statuses are `partial` because this component adds no semantics of its own and none were verified here: `button-pressable.tsx` forwards every prop other than the five intercepted pointer handlers unchanged (so any `aria-*`/label props a caller supplies reach the rendered element untouched), registers no keyboard handling (Space/Enter activation stays with the underlying Base UI `Button` primitive), and reflects press state via the plain `data-pressed` data attribute rather than any ARIA role or state. Role, label and keyboard behavior belong to the primitive and `button.tsx`; see the Compliance results in [adhsdk.ingredient.ui.components.actions.button](cookbook:f3c25236-d72f-4a7b-839a-b7f335b3acd0).
Best-practices statuses reflect that the held/pressed pointer state machine
is inlined in this component's own render rather than separated apart from
it — splitting the file from `button.tsx` keeps interactivity apart from the
plain module, but not apart from this file's own rendering
(should-separate-ui-logic-and-data: partial) — and that `buttonPressable.test.tsx`
covers all 28 conformance vectors of `PressableButton`
(must-unit-test-business-logic: passed).
