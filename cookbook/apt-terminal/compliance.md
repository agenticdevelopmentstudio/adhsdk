
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | Reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |

`should-separate-ui-logic-and-data` is passed: configuration, authentication, request
building, resource commands, and CLI dispatch each live in their own module
(see Overview), and no module reaches into another's file or HTTP state.
`must-unit-test-business-logic` is partial: the seven test modules (`test_auth.py`,
`test_auth_commands.py`, `test_cli.py`, `test_config.py`, `test_crud.py`,
`test_public.py`, `test_resources.py`) cover the great majority of this
contract, but `whoami()`'s 401-retry-then-fail branch, `config.py`'s
missing-file and malformed-file `load()` branches, and `save()`'s
omit-when-`None` serialization are not exercised by any given test (each is
called out individually above). `must-use-platform-secure-storage` is partial: `save()` creates
and tightens the config file to `0o600` on every write
(`test_save_sets_0600`), but the tokens live in that plain TOML file rather
than the operating system's credential store. `should-validate-sanitize-escape-in-order` is
passed: `build_body` rejects unknown fields and validates enum values against
the model's declared choices before any request is sent. `must-require-tls-1-2-minimum`
is partial: neither `client_factory()` nor `public_client()` enforces
`https://` on `base_url`, so an overridden base URL may be plain HTTP.
`must-leave-consistent-state-on-timeout` is failed: neither client passes a `timeout=` argument
(see no-request-timeout). `should-return-typed-errors` is partial: every
authenticated and public request path raises a named, message-bearing
`AptError` subtype with a distinct exit code, but `logout()`'s server-side
revoke failure is swallowed with no signal to the caller — the open question
on logout-revoke-failure-swallowed.

