
| Check | Status | Category |
|-------|--------|----------|
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | partial | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`must-support-platform-theming` is `partial`: the backdrop takes whatever color its owner supplies, so theming works when the owner re-applies it on a theme change, but the component itself does not track appearance changes (see `backdrop-snapshot`). `should-separate-ui-logic-and-data` passes because the component only pins, clips and paints; the color, the insets and the child all come from its owner. `must-unit-test-business-logic` fails because no test beside the source constructs the component or asserts its pins, insets or backdrop; it runs only as part of the window-controller tests.

