
| Check | Status | Category |
|-------|--------|----------|
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-format-with-locale-apis ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-support-platform-theming`/`should-separate-ui-logic-and-data` pass on every color in source
using the `apt-*` token vocabulary with no raw hex value or `!important`,
and on the component containing no data-fetching, caching, or
state-management code (see Design Decisions). The three accessibility
checks are `partial`: source uses relative-unit Tailwind text utilities and
semantic `<section>`/`<h4>` markup with no incorrect ARIA, but neither
Dynamic Type behavior nor token contrast ratios are verifiable from source
alone, and the missing `aria-live` wiring for the loading-to-populated
transition (see Accessibility: Announce state changes) is a real gap.
`should-store-in-platform-resource-files`/`must-make-user-facing-strings-localizable` fail because all five
strings are English JSX literals with no translation call;
`must-format-with-locale-apis` is `partial` because `modifiedDate`/`timestamp`
arrive pre-formatted from `invitations-types.ts` (see Types) and the
component itself performs no formatting of its own.

`must-unit-test-business-logic` passes: `packages/web/packages/adh-ui/src/__tests__/notesAndHistory.test.tsx` holds one passing test for each of the nine conformance vectors (notes-and-history-001 to notes-and-history-009).

