
SimpleChart is the "Chart" card of the ADH Sites element mockups: category labels and one or two number series, drawn as a line or as bars, with a caption underneath. It is a thin layer over [adhsdk.ingredient.ui.blocks.trend-chart](cookbook:1109f2ef-a36d-4d6d-a57d-83dc08ce7b20) whose only job is to choose the colors, so a caller passes numbers and never a color. The first series takes the family accent and the second takes blue, both read from theme tokens so the chart follows the theme.

Use it where a page author supplies plain data and expects a ready-made, themed chart. Use TrendChart directly when the caller needs custom colors, a custom height, value or label formatters, or a custom empty message, because SimpleChart exposes none of them.

SimpleChart holds no state. The hover crosshair, tooltip, legend, empty state and table view all belong to TrendChart.

