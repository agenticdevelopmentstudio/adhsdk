
| Check | Status | Category |
|-------|--------|----------|
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Status rests on `crud.tsx` hardcoding the literal English letters `"C"`, `"R"`, `"U"`, and `"D"` in `CRUD_LETTER` with no localization lookup; the source itself never renders these values, so whether a caller displays them to end users untranslated is outside what this file can confirm. `should-separate-ui-logic-and-data` passes because `crud.tsx` is a pure logic module — capability booleans, defaults, and the parent-clamping rule — with no rendering of any kind; `must-unit-test-business-logic` passes because `crud.test.ts` directly exercises `CRUD_KEYS`/`CRUD_LETTER` agreement, `noAccess`, `readOnly`, and `clampToParent` with meaningful assertions.

