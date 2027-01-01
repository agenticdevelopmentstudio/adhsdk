
| Check | Status | Category |
|---|---|---|
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-meet-wcag-aa-contrast` is partial because `stat.tsx` colors the value and label only
through `apt-*` tokens — no raw hex, no `!important` — without itself asserting a
measured ratio. `should-follow-wai-aria-authoring-practices` passes because the component renders plain,
non-interactive `<span>`/`<div>` elements with no ARIA misuse. `must-support-platform-theming`
passes because every color comes from the shared `apt-*` theme tokens, which the
`apt-*` theme CSS defines for light and dark. `StatRow`/`Stat`
are pure presentation over props with no business logic (should-separate-ui-logic-and-data
passed), and `stat.test.tsx` directly renders both and asserts on tone-class output
(must-unit-test-business-logic passed).

