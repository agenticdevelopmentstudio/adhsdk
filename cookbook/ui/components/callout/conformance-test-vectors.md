
The tests are in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx` (the `Callout` block). They assert utility classes, because the file notes that jsdom cannot resolve Tailwind into computed styles. Vectors callout-001 to callout-004 come from those tests; the others are derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| callout-001 | renders-title, renders-body | render `<Callout title="Heads up">Costs are estimates.</Callout>` (test: renders its title and body) | text `Heads up` and text `Costs are estimates.` are both present |
| callout-002 | default-info, info-tone | render `<Callout>Text</Callout>` (test: defaults to the info tone) | the `data-slot="callout"` element has classes `border-l-apt-blue` and `bg-apt-blue/10` |
| callout-003 | info-tone, success-tone, warning-tone | render each tone with body `Text` (test: paints each tone with its own edge, tint and icon colour) | `info`: `border-l-apt-blue`, `bg-apt-blue/10`, icon `text-apt-blue`; `success`: `border-l-apt-green`, `bg-apt-green/10`, icon `text-apt-green`; `warning`: `border-l-apt-orange`, `bg-apt-orange/10`, icon `text-apt-orange` |
| callout-004 | merges-classname | render `<Callout className="extra">Text</Callout>` (test: merges className) | root has class `extra` |
| callout-005 | renders-div, marks-slot, marks-tone | render `<Callout tone="warning">Text</Callout>` | root is a `div` with `data-slot="callout"` and `data-tone="warning"` |
| callout-006 | default-info, marks-tone | render `<Callout>Text</Callout>` | root has `data-tone="info"` |
| callout-007 | omits-empty-title | render `<Callout>Text</Callout>`, then `<Callout title="">Text</Callout>` | no element with `data-slot="callout-title"` in either |
| callout-008 | omits-empty-body | render `<Callout title="Only a title" />` | the title is present and no element with `data-slot="callout-body"` exists |
| callout-009 | title-before-body, title-weight | render `<Callout title="T">B</Callout>` | the title element precedes the body element in the same column and has class `font-medium` |
| callout-010 | icon-hidden, icon-leading | render any tone | the first child of the root is an `svg` with `aria-hidden="true"`, before the text column |
| callout-011 | info-icon, success-icon, warning-icon | render each tone and read the `svg` | `info` shows the `Info` glyph, `success` shows `CircleCheck`, `warning` shows `TriangleAlert` (three distinct glyphs) |
| callout-012 | omits-empty-title | render `<Callout title={0}>Text</Callout>` | no title element, because `0` is falsy |
| callout-013 | exports-variants | `calloutVariants({ tone: "success" })` | returns a string containing `border-l-apt-green` and `bg-apt-green/10` |
| callout-014 | no-role, no-extra-props | render `<Callout id="c1">Text</Callout>` (cast to bypass the type) | root has no `role`, no `aria-live` and no `id` attribute |
| callout-015 | row-layout, hairline-border, rounded-corners, padding, base-type | any render | root class contains `flex`, `items-start`, `gap-2.5`, `rounded-lg`, `border`, `border-l-[3px]`, `border-apt-border`, `px-3.5`, `py-2.5`, `text-sm`, `text-apt-text` |
| callout-016 | icon-sizing, text-column-fills | any render | the icon has `size-3.5`, `mt-0.5`, `shrink-0`; the text column has `min-w-0` and `flex-1` |

