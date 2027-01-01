
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

**Separation of concerns.** The module owns only project identity and de-duplication. It knows nothing about environments, domains, React state or the network; the provider, review modal, picker and bulk-ignore surfaces import it instead of formatting keys themselves.

**Unit test coverage.** `project-key.test.ts` covers 13 of 14 vectors. `project-key-013` (key-single-source across the review view and the provider) is skipped, because it needs both components rendered together.

**Explicit error handling.** Both functions are total over their typed inputs and have no failure path to handle; nothing is caught or swallowed.

