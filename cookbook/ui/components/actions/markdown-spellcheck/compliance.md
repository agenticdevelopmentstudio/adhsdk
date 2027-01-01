
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` and `must-support-keyboard-and-switch-control` pass because the toggle and every
apply action are real `<button>` elements with an accessible name (`aria-label`,
including the per-suggestion `Replace "<flagged>" with "<suggestion>"` form) and
`aria-pressed` state. `must-trap-focus-in-modals` passes because the panel is the shared
`Popover`, which supplies Escape/outside-click dismissal and focus restore to the
toggle. `should-follow-wai-aria-authoring-practices` passes because the problem list is a labelled `<ul>` of
`<li>` rows with a real `aria-hidden` error icon. `must-meet-wcag-aa-contrast` and
`must-size-targets-for-accurate-input` are partial because the source uses only `apt-*` tokens and the
shared `Button`'s size variants, but the actual contrast values and pixel
dimensions are defined outside this file. `must-make-user-facing-strings-localizable` fails because
"Checking…", "No issues found.", and the "Spell check is unavailable…" copy are
literal English strings with no i18n layer; `should-store-in-platform-resource-files` is partial
because the toggle's own label is externalized via the `label` prop but those
other strings are not. Security, Privacy and Data, and User Safety are omitted:
the component makes no third-party calls and sends no document content off the device (harper runs offline), stores/collects no
data of its own, and produces no logs (see Logging above). `should-separate-ui-logic-and-data`
passes because the component isolates harper behind the `MarkdownLinter`/
`CreateMarkdownLinter` DI seam, so the UI never references harper directly and
a fake linter can stand in for tests. `must-unit-test-business-logic` is `passed`
because `markdownSpellcheck.test.tsx` has a passing test for each of T1 to T19 (T14 has one for Escape and one for outside click), using a fake `MarkdownLinter` plus a mocked `harper.js` for T9.
