
- **Empty labels or series**: The component MUST show TrendChart's empty message and MUST still render the caption.
- **All-null values**: The component MUST show the empty message, because TrendChart checks for any non-null value.
- **Null in a series**: The component MUST treat it as a gap and break the line; it MUST NOT plot zero in a line chart. In a bar chart a null draws a zero-height bar (TrendChart renders `value ?? 0` as the bar height).
- **More than two series**: The component MUST silently ignore the third and later series and give no warning.
- **Two series with `kind="bar"`**: The component MUST draw only the first series; the second is dropped without notice.
- **Values shorter or longer than labels**: The source does not check that `values` has one entry per label. TrendChart reads a missing entry as null for the tooltip and table. Extra values beyond the labels draw extra bars in a bar chart, and in a line chart plot beyond the right edge because x positions are computed from the label count; neither case is guarded by SimpleChart. The table lists one row per label only.
- **Empty-string `ariaLabel`**: Because the fallback uses `??`, an empty string is kept and is not replaced by the caption. This is a quirk of the source.
- **Boundary values**: Zero is a real value and is drawn; negative values are not handled specially, since axis ticks run from zero upward (TrendChart `niceTicks`).
- **Concurrent access**: Not applicable: the component is a pure render of its props and holds no shared state.
- **Error states and offline**: Not applicable: the component performs no network, storage or parsing work.

