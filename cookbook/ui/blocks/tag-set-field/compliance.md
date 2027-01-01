
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | partial | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Evidence for each status, in table order:

- must-fully-support-screen-readers (partial): `ariaLabel` props reach the Combobox, EntityChooser, and EntitySelectionChips directly, but this component adds no ARIA live-region announcement on add/remove.
- must-support-keyboard-and-switch-control (partial): each sub-control provides its own keyboard support, and chip-removal keyboard behavior is EntitySelectionChips's own to confirm.
- should-follow-wai-aria-authoring-practices (passed): grouping and labels come from the shared `Field` and the sub-controls' own roles.
- must-size-targets-for-accurate-input (partial): this component sets no target sizes; they come from the sub-components.
- should-use-dynamic-type-throughout, must-meet-wcag-aa-contrast (partial): no color, contrast, or type-scale tokens are set at this level (all delegated to Tailwind utility classes and sub-components, which this source cannot confirm).
- should-store-in-platform-resource-files (failed): every placeholder and label string is a hardcoded English template literal built from `noun`, not an externalized key.
- must-support-rtl-languages (partial): the layout is flexbox and inherits direction from its parent; this source does not confirm RTL behavior.
- must-tolerate-text-expansion (partial): the fixed 176px EntityChooser width could truncate a longer translated string, which this component does nothing to accommodate.
- should-separate-ui-logic-and-data (partial): the acceptance-matching logic (`onText`, the `suggestions` filter) is inline in the component rather than extracted apart from rendering.
- must-unit-test-business-logic (passed): `tagSetField.test.tsx` exercises the autocomplete-acceptance rule, the chooser's add/remove/mint paths, and the layout fix directly.
