
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | localization |

Separation of concerns passes: the module only derives views from sections, with fetching in the providers and caching in the sectioned-dashboard module. Unit-test coverage passes: `dashboard-views.test.ts` covers each exported area for both pages. Unicode support is partial: names are plain strings and region names come from `Intl.DisplayNames`, but the region names, the `Direct` label and the `what` labels are hardcoded English, the Vercel `(none)` referrer is matched as an English literal, and `localeCompare` is called with no locale.

