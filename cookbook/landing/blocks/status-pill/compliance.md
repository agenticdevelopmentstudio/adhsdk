
| Check | Status | Category |
|-------|--------|----------|
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

- must-meet-wcag-aa-contrast partial: with the fallback colors, the default text `#9a9a9a` on the `--lp-ground` fallback `#101010` is 6.76:1 (6.06:1 on `--lp-raise` `#1c1c1c`), and the accented text `#d8d8d8` is 13.35:1 on `#101010`; both pass WCAG AA for normal text. The status stays partial because the real background and the `--lp-*` values come from the host theme, and the 0.62rem uppercase size is small.
- should-use-dynamic-type-throughout partial: `blocks.css` uses a fixed `rem` size; native ports are told to use a scalable text style (see Platform Notes), but none is verified.
- should-follow-wai-aria-authoring-practices partial: the root is a `<p>`, which has paragraph semantics and nesting limits (see #edge-cases/nesting-inside-inline-only-content).
- must-tolerate-text-expansion failed: `white-space: nowrap` with no truncation means expanded translations overflow rather than adapt.
- should-store-in-platform-resource-files passed: all displayed text is caller-supplied.
- should-separate-ui-logic-and-data passed: the component is a single conditional class over caller-supplied children with no business logic.
- must-unit-test-business-logic passed: `packages/web/packages/landing/src/__tests__/status-pill.test.tsx` has one passing test for each of status-pill-001 to status-pill-007. The nowrap vector injects `blocks.css` into the jsdom document and reads the computed `white-space`.
