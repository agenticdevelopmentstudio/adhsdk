import { cva } from "class-variance-authority"

import { cn } from "../lib/utils"
import type { Tone } from "../lib/tone"

// Follows the "Status pill" card in the ADH Sites elements mockup
// (docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, `.pill`):
// a rounded pill with a leading dot, both in the tone's colour, and a soft
// tint for the tones that carry a state. Takes a family `Tone` (lib/tone), so
// the caller decides which tone a status word maps to.

const statusTagVariants = cva(
  "inline-flex items-center gap-1.5 whitespace-nowrap rounded-full border px-2.5 py-0.5 text-[0.72rem]",
  {
    variants: {
      tone: {
        neutral: "border-apt-border text-apt-text-muted",
        muted: "border-apt-border text-apt-text-dim",
        accent: "border-apt-gold bg-apt-gold/10 text-apt-gold-bright",
        blue: "border-apt-blue bg-apt-blue/10 text-apt-blue",
        orange: "border-apt-orange bg-apt-orange/10 text-apt-orange",
        success: "border-apt-green bg-apt-green/10 text-apt-green",
        error: "border-apt-red bg-apt-red/10 text-apt-red",
      } satisfies Record<Tone, string>,
    },
    defaultVariants: { tone: "neutral" },
  },
)

export interface StatusTagProps {
  /** The status word shown in the pill. */
  status: string
  tone?: Tone
  className?: string
}

export function StatusTag({ status, tone = "neutral", className }: StatusTagProps) {
  return (
    <span data-slot="status-tag" data-tone={tone} className={cn(statusTagVariants({ tone }), className)}>
      <span aria-hidden className="size-1.5 shrink-0 rounded-full bg-current" />
      {status}
    </span>
  )
}

export { statusTagVariants }
