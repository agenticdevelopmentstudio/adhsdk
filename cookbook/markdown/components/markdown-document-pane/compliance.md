
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

The pane contains no logic beyond one boolean (`dirty` or `conflict`) and one null check; saving, conflicts and editing are delegated to the bar, the document hook and the editor, so should-separate-ui-logic-and-data passes. The test file covers all eleven vectors (bar placement, read-only, a pending draft or conflict, host children, pre-load, editor value and change, prop forwarding, the standalone body, `noun` and `messages`), so must-unit-test-business-logic passes. Every control is inside the bar and the editor and the pane adds none, so keyboard navigation passes by delegation. The pane's own elements are plain `div` elements with `data-slot` attributes and no landmark or role, so should-follow-wai-aria-authoring-practices is partial.

