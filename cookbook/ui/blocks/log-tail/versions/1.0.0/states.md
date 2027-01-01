
| State | Appearance change |
|-------|------------------|
| Default (following) | Rows pinned to the newest line; no button |
| Scrolled up, no new lines | List stays where the reader left it; no button |
| Scrolled up, newer lines unseen | The "Jump to latest" button floats over the bottom-right corner |
| Focused (keyboard) | 2px ring in the strong border color around the list |
| Empty | Only the `emptyLabel` text in the list |
| Error row | Red-tinted background, red text and red cross glyph |
| Hover | Not applicable to the list: the source defines no hover style on rows or the list. The button's hover comes from the shared Button |
| Pressed (active) | Not applicable to the list: no `:active` style. The shared Button defines its own pressed style for the jump button |
| Disabled | Not applicable: neither the list nor the jump button is ever disabled in source |
| Loading | Not applicable: the component receives all lines as props and has no loading state; an empty list shows the empty label |

