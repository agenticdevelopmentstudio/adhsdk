
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |

The function is a pure utility kept apart from the two editor components that call
it, so separation of concerns passes. Unit-test coverage passes because `slug.test.ts`
sits beside `slug.ts` and covers all 11 vectors. Unicode support is
partial. The function takes any Unicode string without throwing and lower-cases it
with full Unicode rules. But it keeps only ASCII letters and digits, so accented,
non-Latin and emoji characters are dropped, and a wholly non-Latin name produces an
empty slug.

