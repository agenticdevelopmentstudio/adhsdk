
| State | Appearance change |
|-------|------------------|
| Default | Plot of the chosen kind with axis, gridlines and optional caption; a "View as table" disclosure sits under the chart. |
| Pressed | Not applicable: SimpleChart has no control of its own. Pointer-down on the plot moves the crosshair exactly as a hover does (TrendChart). |
| Disabled | Not applicable: SimpleChart has no disabled prop and is not a control. |
| Focused | Not applicable to SimpleChart itself. The only focusable element is the "View as table" summary inside TrendChart. |
| Loading | Not applicable: the component takes data synchronously and has no loading prop. |
| Empty | TrendChart's centered "No data in this range." message at the plot height; the caption still shows. |
| Hover | A crosshair, point markers and a tooltip appear on a line chart; on a bar chart the non-hovered bars dim to 55 percent opacity (TrendChart). |

