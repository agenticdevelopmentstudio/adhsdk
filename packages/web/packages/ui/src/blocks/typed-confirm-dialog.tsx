"use client"

// The type-to-confirm step of a destructive action: the reader types the record's exact
// identifier before the confirm button arms. Extracted from adh-ui's DeleteEntitySection, which
// renders it for its own confirm step, so a feature can ask the same question without that
// section's disclosure (the Sites settings dialog's Danger zone).

import * as React from "react"

import { cn } from "../lib/utils"
import { Button } from "../components/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "../components/dialog"
import { ErrorText } from "../components/error-text"
import { Input } from "../components/input"
import { Label } from "../components/label"

export interface TypedConfirmDialogProps {
  open: boolean
  title: React.ReactNode
  description: React.ReactNode
  /** The exact value to type: case-sensitive, not trimmed. An empty value never arms the button. */
  confirmValue: string
  /** The input's label, e.g. "Type narratives-run to confirm". */
  inputLabel: React.ReactNode
  /** Draw the label above the input. Off, it is read only by assistive technology. */
  showLabel?: boolean
  /** The confirm button, e.g. "Permanently delete". */
  confirmLabel: string
  /** The confirm button while `onConfirm` runs, e.g. "Deleting…". */
  busyLabel: string
  /** Shown when `onConfirm` throws something that is not an `Error`. */
  failureMessage: string
  /** Performs the action. Throwing keeps the dialog open with the error under the input. */
  onConfirm: () => Promise<void>
  /** Cancel, ×, Escape, and after `onConfirm` succeeds. Never called while it runs. */
  onClose: () => void
  /**
   * Where focus goes when the dialog closes. By default it returns to what had focus when it
   * opened; a host that opens it from another dialog (which is gone by then) names the control
   * that started the flow.
   */
  finalFocus?: React.RefObject<HTMLElement | null>
}

/**
 * A destructive confirm whose button arms only once `confirmValue` is typed exactly. While the
 * action runs, both buttons are disabled and nothing dismisses the dialog; a failure shows inside
 * it; closing resets what was typed.
 */
export function TypedConfirmDialog({
  open,
  title,
  description,
  confirmValue,
  inputLabel,
  showLabel = false,
  confirmLabel,
  busyLabel,
  failureMessage,
  onConfirm,
  onClose,
  finalFocus,
}: TypedConfirmDialogProps): React.ReactElement {
  const inputId = React.useId()
  const inputRef = React.useRef<HTMLInputElement>(null)
  const [typed, setTyped] = React.useState("")
  const [busy, setBusy] = React.useState(false)
  const [error, setError] = React.useState<string | null>(null)

  // Each opening starts empty: closing resets what was typed, the busy state and the failure.
  // Adjusted while rendering the change of `open`, never synced in an effect after it.
  const [wasOpen, setWasOpen] = React.useState(open)
  if (open !== wasOpen) {
    setWasOpen(open)
    if (!open) {
      setTyped("")
      setBusy(false)
      setError(null)
    }
  }

  // Exact match, and never armed by an empty value matching the empty input.
  const armed = confirmValue.length > 0 && typed === confirmValue && !busy

  function close(): void {
    if (busy) return // never dismiss mid-action
    onClose()
  }

  async function confirm(): Promise<void> {
    if (!armed) return
    setBusy(true)
    setError(null)
    try {
      await onConfirm()
      setBusy(false)
      onClose()
    } catch (e) {
      setError(e instanceof Error ? e.message : failureMessage)
      setBusy(false)
    }
  }

  return (
    <Dialog
      open={open}
      onOpenChange={(next) => {
        if (!next) close()
      }}
    >
      {/* The dialog focuses the input itself (initialFocus), never `autoFocus`: React would focus
          it before the dialog notes what had focus, and closing would then return focus to the
          gone input, which leaves it on the page body. */}
      <DialogContent showClose={!busy} initialFocus={inputRef} finalFocus={finalFocus}>
        <DialogHeader>
          <DialogTitle>{title}</DialogTitle>
          <DialogDescription>{description}</DialogDescription>
        </DialogHeader>
        <div className="flex flex-col gap-2">
          <Label htmlFor={inputId} className={cn(showLabel ? "text-xs text-apt-text-muted" : "sr-only")}>
            {inputLabel}
          </Label>
          <Input
            ref={inputRef}
            id={inputId}
            autoComplete="off"
            spellCheck={false}
            value={typed}
            placeholder={confirmValue}
            onChange={(e) => setTyped(e.target.value)}
            aria-invalid={error ? true : undefined}
          />
          <ErrorText error={error} />
        </div>
        <DialogFooter>
          <Button variant="ghost" size="sm" onClick={close} disabled={busy}>
            Cancel
          </Button>
          <Button variant="destructive" size="sm" onClick={() => void confirm()} disabled={!armed}>
            {busy ? busyLabel : confirmLabel}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
