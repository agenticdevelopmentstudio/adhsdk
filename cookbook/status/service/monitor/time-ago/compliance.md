
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |

`must-unit-test-business-logic` is `passed`: `test/time-ago.test.ts` covers all eleven conformance
vectors with passing assertions. Before it, the source tree had no dedicated test file for
`time-ago.ts`, and neither of its two callers' test files (`integrations-retry.test.ts`,
`vercel-conclusive-backfill.test.ts`, `vercel-deploys-pagination.test.ts`) asserts on the
`ageLabel`/`age`/`detail` string values that `timeAgo` produces — every requirement above
is derived from reading `time-ago.ts` directly, with zero passing assertions behind it.
`should-separate-ui-logic-and-data` passes: this file's only responsibility is elapsed-time
formatting; it performs no I/O, no persistence, and no HTTP work of its own, leaving
timestamp collection to its callers. `should-return-typed-errors` is `failed`: a malformed
`iso` produces an implicit error state (`NaN`, propagated silently through every
comparison) that the function never checks for or handles explicitly — it is not caught,
not validated, and not surfaced to the caller, per
`no-iso-validation`. `should-fail-gracefully-in-production-loudly-in-debug` passes: `timeAgo` never throws or crashes for any
input reachable through its declared parameter types, including the malformed-`iso` case;
it degrades to an incorrect but non-crashing string rather than raising an exception.

