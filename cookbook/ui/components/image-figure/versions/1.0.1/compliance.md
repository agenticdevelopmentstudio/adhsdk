
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |
| [adc.check.accessibility.screen-reader-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0720ed85-3747-546a-b2ed-6a909f44dd43) | passed | Accessibility |
| [adc.check.accessibility.contrast-ratio](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a344a531-d87a-5c07-9e1d-747f8105bafa) | partial | Accessibility |
| [adc.check.performance.lazy-loading](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/93049d53-e8e2-5ea3-8a3a-9eb07e60d0e2) | passed | Performance |
| [adc.check.reliability.graceful-degradation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9a57e6ff-2e53-5163-8cce-6783d44f6b9f) | partial | Reliability |

`separation-of-concerns` passes because the component only chooses between the image and the placeholder and leaves the file lookup and URL safety to the caller, which is the site renderer's `resolveFileRef`. `unit-test-coverage` is partial because the three tests beside the source cover image-figure-001 through image-figure-003, and vectors 004 through 011 have no test yet. `screen-reader-support` passes because `alt` is required and names both the image and the placeholder. `contrast-ratio` is partial because no ratio is asserted, as the open question on `contrast` records. `lazy-loading` passes because the image carries `loading` of `lazy`. `graceful-degradation` is partial because an absent `src` and a client-side load error both end on the placeholder, but an error before hydration is not caught, as the open question on the failure-before-hydration edge case records.

