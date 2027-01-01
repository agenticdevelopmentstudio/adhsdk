
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | Performance |

`should-separate-ui-logic-and-data` is `partial`: transport lives in the personas data module and the services
list in `useUserServices`, but the section, the create form, the editor, the models table and the pure
helpers (substitution, label, number format) share one component file. `must-unit-test-business-logic` is
`partial`: `ServicesSection.test.tsx` covers the Save gate, the exit guard and failed Connect and Refresh
requests, and `ModelsTable.test.tsx` covers the Available column, "No longer offered", failed and
out-of-order availability changes and re-enabling; the create modal, the template logic, the number
and price formatting, and a successful Refresh's adopted answer have no test beside them.
`must-handle-documented-error-codes` passes: list, save, delete, connect, refresh, availability and create-form
failures show a message, and a template failure degrades. `must-use-platform-secure-storage` passes for the client: the API key is sent only
when typed, is shown in a password field and is never read back. `should-follow-wai-aria-authoring-practices` passes: the models
table is a native table with header cells and the controls are native elements. `caching`
passes: the services list and the template catalog are each one cached resource, so panes share an entry
and a return to the pane paints from cache while re-reading.

