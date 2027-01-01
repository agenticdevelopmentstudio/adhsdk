
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy & Data |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on the source: the textarea's accessible name comes from
`htmlFor`/`id` (T1–T2) and the upload button pairs a visible "Upload .md"
label with the visually-hidden native `<input type="file">`
(must-fully-support-screen-readers passed); every control — textarea, upload button,
quick-reference trigger — is a native or Base UI element reachable by Tab
(must-support-keyboard-and-switch-control passed); the composition uses only `apt-*` tokens with no
raw hex (must-meet-wcag-aa-contrast passed); `EditorToolbar`'s `role="toolbar"`/`aria-label`
and the `Label`↔`Textarea` `htmlFor` association are wired correctly
(should-follow-wai-aria-authoring-practices passed); `label`, `toolbarLabel`, and `placeholder` are all
overridable via props, but the upload control's `Upload .md` button text has
no override (must-make-user-facing-strings-localizable partial); the upload control filters by
`accept` client-side but the source performs no server-side, size, or
encoding validation of the chosen file's content before calling `onUpload`
(should-validate-sanitize-escape-in-order partial); and the editor holds and forwards exactly the
`value`/file content the consumer wires in, nothing more (should-collect-only-what-is-needed
passed). Touch-target sizing and toolbar keyboard-roving are governed by the
composed Button and EditorToolbar recipes, not re-assessed here; User Safety
is omitted because the editor neither moderates nor publicly displays content.
`should-separate-ui-logic-and-data` passes: `markdown-editor.tsx` composes `Label`,
`Textarea`, `EditorToolbar`, and `MarkdownQuickReference`, and its only
non-presentational code — `UploadMarkdownControl`'s file read — is isolated
in its own small subcomponent rather than entangled with the editor's
layout. `must-unit-test-business-logic` is passed —
`markdownEditor.test.tsx` has one test per vector T1 to T14: the label,
controlled value, spell-check default, toolbar presence, quick reference, extras,
upload (including the file-input reset and `accept` list), `disabled`, fill and
the pass-through props.

