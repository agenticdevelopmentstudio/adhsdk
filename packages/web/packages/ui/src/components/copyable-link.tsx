"use client"

import { cn } from "../lib/utils"
import { CopyButton } from "./copy-button"

// A full URL shown as a live link with a copy button beside it. The visible text and the href
// are the same full URL, scheme included, so what a reader sees is what opens and what is
// copied. It opens in a new tab with the safe-new-tab rel; the copy button is the shared
// CopyButton, copying the full URL.
export interface CopyableLinkProps {
  /** The full URL, scheme included: the link's href, its text, and what the copy button copies. */
  url: string
  /** The copy button's accessible name (also its hover title). */
  copyLabel?: string
  className?: string
  /** Classes for the anchor itself. */
  linkClassName?: string
}

export function CopyableLink({ url, copyLabel = "Copy address", className, linkClassName }: CopyableLinkProps) {
  return (
    <span className={cn("inline-flex min-w-0 items-center gap-1.5", className)}>
      <a
        href={url}
        target="_blank"
        rel="noopener noreferrer"
        className={cn(
          "min-w-0 truncate rounded-sm font-mono text-xs text-apt-blue underline-offset-2 outline-none hover:underline focus-visible:ring-2 focus-visible:ring-apt-gold/40",
          linkClassName,
        )}
      >
        {url}
      </a>
      <CopyButton label={copyLabel} getText={() => url} className="shrink-0" />
    </span>
  )
}
