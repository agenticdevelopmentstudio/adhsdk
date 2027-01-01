
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-load-large-data-lazily ([adc.guideline.implementing.ui.data-display](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/704fef7e-0e8d-480c-8019-cf84b5fd851b)) | partial | performance |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

Parsing, fencing and class-list logic live in small pure helpers (`prettyJson`, `fenceCode`, `proseClassName`) and Markdown rendering stays in `MarkdownRenderer`, so the component only chooses between two paths: that meets should-separate-ui-logic-and-data. Unit-test coverage passes: the helpers have tests and `jsonRenderer.test.tsx` covers all 14 vectors against the component. Performance is partial: the size limit protects the page from a slow highlight, but the pretty-print itself runs synchronously on the render thread for any size. Semantic markup passes because output is a `pre` and `code`: `pre.shiki` for valid JSON and for the oversized plain path, and a bare `pre` for invalid text, which is fenced with no language and so is not highlighted. `jsonRenderer.test.tsx` asserts `pre.shiki` wherever the source produces it. Keyboard navigation is partial: below the limit the shiki `pre` is focusable, but the open question on `keyboard-scroll` remains for the oversized plain `pre`, which is not. must-make-user-facing-strings-localizable fails on the open question on `note-string`.

