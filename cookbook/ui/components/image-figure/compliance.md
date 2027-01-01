
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-load-large-data-lazily ([adc.guideline.implementing.ui.data-display](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/704fef7e-0e8d-480c-8019-cf84b5fd851b)) | passed | Performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes because the component only chooses between the image and the placeholder and leaves the file lookup and URL safety to the caller, which is the site renderer's `resolveFileRef`. `must-unit-test-business-logic` is partial because the three tests beside the source cover image-figure-001 through image-figure-003, and vectors 004 through 011 have no test yet. `must-fully-support-screen-readers` passes because `alt` is required and names both the image and the placeholder. `must-meet-wcag-aa-contrast` is partial because no ratio is asserted, as the open question on `contrast` records. `must-load-large-data-lazily` passes because the image carries `loading` of `lazy`. `must-degrade-gracefully` is partial because an absent `src` and a client-side load error both end on the placeholder, but an error before hydration is not caught, as the open question on the failure-before-hydration edge case records.

