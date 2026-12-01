import type { ReactElement } from "react"

import { cn } from "../lib/utils"
import { TrendChart, type TrendSeries } from "./trend-chart"

// The "Chart" card in the ADH Sites element mockups (elements.html, `.chart`): labels and one or
// two number series, drawn as bars or a line, with a caption under it.
//
// A thin layer over `TrendChart` that picks the colours, so a caller passes only numbers. The
// first series is the family accent and the second blue, as the mockup's `.chart i` and
// `.chart i.b`, read from the theme tokens so the chart follows the theme. `TrendChart` already
// draws the legend only when it shows more than one series, and a bar chart shows the first
// series only.

export interface SimpleChartSeries {
  name: string
  /** One per label. Null is a gap, not a zero. */
  values: readonly (number | null)[]
}

export interface SimpleChartProps {
  kind: "line" | "bar"
  labels: readonly string[]
  /** One or two series; any beyond the second are not drawn. */
  series: readonly SimpleChartSeries[]
  caption?: string
  /** Says what the chart shows, for a screen reader. Defaults to the caption. */
  ariaLabel?: string
  className?: string
}

/** The family palette, in series order: the accent, then blue. */
export const SIMPLE_CHART_COLORS = ["var(--color-apt-gold)", "var(--color-apt-blue)"] as const

export function SimpleChart({
  kind,
  labels,
  series,
  caption,
  ariaLabel,
  className,
}: SimpleChartProps): ReactElement {
  const colored: TrendSeries[] = series.slice(0, SIMPLE_CHART_COLORS.length).map((s, i) => ({
    name: s.name,
    values: s.values,
    color: SIMPLE_CHART_COLORS[i]!,
  }))

  return (
    <div data-slot="simple-chart" className={cn("min-w-0", className)}>
      <TrendChart
        labels={labels}
        series={colored}
        variant={kind === "bar" ? "bars" : "line"}
        ariaLabel={ariaLabel ?? caption ?? "Chart"}
      />
      {caption && <p className="m-0 mt-1.5 text-xs text-apt-text-dim">{caption}</p>}
    </div>
  )
}
