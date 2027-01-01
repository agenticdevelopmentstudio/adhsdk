
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`partial` because the source both satisfies and falls short of this check: the root `<section aria-label>`, the distinct Disclosure/dropdown trigger labels (`trigger-button-labeled-distinctly`), and the `Label htmlFor` on the confirm `Input` give screen-reader users meaningful, unambiguous labels, but the dialog's "Checking…"-to-preview transition has no live region (see the Accessibility section above), so a screen-reader user who already opened the dialog is not told when its content changes.

`should-separate-ui-logic-and-data` passes: `transfer-ownership-section.tsx` imports only shared UI primitives and performs no fetching of its own; the preflight, the workspace list, and the transfer itself arrive as caller-supplied callbacks and props. `must-unit-test-business-logic` passes: `transferOwnershipSection.test.tsx` covers the preview naming who loses access, arming Transfer only when the identifier is typed back exactly (including trimmed and empty labels), the bucket access-group loss, disabling the current owner, same-slug workspaces kept apart by kind, nested targets never being destinations, cancelling while the preflight runs, and never showing a stale preflight.

