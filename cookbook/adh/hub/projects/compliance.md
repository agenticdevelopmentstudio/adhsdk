
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| should-use-consistent-rest ([adc.guideline.implementing.networking.api-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49399746-a81f-4163-8b07-0cfa11d87c2e)) | passed | access-patterns |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | passed | access-patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | passed | security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | security |

Every logic component in this cookbook is held to at least
`should-separate-ui-logic-and-data` and `must-unit-test-business-logic`, and both pass here on
their own terms. **`should-separate-ui-logic-and-data`** passes because each of the
fourteen files owns exactly one route stem/entity family with no
cross-file reach-in beyond the small, explicit `import { toX } from
"./y"` re-mapping calls that `programs.ts`/`triage.ts`/`templates.ts`
deliberately make (e.g. `toProject` reused by `programs.projects()`).
**`must-unit-test-business-logic`** passes because four real `*.test.ts` files
(`projects.test.ts`, `search.test.ts`, `live.test.ts`,
`programs-milestones-health.test.ts`) exercise the wire contract, the
mappers, `compareRank`, `threadOf`, `milestoneProgress`, and the live-wake
refcounting/coalescing/poll-fallback/unsubscribe-race behavior directly —
the Conformance Test Vectors above are drawn from those real assertions,
not invented. **`should-use-consistent-rest`** passes: every client follows one
`toX`/`BASE`/CRUD-object shape, and PATCH bodies uniformly use `compact` for
undefined-vs-null semantics. **`must-paginate-collection-endpoints`** passes: three
distinct, well-documented pagination strategies coexist correctly for their
different needs (activity's newest-first opaque composite keyset, triage/
search's clamped-limit-with-`hasMore` pages, and iteration/program/board
lists' unpaginated-but-reach-filtered full lists). **`should-make-operations-safe-to-repeat`**
passes: `artifacts.link` (per `(direction,kind,id)`) and `triage.accept`
(stamp preserved) are both explicitly, deliberately idempotent, each with a
doc comment and a dedicated behavior. **`should-retry-transient-failures`** is `partial`: a
404 on `get()` recovers to a documented `null` and a search/triage/artifacts
list recovers to an empty result shape, but there is no retry or backoff
anywhere in this domain — a single network failure on any write (a `create`,
a `move`, an `accept`) surfaces immediately as a thrown error with no
built-in retry, which is a fact about the current source (see Edge Cases:
Error states), not a marker-worthy gap, since no doc comment or type
signature in this domain promises retry behavior it fails to deliver.
**`must-make-user-facing-strings-localizable`** is `failed`, honestly: `validateKeyPrefix`'s two
messages and the two default item nouns are fixed English literals with no
i18n key anywhere in these fourteen files (see Localization) — a real,
reported gap in this vocabulary, not a marker, because it is a plain,
observable fact about the source rather than an unresolvable contract
question. **`must-require-tls-1-2-minimum`** passes: every call goes through
`authedJson`/`authedRequest`'s Bearer-token client, and this domain attaches
no credential or cookie of its own. **`must-not-log-pii`** passes because
there is no logging at all in this domain (see Logging) — nothing here can
leak a secret into a log it never writes to.

