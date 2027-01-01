
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

These statuses rest on `ViewportShell.tsx` rendering a plain `<div>` with only class-list attributes and no ARIA overrides (`should-follow-wai-aria-authoring-practices`, `must-fully-support-screen-readers`), and on `base.css` locking `html`/`body` scroll while declaring no `overflow: auto` anywhere in the `viewport` package's own CSS, leaving reachability of tall content dependent on a scrollable region the consumer supplies (`must-support-keyboard-and-switch-control`, partial). `should-separate-ui-logic-and-data` passes because the keyboard-inset measurement logic is delegated entirely to the `useKeyboardInset` hook, so rendering is separated from inset measurement; `must-unit-test-business-logic` passes because `ViewportShell.test.tsx` covers every vector.

