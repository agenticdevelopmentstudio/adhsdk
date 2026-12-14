"use client"

// A dialog that asks which of a list of things to choose: one row per thing, each with a checkbox,
// a label, an optional detail beside it and an optional note under it, then Cancel and a confirm
// whose label the host names. The boxes open as the rows say (`checked`); the reader's toggles are
// kept by the dialog until it closes, so the host hands over the state it has and reads back the
// ids that end up checked. With no rows it shows the host's empty message, and a host may offer one
// extra action there (or under the rows), which usually adds a row. First consumer: the Sites
// Files topic, choosing which elements of a page show a file.

import * as React from "react"

import { cn } from "../lib/utils"
import { Button } from "../components/button"
import { Checkbox } from "../components/checkbox"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "../components/dialog"
import { ErrorText } from "../components/error-text"
import { BusyLock } from "./dialog-chrome"

/** One row of the list. */
export interface CheckboxListDialogRow {
  /** Unique in the list; the id the confirm hands back when the row is checked. */
  id: string
  /** What the row is, the checkbox's accessible name. */
  label: string
  /** A quieter word beside the label, e.g. the kind of thing it is. */
  detail?: React.ReactNode
  /** A line under the label, e.g. what checking it will replace. */
  note?: React.ReactNode
  /** Whether the box opens checked. */
  checked: boolean
  /** A row that is shown but cannot be changed. */
  disabled?: boolean
}

/** An extra button the host offers in the dialog's body, e.g. "Add a file list". */
export interface CheckboxListDialogAction {
  label: string
  onClick: () => void
  disabled?: boolean
}

export interface CheckboxListDialogProps {
  open: boolean
  title: React.ReactNode
  description?: React.ReactNode
  rows: readonly CheckboxListDialogRow[]
  /** Shown in place of the list when there are no rows. */
  emptyMessage?: React.ReactNode
  /** An extra action, drawn under the list (or under the empty message). */
  extraAction?: CheckboxListDialogAction
  /** The confirm button, e.g. "Save" or "Upload". */
  confirmLabel: string
  /** The confirm button while `onConfirm` runs, e.g. "Saving…". Defaults to `confirmLabel`. */
  busyLabel?: string
  /** Shown when `onConfirm` throws something that is not an `Error`. */
  failureMessage?: string
  /**
   * Called with the ids of the rows that are checked. Throwing (or rejecting) keeps the dialog open
   * with the error above the buttons; resolving closes it.
   */
  onConfirm: (checked: ReadonlySet<string>) => void | Promise<void>
  /** Cancel, ×, Escape, and after `onConfirm` resolves. Never called while it runs. */
  onClose: () => void
  /** An error the host already has, shown above the buttons. */
  error?: string | null
  className?: string
}

/**
 * A list of checkboxes in a dialog, confirmed or cancelled as a whole. While `onConfirm` runs the
 * list and both buttons are held and nothing dismisses the dialog; a failure shows inside it;
 * closing forgets the reader's toggles, so each opening starts from the rows' `checked`.
 */
