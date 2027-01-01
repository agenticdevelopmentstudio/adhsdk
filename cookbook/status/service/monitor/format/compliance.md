
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |

`must-unit-test-business-logic` is `passed`: `format.test.ts` carries one test per conformance vector (001-013) across `commitFullMessage`, `shortSha` and `commitFirstLine`, including the purity check that no spied `fetch` or `console` call happens. `separation-of-
concerns` passes: this file owns exactly one concern, commit-display formatting, and its
own header comment frames its reason for existing as removing that concern from the
fetchers and row builders that used to duplicate it. `should-return-typed-errors` passes:
none of the three functions has an error path to swallow — there is no exception handling
and no I/O that could fail — and the `null` each returns for absent or empty input is a
deliberate, documented sentinel value (per the requirements above), not a caught or ignored
failure.

