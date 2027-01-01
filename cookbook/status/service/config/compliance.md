
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |
| should-maintain-explicit-origin-allowlist ([adc.guideline.implementing.security.cors](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8ea0409f-405a-4f4d-9bbf-54bf21c86d33)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes: `port.ts` defines the contract and its pure
derived helpers, `env.ts` is the one shipped adapter for a twelve-factor
host, and `seed.ts` is an independent port for a differently-shaped concern
(the host's site roster); the fan-out logic, HTTP routes, and every
consumer named in Overview live one layer up, outside all three files.
`must-unit-test-business-logic` passes: `config-env.test.ts` exercises the guard, the
credential map, `deploySyncSeconds`, `glitchtipProjects`, and
`monitorLabel`; `config-cadence.test.ts` exercises `deploySyncIntervalMs`;
`config-clone.test.ts` exercises the structured-clone/plain-data contract;
and `config.int.test.ts` exercises the seed roster's empty and populated
fan-out counts. `should-return-typed-errors` is `partial`: the SEC-M5 guard
fails fast with a specific, descriptive `Error`, but `port` and
`probeIntervalSeconds` let a malformed numeric env value become `NaN` with
no error and no distinguishable signal — see the open question on
numeric-env-validation, recorded as a fact rather than defended.
`must-use-platform-secure-storage` passes for what these three files themselves do: none of
them writes a credential to disk, a database, or any other store; the
process environment is the storage, owned by the host's deployment
platform, external to this recipe's three files. `must-not-log-pii`
passes trivially — per Logging, there is no log output in these files to
leak a credential into. `should-maintain-explicit-origin-allowlist` passes: `corsAllowedHosts` and
`mcpAllowedHosts` are built as an explicit, finite array of host names with
no wildcard sentinel in the type or the `list()` helper; the check's
"never wildcards with credentials" concern is a decision for the external
middleware that reads this array, not something these three files could
violate on their own. `must-not-log-pii` passes the same way
`must-not-log-pii` does — there is no log output in these files to carry a
credential or an admin email into.

