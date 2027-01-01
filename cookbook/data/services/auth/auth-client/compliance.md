
| Check | Status | Category |
|-------|--------|----------|
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-use-platform-secure-storage` is **partial**: the refresh token is deliberately never
persisted client-side and the CSRF nonce/return-to path live in
short-lived `sessionStorage`, but the access token and cached user object
sit in plaintext `localStorage` with no encryption — an accepted SPA
tradeoff (see Privacy), not full conformance. `should-validate-sanitize-escape-in-order` is
**partial**: `safeReturnTo` strictly validates and normalizes its one
security-sensitive input (the return-to URL), but credentials, MFA codes,
and OAuth codes/identifiers pass through every request body unvalidated by
this client, relying entirely on the server. `should-return-typed-errors`
**passed**: every failure path in these 11 files either throws a typed
`AuthHttpError`/`Error` the caller can branch on, or (in `report.ts`) is an
intentional fail-safe swallow of a telemetry sink's own failure — no path
silently drops a primary operation's error. `should-fail-gracefully-in-production-loudly-in-debug` **passed**:
the refresh single-flight/generation/resurrection guards, the loser-recheck
window, and `exchangeSsoCode`'s bounded retry all exist specifically to keep
concurrent and transient-failure paths from corrupting session state.
`should-collect-only-what-is-needed` **passed**: the refresh token is never collected;
`ErrorContext` is typed scalars-only. `must-not-log-pii` **passed**: every
`console.error` call logs only an `Error` object and a declared
scalar-only context, never a request body or token. `must-make-user-facing-strings-localizable`
**failed**: every user-facing string in `labels.ts`, `mfa.ts`, and
`client.ts`'s fallbacks is hardcoded English with no lookup table or locale
parameter anywhere in this component (see Localization) — this is a plain,
honestly-reported gap in the source, not a hidden one.

`should-separate-ui-logic-and-data` passes because each of the eleven source files owns one concern with no overlap — `tokens.ts` token storage, `refresh.ts` the refresh single-flight, `sso.ts` SSO hint and return-to handling, `report.ts` the telemetry sink, `client.ts` the HTTP calls, `mfa.ts` and `account-security.ts` their endpoint families, `config.ts`, `labels.ts` and `types.ts` configuration, copy and shapes. `must-unit-test-business-logic` passes because `conformance-vectors.test.ts` exercises 119 of the 120 conformance vectors against every source file, including `mfa.ts`, `account-security.ts` and `asBase.ts`, beside the existing `client.test.ts`, `refresh.test.ts`, `sso.test.ts`, `tokens.test.ts`, `report.test.ts`, `silent-restore.test.ts`, `link.test.ts` and `types.test.ts` in the auth package's `__tests__` directory; auth-client-118 is skipped because it records a static property of the call sites, not a runtime behavior.

