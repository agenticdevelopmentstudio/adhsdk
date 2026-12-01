
The shared `ColumnGrid` in `@adh-sdk/ui`: the "Columns" card of the ADH Sites elements mockup (the source comment cites `.cols2` in `docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html`). It is a CSS grid that lays its children side by side, one column per child element, for two to four columns. A `split` prop chooses how the width is divided: `equal`, `wide-first` (the first column twice the others) or `wide-last` (the last column twice the others). Below the `sm` breakpoint the columns stack into one.

Every track is `minmax(0, ...)`, so wide content such as a code block or a table scrolls inside its own column instead of stretching the grid, per the source comment.

The module exports three names: the `ColumnGrid` component, the `ColumnSplit` type (`"equal" | "wide-first" | "wide-last"`) and `columnGridTemplate(count, split)`, the pure function that builds the `grid-template-columns` value. `ColumnGrid` is stateless and presentational. The site renderer's `columns` element adapter renders it with the `split` prop and the element's rendered children.

