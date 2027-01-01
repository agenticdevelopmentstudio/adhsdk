
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Accessibility checks are not listed because the anchor has no interactive element of its own; keyboard operability belongs to the composed trigger and panel (see [adhsdk.ingredient.popover](cookbook:c61a220c-b63e-4dcd-a12b-715de20f7b5d)). `PopoverAnchor.tsx` is nothing but a positioning `<div>` with no business logic (should-separate-ui-logic-and-data passed), and `PopoverAnchor.test.tsx` covers nine of the eleven conformance vectors (must-unit-test-business-logic partial). anchor-009 and anchor-011 are skipped because they depend on layout and hit-testing, which jsdom does not provide.

