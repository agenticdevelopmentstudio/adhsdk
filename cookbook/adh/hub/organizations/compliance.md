
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Access Patterns |
| must-define-offline-behavior ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | failed | Access Patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` **passed**: `organizations.ts`/`members.ts` contain zero UI or
presentation code, `wire.ts` is a type-only file, and `index.ts`'s own comment describes the module
as the public surface of a data domain, consumed by a separate presentation layer.
`should-return-typed-errors` **passed**: nothing in either file swallows an error — every failure
either throws `AuthHttpError` (via the shared `authedFetch`) or one of the two hand-authored
friendly `Error`s this recipe documents. `must-unit-test-business-logic` **partial**: `organizations/__tests__/organizations.test.ts`
exercises every conformance vector except `hub-domain-organizations-013` and
`hub-domain-organizations-023`, which describe server-side behavior (the row set per workspace kind,
and one roster row per customer) that the client cannot assert on its own and are skipped. `should-enforce-all-access-control-server-side` **passed**:
neither module performs a client-side permission check of any kind, per
`authorization-enforced-server-side`, deferring the workspace-kind and field-level authorization
splits, the archive role set, and the roster membership gate entirely to the backend.
`should-validate-sanitize-escape-in-order` **partial**: no file client-side validates `slug`/`name`/`description`
character set or length before sending; the backend's own uniqueness constraint and validation are
the sole authority this client deliberately relies on rather than duplicating (see Edge Cases).
`must-handle-documented-error-codes` **passed**: `rethrowConflict`/`isConflict` and the plain `AuthHttpError`
propagation consistently distinguish a slug conflict (`create`/`rename`), a handle-taken conflict
(`restore`), and every other failure, on every method. `should-back-off-with-full-jitter` **failed**: no file
retries a failed organizations/roster request beyond the inherited 401-refresh-and-retry-once,
which is a different, cross-cutting auth concern (see `auth-client`), not a retry of this domain's
own operations. `must-define-offline-behavior` **failed**: neither module defines an offline-cache-first read
path or a queued-write-when-offline behavior; every operation is a live round-trip that fails
outright when the network is unavailable. `should-make-operations-safe-to-repeat` **partial**: `rename`'s PATCH is
a plain field update with no stated idempotency guarantee of its own (unlike the sibling Ecosystems
client's documented locked-value diff), and `create`/`restore` have no idempotency key on the
client side — a client-level retry of either (were one ever added) could not safely be
distinguished from a genuine duplicate request. `should-collect-only-what-is-needed` **passed**: every organization
field this component reads or writes is administrative metadata, and the roster's personal fields
(`email`, `displayName`) are already nulled server-side outside the caller's own ecosystem before
this client ever sees them. `must-make-user-facing-strings-localizable` **failed**: the three hand-authored conflict
messages this recipe documents are fixed English with no lookup table or locale parameter in either
file (see Localization) — a plain, honestly-reported gap, not a hidden one.

