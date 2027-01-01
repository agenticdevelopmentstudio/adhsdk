
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

The module contains only the wire contract, with fetching, derivation and rendering in other modules, so should-separate-ui-logic-and-data passes. `board-types-parity.test.ts` pins every exported type to the server by mutual assignability and checks the indicator mapping, so must-unit-test-business-logic passes. must-detect-corrupt-data is partial: the parity guard runs at compile time only, `pnpm test` transpiles without typechecking, and no runtime check rejects a payload that does not match the types, so an unknown union member reaches the UI unchecked.

