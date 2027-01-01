
- **No children.** `Children.toArray` yields nothing, the count is 0 and `columnGridTemplate` clamps it to 2, so `--cols` holds two `minmax(0,1fr)` tracks over an empty grid. Behavior MUST match the clamp.
- **One child.** The count is clamped up to 2, so the single child fills the first of two equal tracks and the second track stays empty. A one-child `wide-first` still makes the first track `2fr`.
- **More than four children.** The template is clamped to 4 tracks. Extra children are not rejected; the grid places them on a further row under normal grid auto-placement, in the implicit tracks. This is the CSS consequence of the clamp, not separate source logic.
- **Non-element children.** Strings, numbers, `null` and booleans are not valid elements and are not counted, though text children are still rendered inside the grid.
- **Fragments.** A fragment is one valid element, so it counts as one column even if it contains several nodes.
- **Out-of-range count passed directly.** `columnGridTemplate` clamps any number (0, negative, 99) into 2 through 4. `NaN` is not handled specially: `Math.max` and `Math.min` return `NaN`, so `Array.from({ length: NaN })` yields no tracks. The template is an empty string for `equal` and `wide-last` (the write at index `NaN - 1` is not a track) and a single `minmax(0,2fr)` for `wide-first` (the write at index 0 adds one track).
- **Unknown split.** `split` is typed to three values. An untyped value outside them matches neither `wide-first` nor `wide-last`, so the tracks are equal while `data-split` still carries the given value.
- **Wide content.** Because tracks are `minmax(0, ...)`, an overflowing child such as a code block or a table overflows within its column's box and is expected to scroll there; the grid does not widen.
- **Narrow viewport.** Below `sm` the `--cols` property is set but unused, and the grid is one column.
- **Concurrent access.** Not applicable: the component is a synchronous render of props and holds no shared state.
- **Error and offline states.** Not applicable: the component performs no I/O and has no failure path of its own.
- **Prop order.** `className` is passed through `cn()` with the base classes; no remaining props are spread, so ids and other attributes are not forwarded.

