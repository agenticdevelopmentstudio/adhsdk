
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The title renders as a native `h2` (should-follow-wai-aria-authoring-practices), and `blocks.css` sizes the eyebrow in `rem` and the title with `clamp(1.5rem, 3.6vw, 2.3rem)`. The `vw` term means that in the middle of that range the title size follows the viewport width, not the user's font setting, so should-use-dynamic-type-throughout is `partial`. The `h2` inherits its foreground color from the surrounding page, but two rules set a color: `.lp-eyebrow` and `.lp-head h2 b` both use `color: var(--lp-accent-bright, #d8d8d8)`. That fallback is near-white and fails contrast on a light page, which is the specific contrast risk behind must-meet-wcag-aa-contrast: `partial`. `should-separate-ui-logic-and-data` is `passed` because the component is pure presentation over `eyebrow`/`title`/`children` props with no business logic; `must-unit-test-business-logic` is `passed` because `blocks-frame.test.tsx` renders `Head` directly and asserts its eyebrow/title rendering, including that omitting `title` renders no `<h2>` at all.

