"use client"

// The settings dialog (cookbook/ui/blocks/settings-dialog.md): one fixed-size modal that holds a
// record's settings. A section list on the left (the Danger zone last, under a divider), the
// chosen section on the right, the save error above the footer, and Cancel then Save at the
// bottom right. The host owns the draft, the sections' markers and the save; this block owns the
// frame, the footer and the guard on every way out of a dirty dialog.
//
// Named RecordSettingsDialog, not SettingsDialog: shipr's feature already exports a
// SettingsDialog of its own, a frame round its repository settings form.

import * as React from "react"

import { cn } from "../lib/utils"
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
import { BusyLock, DialogFooterError, DialogHelpButton, FIXED_DIALOG_SIZE } from "./dialog-chrome"

export interface RecordSettingsSection {
  key: string
  label: string
  /** The Danger zone: drawn under a divider. Pass it last. */
  danger?: boolean
  /** The section holds unsaved changes: a dot named "unsaved changes". */
  dirty?: boolean
  /** The section holds an error: a red dot named "has an error". Wins over `dirty`. */
  error?: boolean
}

export interface RecordSettingsDialogProps {
  /** e.g. "Site settings". */
  title: React.ReactNode
  /** The record's name, under the title. */
  description?: React.ReactNode
  /** The header's "?" help. */
  help?: HelpEntry
  /** In order; a `danger` section belongs last. */
  sections: readonly RecordSettingsSection[]
  /** The key of the section showing. */
  section: string
  onSectionChange: (key: string) => void
  /** The chosen section's body. */
  children: React.ReactNode
  /** The draft differs from the saved settings: Save is enabled and every way out is guarded. */
  dirty: boolean
  /**
   * A save (or the check before it) is running: both buttons disabled, nothing dismisses, and the
   * section's fields are locked, so the draft being saved is the draft on screen.
   */
  busy?: boolean
  /** Save's label while `busy`. Default "Saving…"; a host checking first passes "Checking…". */
  busyLabel?: string
  /** The save's failure, above the footer. */
  error?: React.ReactNode
  onSave: () => void
  /** The dialog closes: a pristine Cancel, ×, Escape, or Discard in the guard. */
  onClose: () => void
  /** The guard's sentence on what is lost, when the host can name it. */
  discardDescription?: string
}

/** A section row's marker: a dot with an accessible name, never colour alone. */
function SectionMarker({ section }: { section: RecordSettingsSection }): React.ReactElement | null {
  if (section.error)
    return <span role="img" aria-label="has an error" className="size-1.5 shrink-0 rounded-full bg-apt-red" />
  if (section.dirty)
    return <span role="img" aria-label="unsaved changes" className="size-1.5 shrink-0 rounded-full bg-apt-gold" />
  return null
}

export function RecordSettingsDialog({
  title,
  description,
  help,
  sections,
  section,
  onSectionChange,
  children,
  dirty,
  busy = false,
  busyLabel = "Saving…",
  error,
  onSave,
  onClose,
  discardDescription,
}: RecordSettingsDialogProps): React.ReactElement {
  const [guarding, setGuarding] = React.useState(false)

  // Cancel, × and Escape all come here. Nothing closes the dialog while it saves.
  function requestClose(): void {
    if (busy) return
    if (dirty) setGuarding(true)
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
        <DialogContent sheetOnPhone showClose={!busy} className={FIXED_DIALOG_SIZE}>
          <div className="flex shrink-0 items-start gap-3 border-b border-apt-border py-4 pr-12 pl-5">
            <div className="flex min-w-0 flex-1 flex-col gap-0.5">
              <DialogTitle>{title}</DialogTitle>
              {description !== undefined && (
                <DialogDescription className="truncate">{description}</DialogDescription>
              )}
            </div>
            {help && <DialogHelpButton entry={help} />}
          </div>

          <div className="flex min-h-0 flex-1 max-sm:flex-col">
            <nav
              aria-label="Sections"
              className="shrink-0 border-apt-border p-2 max-sm:border-b sm:w-48 sm:border-r"
            >
              <ul className="m-0 flex list-none flex-col gap-0.5 p-0 max-sm:flex-row max-sm:flex-wrap">
                {sections.map((s) => {
                  const chosen = s.key === section
                  return (
                    <React.Fragment key={s.key}>
                      {s.danger && (
                        <li role="separator" aria-hidden className="my-1.5 h-px bg-apt-border max-sm:hidden" />
                      )}
                      <li>
                        <button
                          type="button"
                          aria-current={chosen ? "true" : undefined}
                          onClick={() => onSectionChange(s.key)}
                          className={cn(
                            "flex w-full items-center gap-2 rounded-md px-2.5 py-1.5 text-left text-sm outline-none transition-colors",
                            "focus-visible:ring-2 focus-visible:ring-apt-gold/40",
                            chosen
                              ? "bg-apt-surface-2 font-medium text-apt-text"
                              : "text-apt-text-muted hover:bg-apt-surface-2 hover:text-apt-text",
                            s.danger && !chosen && "text-apt-red/80 hover:text-apt-red",
                          )}
                        >
                          <span className="min-w-0 flex-1 truncate">{s.label}</span>
                          <SectionMarker section={s} />
                        </button>
                      </li>
                    </React.Fragment>
                  )
                })}
              </ul>
            </nav>
            <DialogBody className="m-0 p-5">
              <BusyLock busy={busy}>{children}</BusyLock>
            </DialogBody>
          </div>

          <div className="flex shrink-0 flex-col gap-2 border-t border-apt-border px-5 py-3">
            <DialogFooterError error={error} />
            <div className="flex items-center justify-end gap-3">
              <Button variant="ghost" size="sm" disabled={busy} onClick={requestClose}>
                Cancel
              </Button>
              <Button size="sm" disabled={!dirty || busy} onClick={onSave}>
                {busy ? busyLabel : "Save"}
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
