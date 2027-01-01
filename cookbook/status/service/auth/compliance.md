
| Check | Status | Category |
|-------|--------|----------|
| should-use-oauth-oidc-with-pkce-for-public-clients ([adc.guideline.implementing.security.authentication](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/aec38334-67fa-4c7e-bca2-607932af3f22)) | passed | Security |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | failed | Security |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-set-connection-and-read-timeouts ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Access Patterns |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-use-oauth-oidc-with-pkce-for-public-clients` passes: GitHub OAuth 2.0 authorization-code flow,
implemented as a confidential (server-side) client — the `client_secret` is
exchanged only in `exchangeCode`'s server-to-server POST and never reaches
the browser, per the source's own comment. This check's PKCE requirement is
scoped to public clients; a confidential client authenticating with a
server-held secret is the case PKCE exists to substitute for, so its
absence here does not violate the check. `should-enforce-all-access-control-server-side`
passes: tier/role resolution happens entirely in `authenticate` and the
external `requireAdmin` binding, never trusted from the client.
`must-use-platform-secure-storage` passes for what these five files themselves do: passwords
are bcrypt-hashed before crossing into storage, never held or returned
plaintext beyond one call; the `AuthStore` port's own documented contract
(external) states only a session token's sha256 is persisted, never the
raw value. `should-validate-sanitize-escape-in-order` passes: the only external strings these
files evaluate as more than opaque comparison values (`code`, `state`,
GitHub profile fields) are never interpolated into a query, shell command,
or rendered markup. `must-require-tls-1-2-minimum` passes: every outbound GitHub call
targets a hardcoded `https://` origin. `must-not-log-pii` passes trivially
— per Logging, there is no log output to leak anything into.
`should-keep-access-tokens-short-lived` fails as written: the session is a sliding 30-day
session (renewed, token unchanged, when a signed-in use finds under 15
days left; every signed-in use re-sets the cookie to the remaining
lifetime) and the `sts_` API token has no rotation either — both are
long-lived, revocable credentials, not the short-lived-with-rotation
shape this check requires; see the Design Decisions entry above for the
tradeoff, recorded as fact rather than defended. `should-separate-ui-logic-and-data` passes: `port.ts`
defines the contract, `default-adapter.ts` the one implementation,
`github.ts` and `password.ts` are independent concerns the adapter and
external routes call into, and the Hono-status-code translation lives one
layer up, outside all five files. `must-unit-test-business-logic` passes: the
sibling `test/` suite exercises the gate's resolution order
(`auth-gate.test.ts`, `auth.int.test.ts`), the GitHub OAuth flow including
its concurrency race and timeout (`github-oauth.int.test.ts`), and edge
cases (`auth-edge.int.test.ts`). `should-return-typed-errors` is `partial`:
every GitHub HTTP failure maps to a specific status, but a failed
`/user/emails` fetch is not surfaced as an error at all — it silently
degrades to a `null` email and a synthetic account, a deliberate choice
(see Edge Cases) rather than an oversight, but it is still a case where a
dependency failure produces no distinguishable signal from "GitHub simply
has no public email for this user." `must-set-connection-and-read-timeouts` passes:
`ghFetch` bounds every outbound GitHub call with `AbortSignal.timeout`,
configurable via `config.github.fetchTimeoutMs`. `must-not-log-pii` passes
the same way `must-not-log-pii` does — there is no log output in these
files to carry PII.

