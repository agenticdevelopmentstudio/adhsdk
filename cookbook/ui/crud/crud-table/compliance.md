
| Check | Status | Category |
|---|---|---|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-follow-wai-aria-authoring-practices`, `must-fully-support-screen-readers`, and `must-support-keyboard-and-switch-control` rest on the real
`<table>`/`<thead>`/`<tbody>`/`<th>` markup, the `aria-label="Row actions"` header, and
the real, focusable `<button>` elements with visible text labels (`CrudTable.tsx`);
`should-use-dynamic-type-throughout` rests on the component's text sizing using `rem`-based Tailwind
classes (`text-sm`, `text-[0.7rem]`, `text-xs`) rather than fixed pixel sizes;
`must-meet-wcag-aa-contrast` is partial because the source only names `apt-*` theme tokens
(`text-apt-text`, `text-apt-text-dim`, `text-apt-border`) without the underlying color
values, so the actual ratios can't be confirmed from this file; `must-make-user-facing-strings-localizable`
is failed because `New`, `Edit`, `Delete`, `Loading…`, `No rows yet.`, and the
row-count text ("N row"/"N rows") are all literal, unwrapped English strings in
`CrudTable.tsx`.

`should-separate-ui-logic-and-data` passes because `CrudTable` is presentational: `rows`, `loading`, `error`, `canWrite` and every action callback are props, and fetching, confirmation and permission decisions live in `useCrudResource` and the caller. `must-unit-test-business-logic` passes because `packages/web/packages/crud/src/__tests__/CrudTable.test.tsx` has one test per conformance vector (T1-T26), including `readOnlyNote`, the default note, and the token-class check for text colors.

