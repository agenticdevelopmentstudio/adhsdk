
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |
| must-format-with-locale-apis ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

**Separation of Concerns**: The functions only word values; the derivation lives in the status server and the rendering in the pages and charts, so the module has one reason to change.

**Unit Test Coverage**: `dashboard-format.test.ts` has a test for each of vectors dfmt-001 to dfmt-022, covering every exported function, the 1000 boundary, rounding to 1000, invalid timestamps, an unknown range, the whole-list re-sort, the inherited-name guard and the absent-views path.

**Good Test Properties**: The tests are deterministic, use fixed timestamps and one table-driven case, and do not depend on the viewer's zone because the code and the expected values are both UTC.

**Locale Aware Formatting**: Dates use `Intl` rather than hand-built strings, but the locale and zone are fixed to English and UTC on purpose, and the with-site sort follows the runtime's default locale, so formatting is consistent rather than locale-aware.

**String Externalization**: The ` UTC`, ` (UTC)`, `ms` and `s` literals and the English month names are hardcoded in the module and not routed through a string table.

