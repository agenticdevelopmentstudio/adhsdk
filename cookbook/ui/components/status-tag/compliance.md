
| Check | Status | Category |
|---|---|---|
| [adc.check.accessibility.semantic-markup](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1569c175-c689-55bc-a13e-a08bdb7e91c6) | passed | Accessibility |
| [adc.check.accessibility.contrast-ratio](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a344a531-d87a-5c07-9e1d-747f8105bafa) | partial | Accessibility |
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |

`semantic-markup` passes because the tag is a plain `span` that exposes its status text and hides the decorative dot with `aria-hidden`. `contrast-ratio` is partial: the source chooses `apt-*` tokens but states no ratio, which is the open question on `contrast`. `separation-of-concerns` passes: `StatusTag` only maps a tone to classes through `cva` and renders a `span`, with class merging delegated to `cn()` and the tone type to `lib/tone`. `unit-test-coverage` is partial: `site-elements-a.test.tsx` covers the dot, the default tone and the tone text colors, but no test asserts the border and tint classes, `data-tone`, `className` merging, the hidden dot or the `neutral` tone's tint-free styling.

