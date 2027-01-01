
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the renderer adds no animation of its own. Motion in the shared components it wraps (accordion, progress) is theirs. |
| Increase Contrast | Deferred to the theme and the `apt-*` tokens; the renderer sets no color values. See the open question on `token-contrast`. |
| Differentiate Without Color | Checklist rows use a glyph and a screen-reader-only status word beside the color; the alert has an icon and a title. The placeholder is text in a dashed box. Other tone-colored elements (badge, status pill) rely on their shared components' own treatment. |

