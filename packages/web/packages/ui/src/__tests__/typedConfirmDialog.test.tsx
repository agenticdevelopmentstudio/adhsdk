// TypedConfirmDialog: the button arms only on the exact value; a failure stays inside the dialog;
// and closing resets it, so every opening starts empty with nothing left over from the last one
// (adjusted while rendering the change of `open`, not in an effect).
import * as React from "react"
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, fireEvent, render, screen } from "@testing-library/react"

import { TypedConfirmDialog } from "../blocks/typed-confirm-dialog"

afterEach(cleanup)

function Host({
  onConfirm,
  onClose,
}: {
  onConfirm: () => Promise<void>
  onClose?: () => void
}): React.ReactElement {
  const [open, setOpen] = React.useState(true)
  return (
    <>
      <button type="button" onClick={() => setOpen(true)}>
        Reopen
      </button>
      <TypedConfirmDialog
        open={open}
        title="Delete it?"
        description="This cannot be undone."
        confirmValue="narratives-run"
        inputLabel="Type narratives-run to confirm"
        confirmLabel="Permanently delete"
        busyLabel="Deleting…"
        failureMessage="Failed to delete."
        onConfirm={onConfirm}
        onClose={() => {
          onClose?.()
          setOpen(false)
        }}
      />
    </>
  )
}

const input = () => screen.getByLabelText("Type narratives-run to confirm") as HTMLInputElement
const confirmButton = () => screen.getByRole("button", { name: "Permanently delete" })

describe("TypedConfirmDialog", () => {
  it("arms only on the exact value", () => {
    render(<Host onConfirm={vi.fn(async () => undefined)} />)
    expect(confirmButton()).toBeDisabled()
    fireEvent.change(input(), { target: { value: "Narratives-run" } })
    expect(confirmButton()).toBeDisabled()
    fireEvent.change(input(), { target: { value: "narratives-run" } })
    expect(confirmButton()).toBeEnabled()
  })

  it("keeps a failure inside the dialog, and a reopening starts empty with no error", async () => {
    const onConfirm = vi.fn(async () => {
      throw new Error("Server said no")
    })
    const onClose = vi.fn()
    render(<Host onConfirm={onConfirm} onClose={onClose} />)
    fireEvent.change(input(), { target: { value: "narratives-run" } })
    fireEvent.click(confirmButton())
    expect(await screen.findByText("Server said no")).toBeInTheDocument()
    // tcd-010 in full: the rejection keeps it open, shows the message and never closes it.
    expect(screen.getByRole("dialog")).toBeInTheDocument()
    expect(onClose).not.toHaveBeenCalled()

    fireEvent.click(screen.getByRole("button", { name: "Cancel" }))
    fireEvent.click(screen.getByRole("button", { name: "Reopen", hidden: true }))

    expect(input().value).toBe("")
    expect(screen.queryByText("Server said no")).toBeNull()
    expect(confirmButton()).toBeDisabled()
  })
})
