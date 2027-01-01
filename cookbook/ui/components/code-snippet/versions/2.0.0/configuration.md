
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `code` | `string` | required | The code, rendered verbatim as text and copied by the button. |
| `language` | `string` | none | Optional label shown in uppercase beside the copy button; omit for no label. |
| `wrap` | `boolean` | `false` | Wrap long lines inside the box instead of scrolling it sideways; for a narrow surface such as a dialog. Line breaks in `code` stay, and copy still copies `code` exactly. |
| `className` | `string` | none | Extra classes merged onto the outer block through `cn()`. |

