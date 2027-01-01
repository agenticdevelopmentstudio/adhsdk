
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on `ChoiceSlider.tsx` and `styles.css`:

- **must-support-keyboard-and-switch-control**, **should-follow-wai-aria-authoring-practices** and **should-use-dynamic-type-throughout** pass: the native `<input type="range">` gives keyboard operability, an implicit `slider` role and a native `<label>` association, and the `rem` font sizes in `styles.css` scale with the browser's root font size.
- **must-fully-support-screen-readers** is `partial`: no `aria-valuetext` (see **aria-valuetext**) and no fallback accessible name when `label` is omitted (see **accessible-name**).
- **must-size-targets-for-accurate-input** is `partial`: the thumb size is unset, so the native size applies (see the Accessibility section's "Known gaps").
- **must-meet-wcag-aa-contrast** is `partial`: the colors come from the theme-driven `--aws-accent`, `--aws-border` and `--aws-text-muted` tokens, and the source cannot guarantee contrast from its CSS alone.
- **must-tolerate-text-expansion** is `partial`: the flex layout has no explicit overflow handling verified for very long translated labels.
- **must-make-user-facing-strings-localizable** and **must-support-full-unicode** pass: label, hint and choice labels pass through as opaque `ReactNode` or string content.
- **should-separate-ui-logic-and-data** passes: the only business logic, mapping the range input's index to a `choices` entry and clamping an out-of-range `value` to the first choice, is one self-contained block with no presentation or data-layer coupling.
- **must-unit-test-business-logic** passes: `components.test.tsx`'s `ChoiceSlider` suite drives the range input and checks both the emitted value and the displayed caption.
