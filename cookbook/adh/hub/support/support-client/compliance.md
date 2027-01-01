
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

The module is written, in `wire.ts`, `grants.ts` and `index.ts`. Both checks stay partial. Separation of concerns: the wire types and mappers are apart in `wire.ts`, but `grants.ts` holds the four clients, the rules the panes read and every hook in one file. Unit-test coverage: `__tests__/support.test.ts` covers every client's paths and bodies, `grantState`, `groupAccess`, `isSupportOff`, `isStepUpRequired`, `SUPPORT_CONTENT_TABLES` and `supportRequestProblem`; no hook is tested, so the hook requirements (**hook-names**, **hooks-keys**, **writes-invalidate**) are unasserted.
