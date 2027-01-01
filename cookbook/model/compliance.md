
| Check | Status | Category |
|-------|--------|----------|
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Both statuses rest on the Localization section above: `titleCase` in
`lib/breadcrumbs.ts` and `lib/nav.ts` builds every label this module emits
directly from a URL segment, in English, with no string-table lookup or
externalization seam of any kind. `should-separate-ui-logic-and-data` passes because every
source file (`useSearchState.ts`, `breadcrumbs.ts`, `lookup.ts`, `nav.ts`,
`search.ts`) is pure logic with no rendering of its own, and `must-unit-test-business-logic`
passes because each file has a matching direct test (`useSearchState.test.ts`,
`breadcrumbs.test.ts`, `lookup.test.ts`, `nav.test.ts`, `search.test.ts`) with
meaningful assertions.

