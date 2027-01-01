
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |

**Separation of Concerns**: The module has a single responsibility — generating canonical links from configuration. Public functions are pure (no side effects), take only what they need as parameters, and return simple data structures. Concerns like platform canonicalization are delegated to the monitor submodule.

**Unit Test Coverage**: `test/links.test.ts` covers vectors links-001 to links-015, one test per vector.

