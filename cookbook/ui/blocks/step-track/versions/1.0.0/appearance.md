
- **Corner radius**: The mark is a full circle (`rounded-full`).
- **Padding**: The list has no padding or margin of its own (`m-0 p-0`). Each step holds its mark and name with a 6px gap (`gap-1.5`). A connector has 8px of horizontal margin.
- **Font**: The row is `text-xs`. The mark's glyph is 0.68rem; it is bold for `current` and `failed` and regular otherwise.
- **Background**: The list has none. The `current` mark fills with the gold accent (`apt-gold`) and the `failed` mark with red (`apt-red`); `done` and `todo` marks have no fill. A connector is a 1px rule in the border colour (`apt-border`).
- **Foreground/Text**: A step's name takes the colour for its state: `apt-text-muted` for done, `apt-gold` for current, `apt-red` for failed and `apt-text-dim` for todo. A `done` mark's glyph is `apt-green`; a `current` or `failed` glyph is the page background colour (`apt-bg`) on its fill; a `todo` mark's number inherits the dim label colour.
- **Border**: Every mark has a 1px border: `apt-green` for done, `apt-gold` for current, `apt-red` for failed and `apt-border` for todo.
- **Shadow**: None.
- **Min/Max size**: The mark is 20 by 20px (`size-5`) and does not shrink (`flex-none`). A connector is 1px high and at least 14px wide. The list has no width or height limit.

