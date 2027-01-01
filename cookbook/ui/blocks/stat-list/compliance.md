
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | partial | Platform Compliance |
| must-contain-template-sections-in-order ([adc.guideline.cookbook.recipe-quality.template-conformance](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e48a04d7-c479-427d-9d8e-fe9e9b990c77)) | passed | Artifact Formatting |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The dot carries no `aria-label` and the label + trailing text are the accessible content, but the dot's tone is color-only, hence `partial` (must-fully-support-screen-readers); `StatListRow`/`StatList` render a semantic `li`/`ul`
when `as` requests one (should-follow-wai-aria-authoring-practices); styling is expressed entirely through
`apt-*` token classes with no raw hex or `!important`, though the dark-mode/
high-contrast wiring those tokens resolve to lives in the themes package rather
than in this source, hence `partial` (must-support-platform-theming); and the section uses the Check/Status/Category table format with linked, catalog check ids
(must-contain-template-sections-in-order); `StatListRow`/`StatList` are pure presentation assembled from
`StatusDot` and caller content with no business logic (should-separate-ui-logic-and-data
passed), and `statList.test.tsx` directly renders both and asserts on their DOM
output (must-unit-test-business-logic passed).

