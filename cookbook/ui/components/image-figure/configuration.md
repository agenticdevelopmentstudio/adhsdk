
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `src` | `string` | none | The image URL. Absent means the file is not available and the unavailable box is drawn. |
| `alt` | `string` | required | Alternative text for the image; also the `aria-label` of the unavailable box. |
| `caption` | `ReactNode` | none | Content of the `figcaption`; nothing is drawn when falsy. |
| `className` | `string` | none | Extra classes merged onto the `figure`. |

