
- **semantic-structure**: The component uses the native `dl`, `dt` and `dd` elements, so assistive technology can announce the list as a set of terms and descriptions without any added ARIA.
- **no-aria**: The source adds no `role`, `aria-label` or `aria-labelledby`; the list relies on its native semantics and on the text of its keys.
- **keyboard**: Not applicable: the component renders no interactive element, so it has no tab stop and no key handling. Any interactive `ReactNode` a consumer places in a `key` or `value` brings its own keyboard behavior.
- **tap-target**: Not applicable: no element in the component is a pointer target; the 44×44pt minimum applies to controls a consumer places inside a cell.
- **text-contrast**: NEEDS REVIEW: Not implemented in source. The component sets the key color to `text-apt-text-muted` and the value color to `text-apt-text` at 0.8rem, but the source does not state the resolved values of those tokens or the background they sit on; a contrast measurement of `apt-text-muted` against each page and card background in light and dark themes would settle whether it meets the WCAG 2.1 AA 4.5:1 ratio for text this size.
- **list-name**: The `dl` has no accessible name, and the props type allows only `items` and `className`, so a consumer cannot supply `aria-label` or `aria-labelledby`. The list is a non-interactive group of terms and descriptions whose meaning comes from its keys.

