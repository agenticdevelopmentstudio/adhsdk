
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-follow-wai-aria-authoring-practices` passes because Band always renders a real `<section>` element. `must-meet-wcag-aa-contrast` is partial because Band pairs a background and ink color per tone (the source shows the pairing), but does not compute or verify the actual rendered contrast, which depends on whatever values a host supplies for `--lp-ground`, `--lp-tone-soft`, `--lp-tone-paper`, `--lp-ink`, and `--lp-paper-ink`. Best-practices statuses rest on `Band` being pure presentation composing `Wrap` with no embedded logic (should-separate-ui-logic-and-data: passed), and must-unit-test-business-logic is partial: `flow-conformance.test.tsx` covers band-001 to band-013 (class output, `id`, the `lp-wrap` child), and `flow.test.tsx` checks the declared text of `flow.css` for the dock clearance and the paper foot cut, but jsdom has no layout or computed style, so band-014 to band-020 (`clip-path`, `margin`, `position`, `z-index`, `padding-bottom`, token background) are skipped.

