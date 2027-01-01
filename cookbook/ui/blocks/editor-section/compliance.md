
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The `passed` rows rest on the source's `role="toolbar"` `ButtonBar`, the buttons'
`disabled` wiring to editing/dirty/busy state, the warn badge/span's
`aria-label`/`title` composing into its row button's accessible name, and
color usage limited to `apt-*` tokens (no raw hex, no `!important`); the
`partial` rows rest on `must-meet-wcag-aa-contrast` and `must-make-user-facing-strings-localizable` being token-
and-source-derived facts the source's TSX cannot itself confirm (token contrast
ratios and translated strings live outside this file). `should-separate-ui-logic-and-data`
passes: `editor-section.tsx` owns no state of its own and no visual grammar —
it derives `editing`/`deletable` and maps items to `TopicDetailItem`s, then
delegates all rendering to `ButtonBar`, `TopicDetail`, `Badge`, and
`EmptyState`. `must-unit-test-business-logic` is partial — `editorSection.test.tsx` covers
T1–T20 except the collapsed half of T14 (`listHeader` hidden while the rail is
collapsed), which is skipped because `EditorSection` exposes no collapse control
and jsdom cannot drive the drag-resize.

