
| Check | Status | Category |
|---|---|---|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on the source's conditional `role="img"` / `aria-label` /
`aria-hidden="true"` rendering (`should-follow-wai-aria-authoring-practices`), and on the fact that the
component never embeds a literal user-facing string — `label` is always a
value the consumer passes in (`must-make-user-facing-strings-localizable`). `should-separate-ui-logic-and-data`
passes: `StatusDot` is a memoized, pure presentational component, and its
tone-to-class mapping is delegated to the shared `lib/tone` table rather than
computed inline. `must-unit-test-business-logic` is passed: the `StatusDot` block in `stat.test.tsx` (the display
primitives test file; no `status-dot` test file exists) has one test per vector, T1 through T16,
including the `color-mix` glow, the small-size floor, the `neutral` tone override, verbatim labels
and memoization.
