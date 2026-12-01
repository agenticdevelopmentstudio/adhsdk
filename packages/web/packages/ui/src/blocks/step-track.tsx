import { Fragment, type ReactElement } from "react"

import { cn } from "../lib/utils"

// The "Steps" card in the ADH Sites element mockups (elements.html, `.stepper`): a row of named
// steps joined by connectors, showing which are done, which one is current, and which are still
// to come.
//
// A done step shows a tick, the current one its number on the accent (or a cross on red when the
// run failed there), and a later one its number, dim. The row wraps on narrow widths, and each
// connector shrinks to a short rule rather than pushing a step off the edge.

export interface StepTrackProps {
  steps: readonly string[]
  /** Index of the current step. -1 means none has started; `steps.length` means all are done. */
  current: number
  /** The current step failed: it shows a cross, in red. */
  failed?: boolean
  className?: string
}

export type StepTrackState = "done" | "current" | "failed" | "todo"

/** What step `index` shows, given the current index and whether it failed. */
export function stepTrackState(index: number, current: number, failed = false): StepTrackState {
  if (index < current) return "done"
  if (index === current) return failed ? "failed" : "current"
  return "todo"
}

const MARK: Record<StepTrackState, string> = {
  done: "border-apt-green text-apt-green",
  current: "border-apt-gold bg-apt-gold font-bold text-apt-bg",
  failed: "border-apt-red bg-apt-red font-bold text-apt-bg",
  todo: "border-apt-border",
}

const LABEL: Record<StepTrackState, string> = {
  done: "text-apt-text-muted",
  current: "text-apt-gold",
  failed: "text-apt-red",
  todo: "text-apt-text-dim",
}

export function StepTrack({ steps, current, failed = false, className }: StepTrackProps): ReactElement {
  return (
    <ol
      data-slot="step-track"
      className={cn("m-0 flex list-none flex-wrap items-center gap-y-2 p-0 text-xs", className)}
    >
      {steps.map((step, i) => {
        const state = stepTrackState(i, current, failed)
        return (
          <Fragment key={`${i}-${step}`}>
            {i > 0 && (
              <li aria-hidden className="mx-2 h-px min-w-3.5 flex-1 bg-apt-border" />
            )}
            <li
              data-state={state}
              aria-current={state === "current" || state === "failed" ? "step" : undefined}
              className={cn("flex items-center gap-1.5 whitespace-nowrap", LABEL[state])}
            >
              <span
                aria-hidden
                className={cn(
                  "inline-flex size-5 flex-none items-center justify-center rounded-full border text-[0.68rem]",
                  MARK[state],
                )}
              >
                {state === "done" ? "✓" : state === "failed" ? "✗" : i + 1}
              </span>
              {step}
              {state === "done" && <span className="sr-only"> (done)</span>}
              {state === "failed" && <span className="sr-only"> (failed)</span>}
            </li>
          </Fragment>
        )
      })}
    </ol>
  )
}
