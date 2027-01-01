
**Decision**: Column count comes from the number of valid element children, clamped to 2 through 4, rather than from a `columns` prop.
**Rationale**: The source comment describes "one column per child (2 to 4)", so the content decides the count and the caller never has to keep a prop and the children in step. The clamp holds the layout to the range the mockup shows.
**Approved**: pending

**Decision**: The template is written to an inline `--cols` custom property and applied only from `sm`, instead of setting `grid-template-columns` inline.
**Rationale**: An inline `grid-template-columns` would apply at every width and could not be overridden by a breakpoint, so the stack below `sm` would be impossible. The custom property keeps the dynamic value inline while the breakpoint stays in the class list.
**Approved**: pending

**Decision**: Every track is `minmax(0, ...)` instead of a bare `fr`.
**Rationale**: The source comment says wide content (a code block, a table) then scrolls inside its column instead of stretching the grid. A bare `1fr` has an automatic minimum of its content width and would let the content widen the track.
**Approved**: pending

**Decision**: The wide column is a fixed `2fr` against `1fr`, and only the first or last column can be wide.
**Rationale**: The source offers `wide-first` and `wide-last` only, following the mockup's `.cols2` card; no arbitrary ratios are supported.
**Approved**: pending

**Decision**: `columnGridTemplate` is exported as a pure function.
**Rationale**: It holds the clamping and track rules in one testable place, which the source tests call directly with counts of 1 and 6 without rendering.
**Approved**: pending

**Decision**: Extra children beyond four are not trimmed or rejected.
**Rationale**: The source clamps only the template. The renderer's adapter passes all of an element's children, so a fifth child is placed on a new row by grid auto-placement rather than dropped.
**Approved**: pending

