
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on `Shot.tsx` and its CSS: text sizes are set in `rem` (`.lp-shot__name` 0.7rem, `.lp-shot__placeholder` 0.78rem), so `should-use-dynamic-type-throughout` passes; foreground/background colors are CSS custom properties with fallback values whose final computed contrast depends on the host theme, so `must-meet-wcag-aa-contrast` is partial; and the component applies no explicit ARIA roles or `aria-hidden`, relying on the dots being empty (no accessible name) and the title/caption/pendingLabel being ordinary text nodes, so `should-follow-wai-aria-authoring-practices` is partial. `should-separate-ui-logic-and-data` passes: `Shot` is a pure presentational function with no business logic, data fetching, or state, rendering exactly the `media`/`caption`/`pendingLabel` props it is given. `must-unit-test-business-logic` passes: `shot.test.tsx` has one passing test for each of shot-001 to shot-016, covering the `<img>` and `<video>` media variants and the falsy/empty caption, title and pendingLabel edge cases.

