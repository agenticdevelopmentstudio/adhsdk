
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

`should-separate-ui-logic-and-data` passes because `SiteWordmark.tsx` only composes registry lookup, the shared title split and theme tokens into markup, and ships on its own entry point so consumers do not pull in landing-page prose. `must-unit-test-business-logic` passes because `marketing/__tests__/SiteWordmark.test.tsx` covers all seven conformance vectors (T1-T7). These statuses otherwise rest on `SiteWordmark.tsx`: the brand and identity lines are plain text nodes with no ARIA suppression, read in document order (must-fully-support-screen-readers); `text-apt-gold`/`text-apt-text`/`text-apt-text-dim` resolve to runtime theme roles whose rendered contrast is a property of the active theme, not measured or asserted by this component (must-meet-wcag-aa-contrast).

