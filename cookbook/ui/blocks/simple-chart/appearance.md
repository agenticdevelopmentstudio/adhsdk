
- **Corner radius**: None on the card root. Bars in the bar variant have rounded top corners (TrendChart `rounded-t`).
- **Padding**: None on the root; spacing comes from TrendChart's own layout.
- **Font**: Caption is `text-xs`. Axis labels, legend and tooltip use TrendChart's monospace sizes (10px axis labels, 11px legend and tooltip).
- **Background**: None on the root (transparent). A line chart with one series gets a fill under each run of more than one point, at 10 percent of the series color (TrendChart). The tooltip uses the `apt-surface` token.
- **Foreground/Text**: Caption uses `text-apt-text-dim`. Series use `var(--color-apt-gold)` then `var(--color-apt-blue)`.
- **Border**: None on the root. Gridlines use the `apt-border` token (TrendChart).
- **Shadow**: None on the root. The tooltip has a medium shadow (TrendChart).
- **Min/Max size**: Root `min-w-0`, no maximum. Plot height is TrendChart's default of 200 pixels, which SimpleChart does not change. Bars are at most 24 pixels wide each (TrendChart).
- **Caption spacing**: The caption has zero margin except a top margin of `mt-1.5`.
- **Contrast**: NEEDS REVIEW: Not implemented in source. The source names the tokens `--color-apt-gold`, `--color-apt-blue` and `apt-text-dim` but does not state their values or check contrast against the surface; the theme token definitions and a measured contrast result for light and dark themes would settle it.

