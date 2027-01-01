
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy & Data |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` is `partial`: the component adds no accessible name,
text alternative, or table alternative for the plot; only the chart library's
default accessibility layer (focusable region, arrow-key tooltip navigation)
exposes the data beyond the visual chart and hover tooltip. `must-meet-wcag-aa-contrast` is `partial`: all
colours are theme tokens whose resolved values cannot be determined from the
component. `should-store-in-platform-resource-files` is `partial`: the only fixed literal is the
tooltip's em dash, and every other string comes from the caller.
`should-collect-only-what-is-needed` passes: the component only draws what it is given and keeps
nothing. `should-separate-ui-logic-and-data` passes: `time-series-chart.tsx` only
presents points and series supplied by the caller, holding no data fetching,
aggregation, or state. `must-unit-test-business-logic` passes: `timeSeriesChart.test.tsx` covers vectors
T1 through T10 with passing tests.
