"use client"

// MultiStepDialog (cookbook/ui/blocks/multi-step-dialog.md): a create or setup dialog split into
// steps. One size for every step (the fixed size, or the large one a host opts into), the steps
// that apply in a StepTrack, the error above the footer, and one footer: Back at the left (its
// place kept on the first step), Cancel then the step's action at the right. A Done step swaps the
// footer for Close and the done action. The host owns the steps, the choices and the create; this
// block owns the frame, the footer and the guard on closing part-way.

import * as React from "react"

import { Button } from "../components/button"
import {
  Dialog,
  DialogBody,
  DialogContent,
  DialogDescription,
  DialogTitle,
} from "../components/dialog"
import type { HelpEntry } from "../components/help-content"
import { UnsavedChangesAlert } from "../components/unsaved-changes-alert"
import {
  BusyLock,
  DialogFooterError,
  DialogHelpButton,
  FIXED_DIALOG_SIZES,
  type FixedDialogSize,
} from "./dialog-chrome"
import { StepTrack } from "./step-track"

export interface MultiStepDialogAction {
  label: React.ReactNode
  onClick: () => void
  disabled?: boolean
}

export interface MultiStepDialogProps {
  /** e.g. "New site", or "Site created" on Done. */
  title: React.ReactNode
  help?: HelpEntry
  /** The steps that apply to the choices made so far, in order. */
  steps: readonly string[]
  /** Index into `steps` of the step showing. */
  current: number
  /** The step's line, under the track. */
  description?: React.ReactNode
  children: React.ReactNode
  /** The create's (or a step's) failure, above the footer. */
  error?: React.ReactNode
  /** Back, at the left. Omit on the first step: the place stays empty. */
  onBack?: () => void
  /** The step's action at the right: "Next", or the result on the last step ("Create site"). */
  action: MultiStepDialogAction
  /**
   * The Done step: the footer is Close and `action` (which opens the new record), with no Back and
   * no Cancel, and every way out calls `onClose` with no guard.
   */
  done?: boolean
  /**
   * The create (or a step's check) runs: the buttons are disabled, nothing dismisses the dialog,
   * and the step's fields are locked, so what is sent is what is on screen.
   */
  busy?: boolean
  /** Anything was typed or chosen: closing before Done asks Discard or Stay. */
  dirty: boolean
  /** The dialog closes: a clean Cancel, ×, Escape, Discard in the guard, or any close on Done. */
  onClose: () => void
  /** The guard's sentence on what is lost, e.g. "The new site has not been created." */
  discardDescription?: string
  /**
   * The dialog's size: `fixed` (the default, 960 by 736) for every step, or `large` (1280 by 864)
   * for a dialog with a step that lays out several columns. Either is capped to the window.
   */
  size?: FixedDialogSize
}

export function MultiStepDialog({
  title,
  help,
  steps,
  current,
  description,
  children,
  error,
  onBack,
  action,
  done = false,
  busy = false,
  dirty,
  onClose,
  discardDescription,
  size = "fixed",
}: MultiStepDialogProps): React.ReactElement {
  const [guarding, setGuarding] = React.useState(false)

  // Cancel, ×, Escape and Close all come here.
  function requestClose(): void {
    if (busy) return
    if (!done && dirty) setGuarding(true)
    else onClose()
  }

  return (
    <>
      <Dialog
        open
        onOpenChange={(open) => {
          if (!open) requestClose()
        }}
      >
        <DialogContent sheetOnPhone showClose={!busy} className={FIXED_DIALOG_SIZES[size]}>
          <div className="flex shrink-0 flex-col gap-3 border-b border-apt-border py-4 pr-12 pl-5">
            <div className="flex items-center gap-3">
              <DialogTitle className="min-w-0 flex-1">{title}</DialogTitle>
              {help && <DialogHelpButton entry={help} />}
            </div>
            <StepTrack steps={steps} current={current} className="sm:flex-nowrap" />
          </div>

          <DialogBody className="m-0 flex flex-col gap-4 p-5">
            {description !== undefined && description !== null && (
              <DialogDescription>{description}</DialogDescription>
            )}
            <BusyLock busy={busy}>{children}</BusyLock>
          </DialogBody>

          <div className="flex shrink-0 flex-col gap-2 border-t border-apt-border px-5 py-3">
            <DialogFooterError error={error} />
            <div className="flex items-center gap-3">
              {done ? (
                <>
                  <span className="grow" />
                  <Button variant="outline" size="sm" onClick={requestClose}>
                    Close
                  </Button>
                </>
              ) : (
                <>
                  {onBack ? (
                    <Button variant="ghost" size="sm" disabled={busy} onClick={onBack}>
                      Back
                    </Button>
                  ) : null}
                  <span className="grow" />
                  <Button variant="ghost" size="sm" disabled={busy} onClick={requestClose}>
                    Cancel
                  </Button>
                </>
              )}
              <Button size="sm" disabled={busy || action.disabled} onClick={action.onClick}>
                {action.label}
              </Button>
            </div>
          </div>
        </DialogContent>
      </Dialog>
      <UnsavedChangesAlert
        open={guarding}
        description={discardDescription}
        onDiscard={() => {
          setGuarding(false)
          onClose()
        }}
        onStay={() => setGuarding(false)}
      />
    </>
  )
}
