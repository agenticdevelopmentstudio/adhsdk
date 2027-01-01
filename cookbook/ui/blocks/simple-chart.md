---
id: e9e93975-f273-4691-b09f-2f363908b679
title: "SimpleChart"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Caller-friendly chart card: labels and one or two number series drawn as a line or bars in the family palette, with an optional caption."
platforms:
  - typescript
  - web
tags:
  - chart
  - data-visualization
  - analytics
depends-on:
  - 1109f2ef-a36d-4d6d-a57d-83dc08ce7b20
related: []
references: []
approved-by: ""
approved-date: ""
---

# SimpleChart

## Overview

SimpleChart is the "Chart" card of the ADH Sites element mockups: category labels and one or two number series, drawn as a line or as bars, with a caption underneath. It is a thin layer over [adhsdk.ingredient.ui.blocks.trend-chart](cookbook:1109f2ef-a36d-4d6d-a57d-83dc08ce7b20) whose only job is to choose the colors, so a caller passes numbers and never a color. The first series takes the family accent and the second takes blue, both read from theme tokens so the chart follows the theme.

Use it where a page author supplies plain data and expects a ready-made, themed chart. Use TrendChart directly when the caller needs custom colors, a custom height, value or label formatters, or a custom empty message, because SimpleChart exposes none of them.

SimpleChart holds no state. The hover crosshair, tooltip, legend, empty state and table view all belong to TrendChart.

## Behavioral Requirements

- **line-kind**: The component MUST draw the series as a line chart when `kind` is `line`.
- **bar-kind**: The component MUST draw the series as bars when `kind` is `bar`.
- **bar-first-series-only**: A bar chart MUST draw the first series only, even when two series are supplied (the layer delegates this to TrendChart, whose comment states "a bar chart shows the first series only").
- **two-series-limit**: The component MUST draw at most two series and MUST ignore any series after the second.
- **first-series-accent**: The first series MUST be colored with the theme token `var(--color-apt-gold)`, the family accent.
- **second-series-blue**: The second series MUST be colored with the theme token `var(--color-apt-blue)`.
- **theme-token-colors**: Series colors MUST be passed as CSS custom property references rather than literal color values, so the chart follows the active theme.
- **palette-export**: The module MUST export `SIMPLE_CHART_COLORS`, the ordered palette of accent then blue.
- **series-passthrough**: Each drawn series MUST keep its `name` and its `values` unchanged.
- **null-is-gap**: A `null` entry in `values` MUST be treated as a gap, never as zero (the `values` doc comment says "Null is a gap, not a zero"; TrendChart breaks the line at a null and a lone point gets a dot).
- **legend-two-series**: The component MUST show a legend naming the series only when two series are drawn in a line chart, because TrendChart draws the legend only for more than one drawn series.
- **no-legend-single**: The component MUST NOT show a legend when one series is drawn.
- **caption-render**: When `caption` is a non-empty string, the component MUST render it as a paragraph beneath the chart.
- **caption-absent**: When `caption` is omitted or empty, the component MUST NOT render a caption paragraph.
- **aria-label-explicit**: When `ariaLabel` is supplied, the chart MUST use it as its accessible name.
- **aria-label-from-caption**: When `ariaLabel` is omitted and `caption` is supplied, the chart MUST use the caption as its accessible name.
- **aria-label-fallback**: When neither `ariaLabel` nor `caption` is supplied, the chart MUST use the accessible name "Chart".
- **root-slot**: The root element MUST carry `data-slot="simple-chart"`.
- **class-name**: The component MUST merge `className` onto the root element after the base class `min-w-0`.
- **shrinkable-root**: The root element MUST allow itself to shrink below its content width (class `min-w-0`).
- **empty-data**: When `labels` is empty, `series` is empty, or no series has a non-null value, the component MUST show the TrendChart empty message "No data in this range." in place of the plot. In a bar chart only the first series counts, so a null-only first series is empty even when a second series has values. The empty state renders no figure, so it has no accessible name and no table.
- **caption-with-empty**: The component MUST still render a supplied caption when the chart is in its empty state.
- **stateless**: The component SHOULD hold no state of its own; interaction state lives in TrendChart.

## Appearance

- **Corner radius**: None on the card root. Bars in the bar variant have rounded top corners (TrendChart `rounded-t`).
- **Padding**: None on the root; spacing comes from TrendChart's own layout.
- **Font**: Caption is `text-xs`. Axis labels, legend and tooltip use TrendChart's monospace sizes (10px axis labels, 11px legend and tooltip).
- **Background**: None on the root (transparent). A line chart with one series gets a fill under each run of more than one point, at 10 percent of the series color (TrendChart). The tooltip uses the `apt-surface` token.
- **Foreground/Text**: Caption uses `text-apt-text-dim`. Series use `var(--color-apt-gold)` then `var(--color-apt-blue)`.
- **Border**: None on the root. Gridlines use the `apt-border` token (TrendChart).
- **Shadow**: None on the root. The tooltip has a medium shadow (TrendChart).
- **Min/Max size**: Root `min-w-0`, no maximum. Plot height is TrendChart's default of 200 pixels, which SimpleChart does not change. Bars are at most 24 pixels wide each (TrendChart).
- **Caption spacing**: The caption has zero margin except a top margin of `mt-1.5`.
- **Contrast**: NEEDS REVIEW: Not implemented in source. The source names the tokens `--color-apt-gold`, `--color-apt-blue` and `apt-text-dim` but does not state their values or check contrast against the surface; the theme token definitions and a measured contrast result for light and dark themes would settle it.