export function CheckboxListDialog({
  open,
  title,
  description,
  rows,
  emptyMessage,
  extraAction,
  confirmLabel,
  busyLabel,
  failureMessage = "Something went wrong.",
  onConfirm,
  onClose,
  error: hostError,
  className,
}: CheckboxListDialogProps): React.ReactElement {
  // The reader's toggles, by row id. A row with no entry reads its own `checked`, so a row the host
  // adds while the dialog is open (an "Add a file list") opens as it says.
  const [toggled, setToggled] = React.useState<ReadonlyMap<string, boolean>>(new Map())
  const [busy, setBusy] = React.useState(false)
  const [error, setError] = React.useState<string | null>(null)

  // Each opening starts from the rows: closing forgets the toggles, the busy state and the failure.
  // Adjusted while rendering the change of `open`, never synced in an effect after it.
  const [wasOpen, setWasOpen] = React.useState(open)
  if (open !== wasOpen) {
    setWasOpen(open)
    if (!open) {
      setToggled(new Map())
      setBusy(false)
      setError(null)
    }
  }

  const isChecked = (row: CheckboxListDialogRow): boolean => toggled.get(row.id) ?? row.checked

  function toggle(row: CheckboxListDialogRow, next: boolean): void {
    if (busy || row.disabled) return
    setToggled((all) => {
      const map = new Map(all)
      if (next === row.checked) map.delete(row.id)
      else map.set(row.id, next)
      return map
    })
  }

  function close(): void {
    if (busy) return // never dismiss mid-action
    onClose()
  }

  async function confirm(): Promise<void> {
    if (busy) return
    const checked = new Set(rows.filter(isChecked).map((row) => row.id))
    setBusy(true)
    setError(null)
    try {
      await onConfirm(checked)
      setBusy(false)
      onClose()
    } catch (e) {
      setError(e instanceof Error ? e.message : failureMessage)
      setBusy(false)
    }
  }

  const shownError = error ?? hostError ?? null

  return (
    <Dialog
      open={open}
      onOpenChange={(next) => {
        if (!next) close()
      }}
    >
      <DialogContent showClose={!busy} data-checkbox-list-dialog="" className={cn("max-w-lg", className)}>
        <DialogHeader>
          <DialogTitle>{title}</DialogTitle>
          {description ? <DialogDescription>{description}</DialogDescription> : null}
        </DialogHeader>
        <BusyLock busy={busy}>
          {rows.length === 0 ? (
            emptyMessage ? (
              <p data-slot="checkbox-list-empty" className="text-sm text-apt-text-muted">
                {emptyMessage}
              </p>
            ) : null
          ) : (
            <ul data-slot="checkbox-list" className="flex max-h-80 flex-col gap-1 overflow-y-auto">
              {rows.map((row) => (
                <CheckboxListRow
                  key={row.id}
                  row={row}
                  checked={isChecked(row)}
                  disabled={busy || row.disabled === true}
                  onChange={(next) => toggle(row, next)}
                />
              ))}
            </ul>
          )}
          {extraAction ? (
            <div>
              <Button
                variant="outline"
                size="sm"
                disabled={busy || extraAction.disabled === true}
                onClick={extraAction.onClick}
              >
                {extraAction.label}
              </Button>
            </div>
          ) : null}
        </BusyLock>
        <ErrorText error={shownError} />
        <DialogFooter>
          <Button variant="ghost" size="sm" onClick={close} disabled={busy}>
            Cancel
          </Button>
          <Button size="sm" onClick={() => void confirm()} disabled={busy}>
            {busy ? (busyLabel ?? confirmLabel) : confirmLabel}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}

/** One row: the box, its label and detail, and the note under them. */
function CheckboxListRow({
  row,
  checked,
  disabled,
  onChange,
}: {
  row: CheckboxListDialogRow
  checked: boolean
  disabled: boolean
  onChange: (next: boolean) => void
}): React.ReactElement {
  const labelId = React.useId()
  const noteId = React.useId()
  return (
    <li data-slot="checkbox-list-row" data-row-id={row.id}>
      {/* The whole row is the box's label, so a click on its words toggles it too. */}
      <label className="flex cursor-pointer items-start gap-3 rounded-md px-2 py-1.5 hover:bg-apt-surface-2">
        <Checkbox
          className="mt-0.5"
          checked={checked}
          disabled={disabled}
          aria-labelledby={labelId}
          aria-describedby={row.note ? noteId : undefined}
          onCheckedChange={(next) => onChange(next === true)}
        />
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="flex min-w-0 items-baseline gap-2">
            <span id={labelId} className="truncate text-sm text-apt-text">
              {row.label}
            </span>
            {row.detail ? <span className="shrink-0 text-xs text-apt-text-muted">{row.detail}</span> : null}
          </span>
          {row.note ? (
            <span id={noteId} data-slot="checkbox-list-note" className="text-xs text-apt-text-muted">
              {row.note}
            </span>
          ) : null}
        </span>
      </label>
    </li>
  )
}
