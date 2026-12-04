
- **Empty label** (`label=""`): The status region has an empty accessible name and a screen reader announces nothing for it. The component does not guard against this (MUST, by the **status-label** requirement, pass the value through verbatim); the caller is responsible for a non-empty label.
- **Zero rows** (`rows={0}`): The component MUST render only the header placeholder inside the box (table-skeleton-004).
- **Negative or fractional rows**: `rows` is passed to `Array.from({ length: rows })`, which treats a negative length as 0 and truncates a fraction, so `rows={-1}` renders only the header and `rows={2.7}` renders 2 rows. A non-finite value such as `Infinity` throws a `RangeError`. This is the behavior the source has; the component SHOULD be given a whole number from 0 up, because nothing in the Sites feature passes anything else.
- **Very large rows**: The component draws every row it is asked for and does not cap the count; the box grows past the pane and scrolls with it (SHOULD stay at the handful of rows a pane shows at once; the Sites feature passes 3 or the default 5).
- **Concurrent access**: Not applicable: the component is a stateless render of its props with no shared state.
- **Error states**: Not applicable: the component fetches nothing and cannot fail; the caller swaps it for an error view when its read fails (the Sites panes show a "Couldn't load …" message with Try again).
- **Offline or disconnected**: Not applicable: the component makes no network request; how long it stays up is the caller's concern.

