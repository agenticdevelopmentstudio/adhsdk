
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes: `access.ts` and `wire.ts` hold no UI code, and `index.ts` is
the public surface of a data domain consumed by a separate presentation layer.
`must-unit-test-business-logic` is partial: `access.test.ts` and `access-target.test.ts` exercise every
operation, the fallback list, the refresh retry and the status and code carry-through, but
nothing asserts the `has_more` rejection in `listFeatures`, the row projection of
`listFeatures` and `listSubjects`, the multi-page walk of `listRoles`, or the empty-string
`itemId` omission in `effective`; vectors 031 to 035 are derived from the source for those.
`should-return-typed-errors` passes: nothing in the module swallows an error, and every failure
throws either the shared HTTP error or a plain `Error` the module or its pager raises.
`should-enforce-all-access-control-server-side` passes: the module performs no client-side permission check and
defers membership, the admin-only role edit and the manage-verb rule to the backend.
`must-handle-documented-error-codes` is partial: every call exposes a status and optional code, but only
the `listFeatures` comment documents a per-status contract (a 404 meaning the backend predates
the route), the fallback is the caller's, and no other operation offers per-code handling.
`must-degrade-gracefully` is partial: `ACCESS_FEATURES` is a documented escape hatch, but
degradation is opt-in by the caller and no other operation offers a fallback.

