
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| simple-chart-001 | bar-kind, bar-first-series-only | `kind="bar"`, labels a, b, c, one series "done" [1, 2, 3] (test: "passes bars to TrendChart for a bar chart") | No `svg` element in the output; bars are HTML elements. |
| simple-chart-002 | line-kind | `kind="line"`, same data (test: "draws a line for a line chart") | An `svg polyline` is present. |
| simple-chart-003 | caption-render, no-legend-single | `kind="line"`, one series, `caption="Per minute"` (test: "draws the caption and a legend only with two series") | Text "Per minute" is present; no list element. |
| simple-chart-004 | legend-two-series | Same, with a second series "failed" [0, 1, 0] added (same test, after rerender) | A list element (the legend) is present. |
| simple-chart-005 | two-series-limit, second-series-blue | Line chart with three series | Exactly two polylines are drawn; the first stroke is `var(--color-apt-gold)` and the second `var(--color-apt-blue)`. |
| simple-chart-006 | bar-first-series-only | `kind="bar"`, two series | Only the first series' bars are drawn and no legend is shown. |
| simple-chart-007 | caption-absent | No `caption` prop, or `caption=""` | No caption paragraph is rendered. |
| simple-chart-008 | aria-label-explicit | `ariaLabel="Builds"`, `caption="Per minute"` | The figure's accessible name is "Builds". |
| simple-chart-009 | aria-label-from-caption | No `ariaLabel`, `caption="Per minute"` | The figure's accessible name is "Per minute". |
| simple-chart-010 | aria-label-fallback | Neither `ariaLabel` nor `caption` | The figure's accessible name is "Chart". |
| simple-chart-011 | empty-data, caption-with-empty | `labels=[]`, one series, `caption="Per minute"` | "No data in this range." and "Per minute" are both shown. |
| simple-chart-012 | empty-data | One series whose values are all null | "No data in this range." is shown instead of a plot. |
| simple-chart-013 | null-is-gap | Line chart, values [1, null, 3] | Two separate runs, each a lone point drawn as a dot, with no line crossing the gap. |
| simple-chart-014 | class-name, root-slot, shrinkable-root | `className="w-64"` | The root has `data-slot="simple-chart"` and classes `min-w-0` and `w-64`. |
| simple-chart-015 | palette-export | Import `SIMPLE_CHART_COLORS` | It equals the ordered pair of the gold token then the blue token. |
| simple-chart-016 | series-passthrough | Series named "done" and "failed" | The legend and table show those names unchanged. |
| simple-chart-017 | stateless | Render, then rerender with new props | Output reflects the new props with no stale data. |

The existing tests (in `site-elements-b.test.tsx`) cover only vectors 001 to 004. Vectors 005 to 017 are derived from the source and from TrendChart behavior and have no test beside them.

