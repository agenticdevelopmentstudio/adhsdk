
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

The module passes should-separate-ui-logic-and-data: classification rules stay in the shared engine, and this file holds only the host-specific fold at the boundary. `config-status.test.ts` exercises every case that turns on `isActive` (paused, absent, true, paused and wired, and agreement of the two predicates), while the rules themselves are tested in the engine's `classify.test.ts`, so must-unit-test-business-logic passes. The tests are small, deterministic and independent, each built from one fixture factory, so properties-of-good-tests passes. should-return-typed-errors passes because the functions are total over their typed input and have no error path to swallow; the one untyped risk (non-boolean values from untyped JSON) is a documented caller precondition.

