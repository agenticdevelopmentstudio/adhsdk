
| Check | Status | Category |
|-------|--------|----------|
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |
| must-honor-retry-after ([adc.guideline.implementing.networking.rate-limiting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c84400d9-83b3-4c4c-83d4-325dfa989202)) | passed | Access Patterns |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-enforce-all-access-control-server-side` passes: `tier` is set exclusively from the
injected `AuthGate`'s resolution, and `requireAdmin` compares only that
server-set context value — no header, cookie, or query parameter is ever
trusted as a tier claim. `must-not-log-pii` passes: the one log statement
in these two files (the hard-cap drop) carries only a count and a fixed
threshold, never a key, IP, or credential; `auth.ts` logs nothing at all.
`must-honor-retry-after` passes: the pre-auth credential routes are capped
per-key with a fixed window, a defined `429` response, and a computed
`Retry-After` header a client can act on. `must-handle-documented-error-codes` passes:
every rejection in these two files resolves to one specific, distinguishable
status (`401`, `403`, `429`) with a JSON body, never a generic failure or a
silent pass-through. `should-separate-ui-logic-and-data` passes: `auth.ts` only
translates a gate's resolution into HTTP and never resolves a credential
itself; `rate-limit.ts` only counts requests and knows nothing about
authentication. `must-unit-test-business-logic` passes: `auth-gate.test.ts` exercises
`requireAuth`'s 200/401 split directly, `rate-limit.int.test.ts` exercises
the limiter's cap, recovery, and IP-spoofing resistance, and
`auth.int.test.ts`/`api-tokens.int.test.ts` exercise `requireAdmin`'s 403
path end-to-end. `should-return-typed-errors` is `partial`: every rejection
these two files themselves produce is explicit, but `requireAuth` does not
wrap its `await gate.authenticate(c.req)` call in a `try`/`catch`, so a
rejected gate promise (a dependency failure, not an unauthenticated caller)
propagates uncaught rather than being mapped to a specific status by this
file — a deliberate scope boundary per the `AuthGate` contract (see Edge
Cases), but still a case where this file itself does not produce the final
error response. `should-collect-only-what-is-needed` passes: `rate-limit.ts` retains only
the derived IP key and a count/reset timestamp per bucket — no request
body, path, or other request data is captured by the limiter — and `bearer`
returns a substring of one header with no further extraction.

