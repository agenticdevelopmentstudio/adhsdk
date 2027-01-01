
**Decision**: SimpleChart owns only color selection and delegates all drawing, interaction, legend and table view to TrendChart.
**Rationale**: The source comment calls it "a thin layer over `TrendChart` that picks the colours, so a caller passes only numbers". One drawing implementation keeps behavior consistent between the two blocks.
**Approved**: pending

**Decision**: The palette is two fixed theme tokens, the accent then blue, and series after the second are dropped silently.
**Rationale**: The source mirrors the mockup's `.chart i` and `.chart i.b` styles, and the `series` doc comment states "any beyond the second are not drawn". Reading colors from tokens makes the chart follow the theme.
**Approved**: pending

**Decision**: A bar chart draws the first series only and shows no legend.
**Rationale**: TrendChart's `bars` variant is documented for "a single count per period", and SimpleChart passes `bars` for `kind="bar"` without further handling. A caller that supplies two series for a bar chart loses the second without notice.
**Approved**: pending

**Decision**: The accessible name falls back from `ariaLabel` to `caption` to "Chart" using nullish coalescing.
**Rationale**: The prop comment says it "defaults to the caption", and the literal "Chart" ensures the figure always has a name. Nullish coalescing keeps an explicit empty string, so an empty `ariaLabel` yields an empty name.
**Approved**: pending

**Decision**: The SHOULD on statelessness is a recommendation rather than a MUST.
**Rationale**: The current source has no state, but nothing in a caller depends on it, so a port MAY keep interaction state in the wrapper if its chart primitive requires it.
**Approved**: pending

