import { useId, type ReactNode } from "react"

import { cn } from "../lib/utils"
import { Label, labelClass } from "../components/label"
import { FieldFootnote } from "../components/field-footnote"
import { fieldCaptionClass } from "../lib/typography"

// The family's standard form row: a caption and its control, wrapped in the shared
// Label so the caption is implicitly associated with the input it contains. Below it,
// `FieldFootnote` renders the `error` if there is one and the `hint` otherwise, so
// forms stop re-implementing inline error text. Compose with the Input/Select/Switch/
// Textarea primitives.
//
// A control that is SEVERAL controls, such as a row of toggles, takes `group`. A `<label>` names
// one control: around several it names the first with everything written inside it, and a click
// on the caption presses that one. A group is named by its caption and a click on it does nothing.
//
// Two layouts. `"stacked"` (the default, and every existing caller) puts the caption
// ABOVE the control. `"inline"` puts it BESIDE it, in a fixed-width right-aligned
// column — for a GROUP of short-captioned rows that should read as a table
// ("Categories: […]" over "Tags: […]"). The column's width is the
// `--apt-field-label-w` custom property rather than a prop, because alignment is a
// property of the GROUP: a wrapper sets it once and every inline field inside lines
// up, without any field having to know what its neighbours are called.

// The one width every inline `Field` group in the family agrees on. A wrapper that sets
// `--apt-field-label-w` any other way is still legal (it's a custom property, not this
// constant, that `Field` actually reads) — but two sibling subtrees that both want the SAME
// column (document-identity-field.tsx's identity rows and categories-and-tags.tsx's, in
// `ResearchDetail`) must read one source rather than each writing its own copy of `6.5rem`
// that happens, today, to match.
export const FIELD_LABEL_GROUP_CLASS = "[--apt-field-label-w:6.5rem]"

export function Field({
  label,
  hint,
  error,
  errorId,
  layout = "stacked",
  group = false,
  className,
  children,
}: {
  label: ReactNode
  hint?: ReactNode
  /** Inline error message; shown in place of `hint` when set. */
  error?: ReactNode
  /** Names the error line, for a control that points `aria-describedby` at it — see
   *  {@link FieldFootnote}. The control is the caller's child here, so the caller owns
   *  both ends of the wiring; `Field` only makes the target nameable. */
  errorId?: string
  /** Caption above the control (default) or beside it in the shared label column. */
  layout?: "stacked" | "inline"
  /** The control is several controls: the caption names the group of them, and is no `<label>`. */
  group?: boolean
  className?: string
  children: ReactNode
}) {
  const inline = layout === "inline"
  const captionId = useId()
  const rowClass = cn(
    inline
      ? "grid w-full grid-cols-[var(--apt-field-label-w,8rem)_minmax(0,1fr)] items-center gap-x-3 gap-y-1"
      : "flex flex-col items-start gap-1.5",
    className,
  )
  const row = (
    <>
      <span id={group ? captionId : undefined} className={cn(fieldCaptionClass, inline && "justify-self-end text-right")}>
        {label}
      </span>
      {/* Inline mode wraps the control in ONE cell: a caller may pass several children
          (CategoryField passes its control row AND its rename Dialog), and in a grid each
          of those would claim a column of its own. */}
      {inline ? <div className="flex min-w-0 flex-col gap-2">{children}</div> : children}
      <FieldFootnote
        hint={hint}
        error={error}
        errorId={errorId}
        className={inline ? "col-start-2" : undefined}
      />
    </>
  )
  return group ? (
    <div role="group" aria-labelledby={captionId} className={cn(labelClass, rowClass)}>
      {row}
    </div>
  ) : (
    <Label className={rowClass}>{row}</Label>
  )
}

// The footnote's home is `components/` (blocks compose components, never the other
// way round, and components need the footnote too), and it is re-exported here
// because this block's subpath is where the controls that cannot use `Field`
// already import it from.
export { FieldFootnote } from "../components/field-footnote"
