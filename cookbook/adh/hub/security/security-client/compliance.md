
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | partial | Security |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes: `tokens.ts`, `bucket-access.ts`, and `wire.ts` contain zero UI or
presentation code — both the module's own comments and `index.ts` describe it as the public surface
of a data domain, consumed by a separate presentation layer. `must-unit-test-business-logic` passes: `security/__tests__/security.test.ts`
covers all 24 conformance vectors, exercising every one of `tokensApi`'s methods and
`bucketAccessApi`'s methods against a stubbed `fetch`. `should-return-typed-errors` passes: nothing in either file swallows an
error — every failure either throws `AuthHttpError` (via the shared `authedFetch`) or, at the three
`rethrowConflict` sites, a plain translated `Error`; nothing is caught and discarded.
`should-enforce-all-access-control-server-side` passes: neither client performs a client-side permission check of any
kind, per `server-side-grant-and-ceiling-validation` and `server-side-seeded-group-protection` —
grant-target validity, the bucket ≥ type ≥ row ceiling, and the seeded group's delete protection are
all enforced entirely by the backend. `should-keep-access-tokens-short-lived` is `partial`: `mint`/`revoke` support an
optional expiry and on-demand revocation, but this client enforces no minimum or maximum token
lifetime and performs no rotation of its own — a deliberate difference from a short-lived session
access token (these are long-lived personal API tokens by design, per `ApiTokenRow`'s `expiresAt:
string | null` allowing "never expires"), but the check's stated bar ("short-lived (5-15 min) with
refresh token rotation") is not met by this token model, and this recipe records that gap rather than
mark the check inapplicable to a security-relevant credential-issuing surface. `must-handle-documented-error-codes`
is `partial`: `createGroup`, `updateGroup`, and `addMember` translate their one documented conflict
code into a friendly message, but `deleteGroup`, `upsertGrant`, `deleteGrant`, `mint`, and `revoke`
offer no per-status handling beyond the generic `AuthHttpError` propagation every non-2xx response
already gets. `should-make-operations-safe-to-repeat` is `partial`: `upsertGrant` is a true upsert via `PUT` and is
idempotent by construction; `createGroup` and `addMember` are not idempotent themselves but turn a
retried duplicate into a detectable `409` via the backend's uniqueness constraint; `mint` has neither
property — per `token-mint-retry-duplication`, a retried `mint` can silently issue a second, live
credential with no way for the caller to detect or reconcile it from this module alone.

