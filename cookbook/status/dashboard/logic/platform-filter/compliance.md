
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |

**Separation of concerns.** The module holds only the option taxonomy and the "all" set. It knows nothing about React, the popover, or how rows are filtered; `EndpointsSection` owns selection state and applies the membership test, and `MultiSelectFilter` owns rendering.

**Unit test coverage.** `platform-filter.test.ts` covers the railway regression, the empty input, the conditional no-platform row, unknown-value ordering, de-duplication of a present known platform, and the contents of `allPlatformKeys`. First-seen order among several unknown values and case-sensitive matching are not asserted by the tests.

**Explicit error handling.** No failure path exists for input that matches the signature; the functions use only set construction, iteration and `includes`, none of which throw on strings or `null`.

**Good test properties.** The tests are deterministic and isolated, with no mocks, clock or I/O, and each `it` block names the single behavior it asserts.

