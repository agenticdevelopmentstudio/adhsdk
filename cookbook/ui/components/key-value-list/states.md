
Not applicable: `KeyValueList` is inert. It holds no state, has no props for pressed, disabled, focused or loading, and its source defines no interactive handlers and no hover, active or focus styles. Its only variation is the content of `items` and `className`.

| State | Appearance change |
|-------|------------------|
| Default | The only state. Muted keys left, values right. |
| Pressed | Not applicable: no interaction handler in source. |
| Disabled | Not applicable: no disabled prop in source. |
| Focused | Not applicable: no focusable element is rendered. |
| Loading | Not applicable: no loading prop; items are supplied synchronously. |
| Empty | An `items` array of length 0 renders an empty grid with no visible content. |