## States

| State | Appearance change |
|-------|------------------|
| Default | Plot of the chosen kind with axis, gridlines and optional caption; a "View as table" disclosure sits under the chart. |
| Pressed | Not applicable: SimpleChart has no control of its own. Pointer-down on the plot moves the crosshair exactly as a hover does (TrendChart). |
| Disabled | Not applicable: SimpleChart has no disabled prop and is not a control. |
| Focused | Not applicable to SimpleChart itself. The only focusable element is the "View as table" summary inside TrendChart. |
| Loading | Not applicable: the component takes data synchronously and has no loading prop. |
| Empty | TrendChart's centered "No data in this range." message at the plot height; the caption still shows. |
| Hover | A crosshair, point markers and a tooltip appear on a line chart; on a bar chart the non-hovered bars dim to 55 percent opacity (TrendChart). |

## Accessibility

- **chart-name**: When data is present, the chart is exposed as a figure labeled by `ariaLabel`, falling back to the caption and then to "Chart" (see the `aria-label-*` requirements).
- **table-alternative**: The drawn marks are hidden from assistive technology, and a "View as table" disclosure inside TrendChart lists every label and value, with the accessible name as the table caption. SimpleChart relies on this for non-visual access.
- **caption-text**: The caption is a plain paragraph, readable by a screen reader in document order.
- **keyboard-crosshair**: The crosshair and tooltip respond to pointer events only (move, down, leave), so a keyboard user reaches the data through the "View as table" disclosure, which lists every label and value.
- **color-only-series**: NEEDS REVIEW: Not implemented in source. The two series differ only by color in the plot and in the legend swatches, with no pattern, marker shape or dash; guidance on whether differentiation without color is required for this card would settle it.
- **target-size**: Not applicable: SimpleChart adds no click or tap target; the only control is TrendChart's table disclosure.

## Conformance Test Vectors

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

## Edge Cases

- **Empty labels or series**: The component MUST show TrendChart's empty message and MUST still render the caption.
- **All-null values**: The component MUST show the empty message, because TrendChart checks for any non-null value.
- **Null in a series**: The component MUST treat it as a gap and break the line; it MUST NOT plot zero in a line chart. In a bar chart a null draws a zero-height bar (TrendChart renders `value ?? 0` as the bar height).
- **More than two series**: The component MUST silently ignore the third and later series and give no warning.
- **Two series with `kind="bar"`**: The component MUST draw only the first series; the second is dropped without notice.
- **Values shorter or longer than labels**: The source does not check that `values` has one entry per label. TrendChart reads a missing entry as null for the tooltip and table. Extra values beyond the labels draw extra bars in a bar chart, and in a line chart plot beyond the right edge because x positions are computed from the label count; neither case is guarded by SimpleChart. The table lists one row per label only.
- **Empty-string `ariaLabel`**: Because the fallback uses `??`, an empty string is kept and is not replaced by the caption. This is a quirk of the source.
- **Boundary values**: Zero is a real value and is drawn; negative values are not handled specially, since axis ticks run from zero upward (TrendChart `niceTicks`).
- **Concurrent access**: Not applicable: the component is a pure render of its props and holds no shared state.
- **Error states and offline**: Not applicable: the component performs no network, storage or parsing work.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `kind` | `"line"` or `"bar"` | required | Line or bar drawing. |
| `labels` | readonly string array | required | One label per data point. |
| `series` | readonly array of name and values | required | One or two series; later ones are not drawn. Each value is a number or null. |
| `caption` | string | none | Text under the chart; also the default accessible name. |
| `ariaLabel` | string | caption, else "Chart" | Accessible name for the chart. |
| `className` | string | none | Extra classes on the root. |

## Deep Linking

Not applicable: SimpleChart is a presentational block with no route or URL of its own.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none; literal) | Chart | Fallback accessible name when no `ariaLabel` or `caption` is given |
| (none; literal) | No data in this range. | TrendChart empty message, not overridable from SimpleChart |
| (none; literal) | View as table | TrendChart disclosure summary |
| (none; literal) | Period | TrendChart table column header |

- **string-externalization**: NEEDS REVIEW: Not implemented in source. The fallback name "Chart" and the TrendChart strings are literal English and cannot be overridden from SimpleChart, and numbers format with the `en` locale; a localization requirement from the product owner would settle whether they must be externalized.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the source defines no animation or transition. |
| Increase Contrast | No special handling; colors come from theme tokens (see the open question on `Contrast`). |
| Differentiate Without Color | No special handling (see the open question on `color-only-series`). |

