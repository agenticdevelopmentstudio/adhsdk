
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | failed | Access Patterns |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | failed | Access Patterns |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes: `profile.ts`/`usage.ts`/`wire.ts` contain zero UI or presentation
code — all three files are, per `index.ts`'s own comment, the public surface of a data domain
consumed by a separate presentation layer (the Settings > Profile editor and the public UserCard).
`must-unit-test-business-logic` is `partial`: `profile.test.ts` and `conformance-vectors.test.ts` together
cover every runtime operation in `profile.ts` and `usage.ts` (26 of the 34 vectors pass). Eight
vectors are skipped because they assert a doc comment, a type-level constraint, or the absence of
something across the source, which a runtime assertion cannot exercise: 025, 026, 028, 029, 030,
031, 033, and 034. `should-return-typed-errors` passes: nothing in these three files swallows
an error — every failure either propagates from `authedJson`/`authedRequest` unmodified or is a
compile-time-only constraint (the wire types); per `violation-handling-inherited`, no `try`/`catch`
anywhere in `profile.ts`/`usage.ts` intercepts a rejection. `must-use-platform-secure-storage` passes: this module
persists nothing of what it handles to any client-side store, per `no-client-side-storage-of-
sensitive-fields` — there is no insecure (or secure) storage of these fields to evaluate, only their
complete absence from any store. `must-handle-documented-error-codes` is `failed`: no function in
`profile.ts`/`usage.ts` maps any HTTP status to a friendlier error or a documented fallback (no
`isNotFound`/`isConflict`/`rethrowConflict` call anywhere in these two files); every failure surfaces
as the generic error `authedJson`/`authedRequest` throws, with zero per-status branching. 
`must-paginate-collection-endpoints` is `failed`: `listSocialLinks`, `listAddresses`, and `getUsageSummary` all
return unpaginated collections with no limit or cursor parameter and no truncation signal to the
caller. `should-collect-only-what-is-needed` passes: every write body carries exactly the caller-writable fields
`write-shapes-exclude-server-managed-fields` names, with the server managing identity, tenancy,
ownership, and sync fields; no extra field is collected or appended by this module. `must-not-log-pii`
passes trivially: none of the three given sources contains a single logging call, so no PII can
leak through logging here.

