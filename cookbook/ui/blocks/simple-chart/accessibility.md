
- **chart-name**: When data is present, the chart is exposed as a figure labeled by `ariaLabel`, falling back to the caption and then to "Chart" (see the `aria-label-*` requirements).
- **table-alternative**: The drawn marks are hidden from assistive technology, and a "View as table" disclosure inside TrendChart lists every label and value, with the accessible name as the table caption. SimpleChart relies on this for non-visual access.
- **caption-text**: The caption is a plain paragraph, readable by a screen reader in document order.
- **keyboard-crosshair**: The crosshair and tooltip respond to pointer events only (move, down, leave), so a keyboard user reaches the data through the "View as table" disclosure, which lists every label and value.
- **color-only-series**: NEEDS REVIEW: Not implemented in source. The two series differ only by color in the plot and in the legend swatches, with no pattern, marker shape or dash; guidance on whether differentiation without color is required for this card would settle it.
- **target-size**: Not applicable: SimpleChart adds no click or tap target; the only control is TrendChart's table disclosure.

