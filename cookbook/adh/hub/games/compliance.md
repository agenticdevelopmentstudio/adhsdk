
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Access Patterns |
| must-define-offline-behavior ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | failed | Access Patterns |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` **passed**: the wire types (`GameWire`,
`GameDefinitionWire`) are kept distinct from the client-facing `Game`/
`GameDefinition` types, and both column crossings are held in one set of
functions (`gameFromWire`/`gameToWire`/`definitionFromWire`/
`definitionToWire`) rather than repeated at each call site; the generic
`childApi` factory keeps transport shape separate from the three row
types it serves. `should-return-typed-errors` **passed**: no path in this
module silently drops a failure — every error either matches a specific
remap (`rethrowConflict`'s message test, `textToJson`'s `clientRefusal`)
or propagates unchanged; nothing is caught and discarded.
`must-unit-test-business-logic` **passed**: all 24 conformance vectors
(`hub-domain-games-001` through `-024`) are covered by passing tests in
`games.test.ts`, one test per vector, covering `gamesApi`'s full surface
(list scoping, `forEcosystem`, create/update body-vs-query scoping,
conflict mapping, delete's id-encoding) and both column crossings. The
vectors do not pin `childApi`'s `update` or `delete`, nor the no-remap
behavior of `child-create-update-no-conflict-mapping`.
`must-handle-documented-error-codes` **partial**: the module distinguishes a
"duplicate slug" conflict from every other error by message content in
exactly two functions (`gamesApi.create`/`update`); it never distinguishes
a `404` from any other status anywhere (there is no `isNotFound`-style
branch in this file, unlike `hub-domain-ecosystems`'s `ecosystemsApi.get`),
and the three `childApi` clients distinguish nothing at all.
`should-back-off-with-full-jitter` **failed**: no file in this module retries a failed
request; the underlying `authedFetch`'s one-refresh-then-retry is a
401-specific auth waterfall (see `auth-client`), not a retry of this
domain's own operations. `must-define-offline-behavior` **failed**: this module
defines no offline-cache-first read path and no queued-write-when-offline
behavior; every call is a live round trip that fails outright when the
network is unavailable. `must-leave-consistent-state-on-timeout` **failed**: no call in this
module sets a timeout or passes an `AbortSignal`; a hung request hangs
until the underlying `fetch` itself resolves or rejects.
`should-make-operations-safe-to-repeat` **partial**: every `update`/PUT in this module
sends the full replacement state, which is naturally idempotent to repeat;
no `create`/POST carries an idempotency key, so a client-level retry of a
create (were one ever added) could not distinguish a genuine duplicate
request from a second, different create — the module currently avoids the
question entirely by never retrying. `should-validate-sanitize-escape-in-order` **partial**:
`textToJson` enforces JSON-parseability before a `jsonb` write and
`emptyToNull` trims text before the null crossing, but every closed-set
field this module sends (`characterNames`, `status`, `eventLog`,
`trigger`, `operation`) is passed through with no client-side check
against its own closed set, relying entirely on the backend's database
`check` constraints. `should-collect-only-what-is-needed` **passed**: every field this
module reads or writes is game/definition/effect/mapping catalog
metadata; its own header comment states the deliberate exclusion of the
schema's player-state tables. `must-make-user-facing-strings-localizable` **failed**: every
user-facing string this module produces (the conflict message, the two
JSON-refusal messages) is fixed English with no lookup table or locale
parameter (see Localization) — a plain, honestly-reported gap, not a
hidden one.

