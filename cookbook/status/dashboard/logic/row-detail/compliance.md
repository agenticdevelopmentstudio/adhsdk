
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |

**Separation of concerns.** The module only maps a `Row` to display fields and serializes them. Platform labels come from `deploy-display.ts`, host parsing comes from `url.ts`, and rendering and the clipboard write belong to the calling components.

**Unit test coverage.** `row-detail.test.ts` exercises both exports: the deploy and endpoint mappings, resolved rows, problem de-duplication, the diagnostics, the `since` fallback, error text, every settled and unsettled deploy outcome including the Crunchy carve-out, and the serializer's populated-only, link and error-block behavior. The GlitchTip carve-out, the `url` line and the empty-string fallbacks are not asserted directly.

**Explicit error handling.** The only failure path is URL parsing inside `hostOf`, which falls back to the raw input by design. Every other input maps to a defined value.

**Good test properties.** The tests build rows from one `row()` helper with explicit overrides, assert observable fields, and depend on no clock, network or shared state.

