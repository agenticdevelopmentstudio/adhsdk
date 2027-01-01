
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-format-with-locale-apis ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |

`should-separate-ui-logic-and-data` passes because the function does one conversion and leaves
null, stringify and truncate formatting to its callers. `must-unit-test-business-logic` passes: `display.test.ts` has one test per conformance
vector (display-001 to display-013), including the non-finite, wrong-type, wrong-name
and `RangeError` cases. `should-return-typed-errors` is partial because
the out-of-range case throws without a guard or a documented message, though the
error is not swallowed. `must-format-with-locale-apis` is partial because the output is
a fixed UTC ISO string, deliberately matching the other timestamp columns, rather
than a locale-formatted date.

