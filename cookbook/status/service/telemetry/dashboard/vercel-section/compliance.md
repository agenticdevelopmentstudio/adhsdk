
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-honor-retry-after ([adc.guideline.implementing.networking.rate-limiting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c84400d9-83b3-4c4c-83d4-325dfa989202)) | passed | access-patterns |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | access-patterns |
| must-set-connection-and-read-timeouts ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | access-patterns |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | passed | security |

Separation of concerns passes: the file shapes Vercel's answers into the section, with HTTP, the cooldown and project classification in `vercel-api.ts`, the axis in `ranges.ts` and caching in the sectioned-dashboard module. Unit-test coverage passes: the Vercel block of `telemetry-dashboard-sections.test.ts` has a test for every vector, covering selection, domain resolution, counts, breakdowns, window parameters, the roster tie-break, the no-enabled-project and empty-list cases, partial and total failure and the 429 paths. Rate-limit handling passes: the shared cooldown is checked before every call and a 429 ends the load. Retry with backoff is partial: this module does not retry, and the retry with backoff is done one layer up by the sectioned-dashboard cache. Timeout configuration passes: calls are bounded at 20 seconds and domain lookups at 5 seconds in the shared clients. Graceful degradation passes: a project whose count or breakdown fails is reported through `failed` and `incomplete` and the rest of the section is returned. Secure transport passes: all calls go to `https://api.vercel.com` with a bearer token.

