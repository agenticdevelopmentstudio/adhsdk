
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | security |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | partial | security |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | access-patterns |

Each of the five Apple files has one clear responsibility (data shapes,
shared notes sub-rail, and three thin per-collection topic providers that
each only render/dispatch and delegate persistence to the injected
`InvitationsDataSource`), and the web side splits wire types from the
request-shaping client the same way — **should-separate-ui-logic-and-data** passes.
**must-unit-test-business-logic** passes: `InvitationsTopicsTests.swift` exercises all three Apple topics and the shared notes rail (vectors 001-019), and `packages/web/packages/data/src/invitations/__tests__/invitations.test.ts` covers the web client (vectors 020-024) with a stubbed `fetch`. **should-return-typed-errors** is partial: the Apple side wraps every error
uniformly through `HubError.wrap`, and three of the web side's four methods
handle their own failure path explicitly, but `preview`'s bare `fetch` call
is not guarded against a network-level failure despite the source's own
"Never throws" doc comment — the
**preview-network-failure-rejects** requirement. **must-use-platform-secure-storage** passes: neither
`invitations.ts` nor `wire.ts` stores the `password`, `token`, or
`refreshToken` values they handle — they are forwarded and returned only,
per **token-and-password-handling** — so this component itself never needs,
and never uses, platform secure storage. **should-keep-access-tokens-short-lived** is partial: the
web client receives a `token`/`refreshToken` pair from `accept` and
`registerWithInvite`, but neither issues, refreshes, nor rotates them
itself, and lifetime/rotation policy is not defined anywhere in these two
given files — that responsibility belongs to the caller's own token store.
**must-not-log-pii** passes trivially: none of the seven given sources
contains a single logging call, so no PII can leak through logging here.
**should-collect-only-what-is-needed** passes: every DTO and form on both platforms carries
only the fields its own screen or endpoint needs (contact fields, note
content, or the four `registerWithInvite` fields), with no superfluous data
collected. **must-handle-documented-error-codes** is partial: the Apple side handles
every `InvitationsDataSource` failure identically via `HubError`, but the
three divergent web strategies documented under **Error states** mean a
caller of `invitations.ts` cannot assume one uniform error shape across its
four methods.

