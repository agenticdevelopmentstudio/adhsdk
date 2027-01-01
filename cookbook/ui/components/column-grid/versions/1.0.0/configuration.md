
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `split` | `"equal" \| "wide-first" \| "wide-last"` | `"equal"` | How the width is divided: all tracks equal, the first track twice the others, or the last track twice the others. |
| `children` | `ReactNode` | none | The columns; each valid element becomes one column. |
| `className` | `string` | none | Extra classes merged with the grid classes. |

`columnGridTemplate(count: number, split: ColumnSplit = "equal"): string` takes the column count (clamped to 2 through 4) and the split, and returns the `grid-template-columns` string.

