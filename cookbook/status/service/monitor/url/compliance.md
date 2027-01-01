
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |

`must-unit-test-business-logic` is `passed`: `test/url.test.ts` covers all eleven conformance vectors
with passing assertions. Before it, the source tree contained no test file that imports
or exercises `hostOf` or `projectPageUrl` — `status-server/test/peer-base-url.test.ts` is the
only URL-related test file in that directory, and it covers a different module; every
behavior in this recipe is derived from reading `url.ts` directly and from tracing its three
call sites (`deploy-view.ts`, `sync.ts`, `routes/reads.ts`), not from a passing assertion.
`should-separate-ui-logic-and-data` passes: this file owns exactly one concern — deriving a display host
and a stable project-page link from a URL string — with no rendering, storage, or network
code of its own; the files that call it each keep their own concern (link assembly, monitor
retirement, DTO mapping) separate from the URL parsing itself. `should-return-typed-errors`
passes: both functions wrap their only failure-prone operation, the `URL` constructor, in an
explicit `try`/`catch` with a defined fallback — the original input string — rather than
letting a malformed URL propagate an uncaught exception to the caller; the caught error
object is discarded, but the fallback it triggers is a deliberate, documented passthrough
(per `projectPageUrl`'s own doc comment), not a silently ignored failure.

