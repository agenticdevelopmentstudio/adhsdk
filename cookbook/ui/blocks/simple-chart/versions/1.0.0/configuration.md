
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `kind` | `"line"` or `"bar"` | required | Line or bar drawing. |
| `labels` | readonly string array | required | One label per data point. |
| `series` | readonly array of name and values | required | One or two series; later ones are not drawn. Each value is a number or null. |
| `caption` | string | none | Text under the chart; also the default accessible name. |
| `ariaLabel` | string | caption, else "Chart" | Accessible name for the chart. |
| `className` | string | none | Extra classes on the root. |

