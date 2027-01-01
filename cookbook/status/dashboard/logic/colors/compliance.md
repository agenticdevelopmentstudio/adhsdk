
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |

**Separation of concerns.** The module holds only color data and two pure helpers, with no React, DOM or I/O; components apply the values and the theme package owns the token values.

**Unit test coverage.** `colors.test.ts` covers every conformance vector (colors-001 to colors-026): the status tables, `envColor`, `envBadgeLabel`, `PALETTE`, `COLORS` and `TINT`.

**Explicit error handling.** `envColor` handles nullish and unknown input with an explicit fallback, and missing status keys return `undefined` for the caller to handle. The env lookups do not restrict themselves to own keys, so inherited object members leak through as non-string values (see env-object-prototype-keys), and `envBadgeLabel` throws on nullish input, which its type signature forbids.

