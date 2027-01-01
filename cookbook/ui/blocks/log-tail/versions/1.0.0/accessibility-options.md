
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not handled: LogTail itself defines no animation and scrolls by setting the scroll position directly rather than smoothly, but the jump button is the shared Button, whose base classes include `transition-all` and a one-pixel press dip, with no reduced-motion branch. |
| Increase Contrast | Not handled: no contrast-preference branch; contrast depends on the theme tokens named under Accessibility. |
| Differentiate Without Color | A line's kind is shown by both a glyph and a color, and an error row also gets a tint. The glyph is hidden from assistive technology; see the open question on `kind-announced`. |

