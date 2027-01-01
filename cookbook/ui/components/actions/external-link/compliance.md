
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | failed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | passed | Internationalization |
| must-default-to-the-safest-option ([adc.principle.explicit-over-implicit](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e114c41c-d203-454c-bc7c-cc128f6ebadd)) | passed | User Safety |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The source shows a native `<a>` with an `aria-hidden` decorative glyph and an
accessible name from `children` (must-fully-support-screen-readers, should-follow-wai-aria-authoring-practices); a
plain anchor is natively keyboard-operable (must-support-keyboard-and-switch-control); the always-on
`target="_blank"`/`rel="noopener noreferrer"` that a caller cannot override is
the safest-configuration case `must-default-to-the-safest-option` describes; the fixed
`text-[11px]` does not scale with the user's text-size setting
(should-use-dynamic-type-throughout); the `apt-blue`/`apt-gold` token values aren't visible
from this source so the contrast ratio can't be confirmed (must-meet-wcag-aa-contrast);
and the glyph span's `rtl:-scale-x-100` class mirrors the trailing glyph
under a `dir="rtl"` ancestor (must-support-rtl-languages). `should-separate-ui-logic-and-data` passes: `external-link.tsx`
does nothing but forward props/classes onto a native `<a>` and enforce the
safe-new-tab attributes, with no logic of its own to entangle with anything
else. `must-unit-test-business-logic` passes: `externalLink.test.tsx` covers T1-T10.

