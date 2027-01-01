
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` rests on the component always supplying `searchLabel`/`searchLandmarkLabel` values (defaulted or host-provided) to the wrapped SearchView on every render. The two internationalization checks are `partial` because `PaperSearchView.tsx` sets the English strings as literal default parameter values rather than resource-file entries — the props exist precisely so a host can override them per locale, but the source cannot show that any host does; `PaperSearchView.tsx` is a thin wrapper delegating to `SearchView`, with the search-source/slug-normalization logic living in the separately exported `paperSearchSource` function (should-separate-ui-logic-and-data: passed), while `PaperSearchView.test.tsx` renders the component against a mocked `SearchView` with one test per conformance vector (`psv-001` through `psv-019`), alongside `buildSearchUrl.test.ts` and `paperSearchSource.test.ts` for the helper logic (must-unit-test-business-logic: passed).

