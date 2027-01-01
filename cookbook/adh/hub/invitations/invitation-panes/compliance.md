
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy & Data |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy & Data |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on this file's own sections: Accessibility documents that
`passes-required-aria-label` is this file's one direct, forced contribution
while every other interactive/semantic element is delegated (partial); Privacy
and Logging show the file collects, stores, transmits, and logs nothing of its
own (passed); Localization shows every user-facing string is hardcoded with no
i18n key or lookup (failed); Overview shows data-fetching, persistence, and the
notes/history UI are all pushed to the caller, leaving this file pure
presentation (passed); and Edge Cases/Design Decisions show the `onSend`
rejection reason is discarded via `() => undefined` with no log or rethrow
(failed, see `reports-send-rejection-reason`).

`must-unit-test-business-logic` is `passed`: `packages/web/packages/adh-ui/src/__tests__/invitationPanes.test.tsx` covers all 34 conformance vectors (invitation-panes-001 through -034) with passing tests, mocking the list-with-details layout and the two modals to inspect what the panes hand them.
