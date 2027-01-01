
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-use-consistent-rest ([adc.guideline.implementing.networking.api-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49399746-a81f-4163-8b07-0cfa11d87c2e)) | partial | access-patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | failed | reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | passed | security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | security |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | security |

Every logic component in this cookbook is held to at least
`should-separate-ui-logic-and-data` and `must-unit-test-business-logic`. **`should-separate-ui-logic-and-data`**
passes: `teams.ts` owns the `Team` route stem, `team-members.ts` owns the
membership route stem, and `wire.ts` is a type-only file the other two read
— no file reaches into another's internals. **`must-unit-test-business-logic`** is
`passed`: `teams.test.ts` exercises `toTeam` and `validateTeamIdentifier`,
and `conformance-vectors.test.ts` covers every one of the 16 conformance
vectors across `teamsApi` and `teamMembersApi` with a passing test. **`should-use-consistent-rest`** is `partial`: the domain does
not follow one uniform client shape end to end — `teamsApi` maps through a
`wire.ts` row and a `toX` mapper and translates a 409 to a friendly message
on write, while `teamMembersApi` declares its type directly with no mapper
and no friendly-message translation on a duplicate-member 409 (see Design
Decisions for why the divergence is deliberate; the asymmetry itself is
real, not invented). **`should-make-operations-safe-to-repeat`** is `failed`, honestly:
neither `teamsApi.create`/`update` nor `teamMembersApi.add`/`addPersona` is
idempotent — a retry of a write that already succeeded server-side (e.g.
after a dropped response) hits a 409 conflict rather than transparently
returning the existing row, unlike the idempotent-per-triple pattern the
sibling `hub-domain-projects` recipe documents for `artifacts.link`.
**`should-retry-transient-failures`** is `partial`: `teamsApi.get`'s 404 recovers to a
documented `null`, but (a) that recovery is over-broad — see
team-get-swallows-any-error-as-not-found — and (b) no method on either
client retries or backs off a transient failure. **`must-make-user-facing-strings-localizable`**
is `failed`: `validateTeamIdentifier`'s two messages and the
`rethrowConflict` friendly-conflict message are fixed English literals with
no i18n key anywhere in these files (see Localization). **`must-require-tls-1-2-minimum`**
passes: every call goes through `authedJson`/`authedRequest`'s Bearer-token
client, and this domain attaches no credential or cookie of its own.
**`must-not-log-pii`** passes because there is no logging at all in this
domain (see Logging). **`should-enforce-all-access-control-server-side`** passes: this domain
never attempts its own authorization check — team owner/admin scope and
the persona `may_act` `'team'` grant are both enforced entirely by the
backend, and this client only surfaces the resulting 403/404 (file headers
of both `teams.ts` and `team-members.ts`).

