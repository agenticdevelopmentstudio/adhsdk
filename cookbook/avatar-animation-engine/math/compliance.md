
| Check | Status | Category |
|-------|--------|----------|
| if-behavioral-requirements ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | Artifact Formatting |
| if-test-vectors ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | Artifact Formatting |
| if-platform-notes ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | Artifact Formatting |
| if-design-decisions ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | Artifact Formatting |
| if-change-history ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | Artifact Formatting |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |

`should-return-typed-errors` is `partial`: `parseHex`/`resolve`/`mix` all raise
catchable errors, but `Prng.pick` on Swift fails via an uncatchable
`preconditionFailure` rather than a catchable error for the same misuse the
web's `pick` throws for — see Design Decisions.

`must-unit-test-business-logic` is `partial`: no test vector pins `prng-zero-state-avoidance` (seed `0`) or `ease-table-built-once`, and `mat-non-finite-input` is unresolved (see Edge Cases). The platform-divergent cases of `hex-input-normalization` and `pick` on an empty array are pinned by platform-scoped vectors 023-025 and each is exercised on only one platform's tests. The web suite (`conformance.test.ts`, one test per vector) passes 27 of 28 vectors; vector avatar-engine-math-023 is skipped because it is Swift-only and the web accepts both inputs.
