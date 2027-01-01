
- **Empty items (MUST)**: An empty `items` array renders an empty `dl` with no pairs; it does not throw and does not render a placeholder.
- **Null or empty value (MUST)**: A `key` or `value` of `null`, `undefined`, `false` or an empty string still produces its `dt` or `dd`, with empty content, because the component always renders both cells for each item. The source has no filter, so a missing value leaves a blank cell next to its key.
- **Zero as a value (MUST)**: The number 0 renders as "0"; the component does not test truthiness.
- **Long unbroken value (MUST)**: A value with no break opportunities wraps within the value column (`break-words`), and the 0 minimum on the value track keeps the list inside its container.
- **Long key (MUST widen the key column)**: The key column is `max-content`, so one very long key makes the whole key column that wide and leaves less room for values. The source has no key truncation or wrapping rule for this case, and the key cell has no `break-words`.
- **Duplicate keys (MUST)**: Items with equal keys each render a pair; nothing merges them.
- **Reordered or filtered items (SHOULD be aware)**: Because pairs are keyed by array index, a consumer that reorders or removes items while the pairs hold uncontrolled state (for example an input in a value) may see that state stay with the position rather than with the item.
- **Concurrent access**: Not applicable: the component is a pure function of its props, with no shared mutable state, timers or subscriptions.
- **Error states**: Not applicable: the component makes no network, file or storage call, and its source has no try or catch. Shape validation of the input happens in the caller; the site-renderer adapter throws `ElementShapeError` before this component is rendered.
- **Offline or disconnected state**: Not applicable: the component performs no I/O.
- **Boundary values**: No minimum or maximum on the number of items; the source does not paginate, virtualize or cap the list, so a very large array renders every pair.

