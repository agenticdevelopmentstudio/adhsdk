
| Check | Status | Category |
|---|---|---|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-follow-wai-aria-authoring-practices` and `must-meet-wcag-aa-contrast` are partial because the source renders a
correct `<h3>` heading and resolves every color through `apt-*` tokens, but the
root `<section>` has no accessible name to be exposed as a landmark region, and
the source does not state the tokens' resolved contrast values.
`should-use-dynamic-type-throughout` is passed because the title uses `fieldCaptionClass`'s
`text-[0.7rem]`, a `rem`-based size that scales with the user's base font
setting. `must-support-platform-theming` is passed because every color in the source
(`apt-border`, `apt-surface-2`) resolves through a theme token, with no raw hex
and no `!important`. `should-separate-ui-logic-and-data` is passed because the component
is pure layout over `title`/`trailing`/`children` props with no business logic;
`must-unit-test-business-logic` is partial because `fieldGroup.test.tsx` covers T1 through T6, and T7 (the 375px wrap) is skipped since jsdom has no layout.

