import { Children, isValidElement, type CSSProperties, type ReactNode } from "react"

import { cn } from "../lib/utils"

// Follows the "Columns" card in the ADH Sites elements mockup
// (docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, `.cols2`):
// a CSS grid with one column per child (2 to 4). `wide-first` makes the first
// column twice the others, `wide-last` the last. Below the `sm` breakpoint the
// columns stack into one. Tracks are `minmax(0, …)` so wide content (a code
// block, a table) scrolls inside its column instead of stretching the grid.

/** How a ColumnGrid divides its width. */
export type ColumnSplit = "equal" | "wide-first" | "wide-last"

/** The `grid-template-columns` value for `count` columns under `split`. */
export function columnGridTemplate(count: number, split: ColumnSplit = "equal"): string {
  const n = Math.min(4, Math.max(2, count))
  const tracks = Array.from({ length: n }, () => "minmax(0,1fr)")
  if (split === "wide-first") tracks[0] = "minmax(0,2fr)"
  if (split === "wide-last") tracks[n - 1] = "minmax(0,2fr)"
  return tracks.join(" ")
}

export interface ColumnGridProps {
  split?: ColumnSplit
  children?: ReactNode
  className?: string
}

export function ColumnGrid({ split = "equal", children, className }: ColumnGridProps) {
  const count = Children.toArray(children).filter(isValidElement).length
  const style = { "--cols": columnGridTemplate(count, split) } as CSSProperties
  return (
    <div
      data-slot="column-grid"
      data-split={split}
      style={style}
      className={cn("grid grid-cols-1 gap-3 sm:[grid-template-columns:var(--cols)]", className)}
    >
      {children}
    </div>
  )
}
