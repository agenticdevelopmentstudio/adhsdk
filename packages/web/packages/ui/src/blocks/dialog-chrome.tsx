"use client"

// The pieces the two fixed-size dialogs share (RecordSettingsDialog and MultiStepDialog): their one
// size, the "?" help control in the header, and the error line above the footer. Each is written
// once here so the two dialogs read as one family.

import { CircleHelp } from "lucide-react"
import type { ReactElement, ReactNode } from "react"

import { cn } from "../lib/utils"
import { quietControlClass } from "../lib/quiet-control"
import type { HelpEntry } from "../components/help-content"
import { HelpPopoverContent } from "../components/help-popover"
import { Popover, PopoverTrigger } from "../components/popover"

/**
 * 960 by 736 CSS pixels, capped to the window, laid out as a column with no padding of its own,
 * so a header, a body that scrolls (`DialogBody`) and a footer stack inside it. The size is set
 * with `sm:` classes only, so `sheetOnPhone` makes it a sheet below `sm`.
 */
export const FIXED_DIALOG_SIZE =
  "flex flex-col gap-0 overflow-hidden p-0 sm:h-[min(46rem,90dvh)] sm:w-[min(60rem,calc(100vw-2rem))] sm:max-w-none"

/** The header's "?": a quiet button that opens the dialog's help. Sits left of the dialog's ×. */
export function DialogHelpButton({ entry }: { entry: HelpEntry }): ReactElement {
  return (
    <Popover>
      <PopoverTrigger aria-label="Help" className={cn(quietControlClass, "p-0.5")}>
        <CircleHelp className="size-4" aria-hidden />
      </PopoverTrigger>
      <HelpPopoverContent entry={{ flavor: "help", ...entry }} side="bottom" align="end" />
    </Popover>
  )
}

/**
 * Locks a fixed-size dialog's body while it saves or submits: a `display: contents` fieldset that
 * is disabled (native fields) and inert (custom controls such as radios drawn as spans, and
 * pointer and keyboard input), so the draft being sent is the draft on screen. Adds no box.
 */
export function BusyLock({ busy, children }: { busy: boolean; children: ReactNode }): ReactElement {
  return (
    <fieldset
      data-slot="dialog-busy-lock"
      disabled={busy}
      inert={busy}
      aria-busy={busy || undefined}
      className="contents m-0 min-w-0 border-0 p-0"
    >
      {children}
    </fieldset>
  )
}

/** The one error line above a fixed-size dialog's footer buttons. Draws nothing without an error. */
export function DialogFooterError({ error }: { error: ReactNode }): ReactElement | null {
  if (error === null || error === undefined || error === false || error === "") return null
  return (
    <div role="alert" data-slot="dialog-footer-error" className="text-sm text-apt-red">
      {error}
    </div>
  )
}
