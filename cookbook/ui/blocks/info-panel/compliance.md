
| Check | Status | Category |
|---|---|---|
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`must-support-platform-theming` is `passed`: the source styles exclusively with `apt-*`
theme tokens (no raw hex, no `!important`), which theme correctly in light and
dark. `should-follow-wai-aria-authoring-practices` is `partial`: the `<section>` gets a computed
`aria-label` and the leading icon is `aria-hidden`, but the source leaves the
region unnamed for a non-string `title` with no `ariaLabel` (see
**label-region**). `must-support-keyboard-and-switch-control` is `partial`: the scroll body is a
real `overflow-y-auto` container, but the source adds no `tabIndex` to it, so
keyboard reachability depends on focusable content the host renders inside.
`should-separate-ui-logic-and-data` is `passed`: the component is pure presentation over
its header/body slot props, with only the trivial `aria-label` precedence
computed inline. `must-unit-test-business-logic` is `partial`: `infoPanel.test.tsx` has a test for every
conformance vector except **T6** (shared-header-height alignment) and **T8**
(fill-and-scroll-on-scroll), which are skipped because jsdom has no real layout
or scrolling; both need Playwright/E2E.
