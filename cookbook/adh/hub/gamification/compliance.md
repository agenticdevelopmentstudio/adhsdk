
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |

`should-separate-ui-logic-and-data` passes: `gamification.ts`/`wire.ts` contain no
UI-rendering import and no business logic beyond building a path,
choosing an HTTP verb, and shaping a body — a clean, single-purpose
data-access layer consumed by a separate features package.
`must-unit-test-business-logic` is partial: `__tests__/gamification.test.ts`
covers 20 of the 24 conformance vectors with passing tests. Vectors
`gamification-007` and `gamification-008` (mode ordering and
surfaces-default-on are read by consumers, not this module),
`gamification-014` and `gamification-015` (server-side override and
default-protection behavior) are skipped because this module has nothing
to exercise for them. `should-return-typed-errors` passes:
every method lets `authedJson`'s rejection propagate untouched — there is
no `catch` anywhere in either file to silently swallow, so nothing is
ever discarded. `should-validate-sanitize-escape-in-order` is partial: `enc()`
(`encodeURIComponent`) sanitizes every dynamic URL segment against path
injection, but no field-level validation (comparator/tier enum
membership, `lengthDays` 1..366, event-type field length ≤64 chars, or
the level ladder's "start at 0, strictly increasing" shape) happens in
this module — every one of those documented constraints is enforced
only by the TypeScript compiler at the call site or by the backend's 400
response, per `levels-ladder-shape-enforced-serverside` and
`event-type-input-length-precondition`. `must-handle-documented-error-codes` is
partial: every operation's documented status codes (400/404/409) are
recorded in this file's own comments, but the client does not translate
any of them into a caller-facing message of its own — see the
`error-propagation-unmodified` Design Decision above; a caller must read
the raw `AuthHttpError` itself to act on a specific status.

