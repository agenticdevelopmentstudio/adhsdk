
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

**Separation of Concerns**: The module holds shapes and four constants only; derivation lives on the server and layout in the pages.

**Unit Test Coverage**: `dashboard-types-parity.test.ts` covers all 10 vectors (`dtypes-001`, `002`, `003`, `009`, `012`, `015`, `016`, `017`, `018`, `025`): the four lists, the five agreeing types, the section and envelope key sets and the load-time exports. The module has no other behavior to test.

**Good Test Properties**: The parity test is deterministic, has no I/O and checks one thing per case.

**Data Minimization**: No shape carries a user identifier.

