
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |

`must-unit-test-business-logic` passes: `time-ago.test.ts` asserts every bucket and every bucket
boundary. `should-separate-ui-logic-and-data` passes: the file only formats, and it leaves the clock
to `useNow` and the surrounding wording to the components. `properties-of-good-tests` passes:
the tests use a fixed `BASE` instant and no real clock, so they are fast, isolated and
repeatable. `should-return-typed-errors` is partial: an unparseable timestamp is not checked
and instead comes out as the visible string `NaNd`, which is never thrown or reported to
the caller, and no test covers that path.

