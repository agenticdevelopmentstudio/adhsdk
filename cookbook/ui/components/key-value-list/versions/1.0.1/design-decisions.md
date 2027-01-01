
**Decision**: The list is a native `dl` with `dt` and `dd` children, laid out by CSS grid, with no wrapper element around a pair.
**Rationale**: A single grid with two tracks lets the key column size to the widest key across every row, which wrapped pairs could not do without subgrid. The source comment ties the layout to the `.kv` card in the elements mockup.

**Decision**: The key track is `max-content` and the value track is `minmax(0,1fr)`.
**Rationale**: `max-content` sizes keys to the widest key as the mockup requires, while the `0` minimum on the value track lets long values wrap inside the container instead of forcing the grid wider than it.

**Decision**: Both `key` and `value` are `ReactNode`, not strings.
**Rationale**: Callers can pass formatted content, such as a badge or a link, without a new prop. The renderer adapter in `site-renderer` passes strings and scalar text.

**Decision**: Pairs are keyed by array index (`Fragment key={i}`) rather than by the item key.
**Rationale**: `key` is a `ReactNode`, which cannot serve as a React key, and items have no id. The cost is that reordering or removing items can carry state in a cell to the wrong pair; this is acceptable for static display content and is technical debt for any consumer who puts controls in a cell.

**Decision**: Only `items` and `className` are accepted; the root accepts no other `dl` props.
**Rationale**: The source props type is closed, which keeps the component a fixed shape. The cost is that a consumer cannot add an `aria-label` or `id` to the list (see `list-name`).

**Decision**: Coverage is a single test beside the component, shared with five sibling elements in `site-elements-a.test.tsx`.
**Rationale**: Evidence for the Compliance rating of `unit-test-coverage`: the test covers structure and the muted key class only, so the layout, wrapping and empty-list vectors in this recipe (kv-003 to kv-011) have no test yet.

**Approved**: pending

