
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |

`must-support-keyboard-and-switch-control` passes because the component overrides no
keyboard-handling behavior of the platform's default; keyboard scrolling
and screen-reader navigation are both provided, unmodified, by the
inherited scroll-container behavior (see Accessibility).

should-separate-ui-logic-and-data is passed: `PanelScrollView` is only the scroll host, pinning its flipped document's width to the viewport and leaving all content to the panels it hosts. must-unit-test-business-logic is failed: no test in the repository's test targets references `PanelScrollView`.

