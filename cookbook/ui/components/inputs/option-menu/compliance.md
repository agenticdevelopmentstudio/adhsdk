
| Check | Status | Category |
|---|---|---|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-support-keyboard-and-switch-control` and `must-trap-focus-in-modals` pass on the trigger's Enter/Space/ArrowDown activation, the full arrow/Enter/Escape/OK keyboard model, and focus returning to the trigger on close. `must-fully-support-screen-readers` and `should-follow-wai-aria-authoring-practices` are partial because the source's Other row is a `role="option"` that contains a focusable `<input>` and `<button>`, a nesting that departs from a plain listbox/option tree (see Accessibility). `must-make-user-facing-strings-localizable` fails because the OK button's label is hard-coded with no prop (see Localization). The keyboard-nav/selection state machine is defined as local functions inline in the component body rather than an extracted hook (should-separate-ui-logic-and-data: partial), while `optionMenu.test.tsx` renders `OptionMenu` and exercises arrow-nav commit, click commit, Escape, and the Other-row input with real assertions (must-unit-test-business-logic: passed).

