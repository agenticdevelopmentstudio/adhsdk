import type { ReactNode } from "react"
import { cva } from "class-variance-authority"
import { CircleCheck, Info, TriangleAlert, type LucideIcon } from "lucide-react"

import { cn } from "../lib/utils"

// Follows the "Callout" card in the ADH Sites elements mockup
// (docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, `.callout`):
// a bordered, tinted note with a heavier tone-coloured left edge and a leading
// icon in the tone's colour. The Alert look, narrowed to three tones, for
// passing information rather than errors.

/** The three tones a Callout can take. */
export type CalloutTone = "info" | "success" | "warning"

const calloutVariants = cva(
  "flex items-start gap-2.5 rounded-lg border border-l-[3px] border-apt-border px-3.5 py-2.5 text-sm text-apt-text",
  {
    variants: {
      tone: {
        info: "border-l-apt-blue bg-apt-blue/10",
        success: "border-l-apt-green bg-apt-green/10",
        warning: "border-l-apt-orange bg-apt-orange/10",
      },
    },
    defaultVariants: { tone: "info" },
  },
)

const CALLOUT_ICON: Record<CalloutTone, { Icon: LucideIcon; className: string }> = {
  info: { Icon: Info, className: "text-apt-blue" },
  success: { Icon: CircleCheck, className: "text-apt-green" },
  warning: { Icon: TriangleAlert, className: "text-apt-orange" },
}

export interface CalloutProps {
  /** The callout's tone; sets the icon, the left edge and the tint. */
  tone?: CalloutTone
  /** An optional bold first line. */
  title?: ReactNode
  children?: ReactNode
  className?: string
}

export function Callout({ tone = "info", title, children, className }: CalloutProps) {
  const { Icon, className: iconClass } = CALLOUT_ICON[tone]
  return (
    <div data-slot="callout" data-tone={tone} className={cn(calloutVariants({ tone }), className)}>
      <Icon aria-hidden className={cn("mt-0.5 size-3.5 shrink-0", iconClass)} />
      <div className="min-w-0 flex-1">
        {title ? (
          <div data-slot="callout-title" className="font-medium text-apt-text">
            {title}
          </div>
        ) : null}
        {children ? <div data-slot="callout-body">{children}</div> : null}
      </div>
    </div>
  )
}

export { calloutVariants }
