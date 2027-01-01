
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | failed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-format-with-locale-apis ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Rationale, one line per check:

- should-follow-wai-aria-authoring-practices (passed): the `aria-live="polite"` region in `TypingIndicator.tsx` is updated only on phase and utterance changes.
- must-respect-reduced-motion (failed): no reduced-motion check wraps the dot-pulse timers, the phase-driven glyph timer, or web's colorful hue cycle, in any of the three sources.
- should-store-in-platform-resource-files, must-make-user-facing-strings-localizable, must-format-with-locale-apis (failed): the `"…"`, `"for"` and `"s"` strings and the fixed `"for {n}s"` elapsed-time template are literals in `TypingIndicator.tsx`, `ThinkingIndicatorView.swift` and `MobileThinkingIndicatorView.swift`.
- must-tolerate-text-expansion (partial): the tail-truncating layout on web and AppKit/UIKit tolerates overflow without crashing but is not verified against a 200% expansion target.
- should-use-dynamic-type-throughout, must-meet-wcag-aa-contrast (partial): the semantic-palette caption font and the random `colorful` hue are not checked against Dynamic Type or the active theme's contrast at render time.
- must-support-rtl-languages (partial): the glyph-then-word layout order is fixed and none of the three sources adapts it for RTL locales.
- must-support-full-unicode (passed): Swift `String`/`NSAttributedString` and JavaScript strings are full-Unicode-capable.
- should-separate-ui-logic-and-data (partial): the native views delegate the phase state machine to `ThinkingPhase.Machine` and word selection to `ShuffleBag`, but `TypingIndicator.tsx` implements timers, word-bag draws and the elapsed-time calculation inline inside `ThinkingStatus`.
- must-unit-test-business-logic (passed): `TypingIndicator.test.tsx`, `ThinkingIndicatorViewTests.swift` and `MobileThinkingIndicatorViewTests.swift` exercise this component's behavior.
