
| Check | Status | Category |
|---|---|---|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | Best Practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | Best Practices |
| [adc.check.accessibility.semantic-markup](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1569c175-c689-55bc-a13e-a08bdb7e91c6) | partial | Accessibility |
| [adc.check.accessibility.contrast-ratio](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a344a531-d87a-5c07-9e1d-747f8105bafa) | partial | Accessibility |

`separation-of-concerns` passes: `Callout` only maps a tone to classes through `cva` and to an icon through a lookup table, and delegates class merging to `cn()` from `../lib/utils`. `unit-test-coverage` is partial: the `Callout` block in `site-elements-a.test.tsx` covers title and body, the default tone, all three tones and `className` merging, but not the empty title and body cases, the icon glyphs, `data-tone` or `calloutVariants`. `semantic-markup` is partial: the root is a plain `div` with no role, which adds no misleading semantics, but the tone is not exposed to assistive technology (see the open question on `tone-announcement`). `contrast-ratio` is partial: the tokens are not measured in the source (see the open question on `contrast`).

