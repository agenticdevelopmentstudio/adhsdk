
| Check | Status | Category |
|---|---|---|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes for both components: `progress.tsx` (UI) and
`Progress.tsx` (Controls) each take only display props (`value`/`max` or
`indeterminate`) and render markup, with no data fetching or business logic.
`must-unit-test-business-logic` is `partial`: both components are now rendered directly (`progress.test.tsx` in `ui` covers T1-T8 and T10-T13; `Progress.test.tsx` in `controls` covers T14-T20), 19 of 20 vectors. T9 is skipped: the reduce-motion override comes from `accessibility.css`'s cascade, which jsdom does not load or resolve.

`should-follow-wai-aria-authoring-practices` is `partial`: the UI bar passes, but the Controls bar's `label` is not associated with its `progressbar` and a consumer cannot name it. `should-follow-wai-aria-authoring-practices` and `must-respect-reduced-motion` rest on `progress.tsx` (UI): the
`role="progressbar"` + `aria-valuemin`/`aria-valuemax`/`aria-valuenow` attributes, and
the class-based (non-inline, non-`!important`) `transition`/`duration` utility that lets
the shared `accessibility.css` reduce-motion rule zero its duration. `must-meet-wcag-aa-contrast` is
`partial`: `apt-gold`/`apt-surface-2` resolve per-theme through `--color-primary`/
`--color-surface-container-high`, and while the always-on `adh.css` base resolves them
to `#c4a35a`/`#1c1c24` (a measured ~7.0:1), at least one shipped theme (Monokai,
`#f92672`/`#3a3b33`) resolves the same pairing to ~3.0:1, below the WCAG 1.4.11
non-text 3:1 minimum — so the default pairing is not guaranteed to meet it under every
shipped theme. This check does not apply to the Controls component, which has no
`indicatorClassName`-equivalent tint and fills from `--aws-accent` instead of
`apt-gold`/`apt-surface-2`.