## Feature Flags

Not applicable: the source reads no flag and always renders.

## Analytics

Not applicable: the source emits no events.

## Privacy

- **Data collected**: None. The component only draws what the caller passes.
- **Storage**: None.
- **Transmission**: None.
- **Retention**: Not applicable.

## Logging

Not applicable: the source writes no log output.

## Platform Notes

- **SwiftUI**: Start from Swift Charts: a `Chart` with `LineMark` or `BarMark`, `foregroundStyle(by:)` with a two-color scale, and a `Text` caption in a `VStack`. Swift Charts draws all series in a bar chart, so truncate to the first series yourself, and a nil value needs `defined` handling to leave a gap. Set `accessibilityLabel` on the chart and offer `accessibilityChartDescriptor` in place of the table disclosure.
- **Compose**: Compose has no built-in chart; build a `Canvas` drawing a `Path` per run of non-null values (a gap starts a new `moveTo`) or use a charting library. Apply `Modifier.semantics { contentDescription = ... }` for the accessible name, and read the two colors from `MaterialTheme.colorScheme` roles rather than literals.
- **React/Web**: Source files are `packages/web/packages/ui/src/blocks/simple-chart.tsx` and the TrendChart it wraps in the same folder. Tailwind classes reference `apt-*` theme tokens; colors are CSS variables resolved by the document theme. Tests live in `packages/web/packages/ui/src/__tests__/site-elements-b.test.tsx`.
- **AppKit / UIKit**: Use Swift Charts hosted in `NSHostingView` or `UIHostingController` on current OS versions, or a custom `CAShapeLayer` path per run. Use `NSColor` or `UIColor` asset-catalog colors for the two tokens, and set `accessibilityLabel` on the view with `accessibilityElements` for the table alternative.
- **WinUI 3**: WinUI 3 has no chart control. Compose a `UserControl` with a `StackPanel` holding the plot and a `TextBlock` caption (style `CaptionTextBlockStyle`, foreground a `ThemeResource` brush). For the plot, either use LiveCharts2 or the Windows Community Toolkit, or draw it on a `Canvas` with one `Polyline` per run of non-null values (a null ends the run) and `Rectangle` elements for bars. Define the accent and blue as `SolidColorBrush` entries in `ThemeDictionaries` with Light, Dark and HighContrast values, referenced through `ThemeResource`, so the chart follows theme changes. Set `AutomationProperties.Name` on the control (fall back to the caption, then "Chart") and `AutomationProperties.LandmarkType` is not needed. Put the data table in an `Expander` containing a `ListView` or `DataGrid`, and show an empty-state `TextBlock` when there is no data. Pointer crosshair maps to `PointerMoved` and `PointerExited` on the plot, with `VisualStateManager` states for hover and empty, and a `Popup` or `Flyout` for the tooltip; add key handling to the plot if keyboard access is wanted, since the source offers none.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/simple-chart.tsx` | unverified |

## Design Decisions

**Decision**: SimpleChart owns only color selection and delegates all drawing, interaction, legend and table view to TrendChart.
**Rationale**: The source comment calls it "a thin layer over `TrendChart` that picks the colours, so a caller passes only numbers". One drawing implementation keeps behavior consistent between the two blocks.
**Approved**: pending

**Decision**: The palette is two fixed theme tokens, the accent then blue, and series after the second are dropped silently.
**Rationale**: The source mirrors the mockup's `.chart i` and `.chart i.b` styles, and the `series` doc comment states "any beyond the second are not drawn". Reading colors from tokens makes the chart follow the theme.
**Approved**: pending

**Decision**: A bar chart draws the first series only and shows no legend.
**Rationale**: TrendChart's `bars` variant is documented for "a single count per period", and SimpleChart passes `bars` for `kind="bar"` without further handling. A caller that supplies two series for a bar chart loses the second without notice.
**Approved**: pending

**Decision**: The accessible name falls back from `ariaLabel` to `caption` to "Chart" using nullish coalescing.
**Rationale**: The prop comment says it "defaults to the caption", and the literal "Chart" ensures the figure always has a name. Nullish coalescing keeps an explicit empty string, so an empty `ariaLabel` yields an empty name.
**Approved**: pending

**Decision**: The SHOULD on statelessness is a recommendation rather than a MUST.
**Rationale**: The current source has no state, but nothing in a caller depends on it, so a port MAY keep interaction state in the wrapper if its chart primitive requires it.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | platform-compliance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

SimpleChart separates concerns cleanly: it chooses colors and a caption and hands everything else to TrendChart. Unit-test coverage is partial because the three tests beside it cover the line and bar kinds, the caption and the legend, but not the series limit, the colors, the accessible-name fallback, the empty state or the class merge. Semantic markup passes because the chart is a labeled figure with a real table alternative, while screen-reader support is partial because the crosshair is pointer-only, with the table disclosure as the only non-pointer path to the values. Theming passes because both series colors are theme tokens. The hardcoded-strings check fails because the fallback name and the TrendChart strings are literal English (the open question on `string-externalization`).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
