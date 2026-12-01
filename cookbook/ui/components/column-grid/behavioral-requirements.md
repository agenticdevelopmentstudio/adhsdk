
- **renders-div**: The component MUST render a `div` element.
- **marks-slot**: The component MUST set `data-slot="column-grid"` on the rendered element.
- **marks-split**: The component MUST set a `data-split` attribute on the rendered element whose value is the active `split`.
- **default-split-equal**: With no `split`, the component MUST use `equal`.
- **renders-children**: The component MUST render its children as direct children of the grid element.
- **grid-display**: The component MUST lay out as a CSS grid (`grid`) with a `gap-3` gap between tracks.
- **stacks-narrow**: Below the `sm` breakpoint the component MUST lay out as one column (`grid-cols-1`).
- **columns-from-sm**: From the `sm` breakpoint up, the component MUST apply the `--cols` custom property as `grid-template-columns`.
- **cols-property**: The component MUST set the `--cols` custom property inline to the value `columnGridTemplate` returns for the child count and split.
- **counts-elements**: The component MUST count only valid React elements as columns; text, numbers and other non-element children MUST NOT add a column.
- **count-clamped**: `columnGridTemplate` MUST clamp the column count to a minimum of 2 and a maximum of 4.
- **equal-tracks**: With `equal`, every track MUST be `minmax(0,1fr)`.
- **wide-first-track**: With `wide-first`, the first track MUST be `minmax(0,2fr)` and the others `minmax(0,1fr)`.
- **wide-last-track**: With `wide-last`, the last track MUST be `minmax(0,2fr)` and the others `minmax(0,1fr)`.
- **tracks-shrinkable**: Every track MUST have a minimum of 0 (`minmax(0, ...)`) so overflowing content scrolls inside its column rather than widening the grid.
- **template-joined**: `columnGridTemplate` MUST join the tracks with a single space.
- **merges-classname**: The component MUST merge a consumer `className` with its own classes through `cn()`.
- **exports-template**: The module MUST export `columnGridTemplate` and the `ColumnSplit` type alongside `ColumnGrid`.

