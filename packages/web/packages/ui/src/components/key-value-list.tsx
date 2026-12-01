import { Fragment, type ReactNode } from "react"

import { cn } from "../lib/utils"

// Follows the "Key/value" card in the ADH Sites elements mockup
// (docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, `.kv`):
// a two-column `<dl>` grid, the key column sized to its widest key and muted,
// the value column taking the rest.

export interface KeyValueItem {
  key: ReactNode
  value: ReactNode
}

export interface KeyValueListProps {
  items: KeyValueItem[]
  className?: string
}

export function KeyValueList({ items, className }: KeyValueListProps) {
  return (
    <dl
      data-slot="key-value-list"
      className={cn(
        "m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-[18px] gap-y-1 text-[0.8rem]",
        className,
      )}
    >
      {items.map((item, i) => (
        <Fragment key={i}>
          <dt className="text-apt-text-muted">{item.key}</dt>
          <dd className="m-0 break-words text-apt-text">{item.value}</dd>
        </Fragment>
      ))}
    </dl>
  )
}
