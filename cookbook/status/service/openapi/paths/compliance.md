
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-use-consistent-rest ([adc.guideline.implementing.networking.api-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49399746-a81f-4163-8b07-0cfa11d87c2e)) | passed | Access Patterns |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes: all 14 modules and `shared.ts` build a static
document; no module handles a real request, touches storage, or enforces auth —
those live one layer up in `src/routes/*`, `src/storage/*`, and `src/middleware/*`,
documented in the sibling recipes this one's `related` field points at.
`must-unit-test-business-logic` is passed: all 12 conformance vectors have a passing test.
`test/openapi.test.ts` covers the assembled behavior (vectors 001-004: the drift
guard's two set differences, the security-scheme shape, and the committed-`openapi.json`
snapshot) and `test/openapi-paths.test.ts` reads the hand-written modules directly
(vectors 005-012: the activity cursor pair, the provider webhooks, `PeerRow`
redaction, the one-time token value, the SVG badge, the `/live/check` 503, the
reconcile 403 and the single owner of `ActivityRow`). The `shared.ts` helpers are
covered by the sibling `status/service/openapi` recipe's vectors.
`should-return-typed-errors` passes: the one place this component could swallow an
error, `zodJson`'s `try`/`catch`, converts the exception into an explicit,
documented fallback value instead of ignoring it or leaving it `undefined`.
`should-use-consistent-rest` passes: `config.ts`'s `listCreate`/`patchDelete` helpers
give every resource collection the same GET-list/POST-create/PATCH-update/DELETE-
remove shape, `queryParam`/`pathParam`/`errors` keep parameter and error
documentation uniform across all 14 modules, and every path key is resource-
oriented and grouped by `tags`. `must-handle-documented-error-codes` is partial: every
failure code in this component resolves to one distinguishable, documented status
built through the shared `errors()` helper, with the acknowledged exceptions of
`/live/check`'s `503` and `DELETE /tokens/{id}`'s bare `204` diverging from the
`200`-plus-`okFlag` convention used elsewhere — real, traceable divergences
recorded in Design Decisions, not a uniform contract. `should-collect-only-what-is-needed` passes:
`PeerRow` and the `POST /tokens` response are the two places a secret could leak
into this documented surface, and both are constructed to minimize it — `PeerRow`
substitutes `hasToken: boolean` for the raw `peerInsert.token`, and only the
one-time `201` create response for a minted token includes the raw value at all.

