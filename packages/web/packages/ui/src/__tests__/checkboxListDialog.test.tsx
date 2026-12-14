// CheckboxListDialog (adh-sites-ux-fixes 4.4.22): the boxes open as the rows say; the confirm hands
// back the ids left checked; Cancel hands back nothing; a failure stays inside the dialog; with no
// rows it shows the empty message; the extra action is offered; a row added while open opens as it
// says; and closing forgets the toggles, so every opening starts from the rows.
import * as React from "react"
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react"

import { CheckboxListDialog, type CheckboxListDialogRow } from "../blocks/checkbox-list-dialog"

afterEach(cleanup)

const ROWS: CheckboxListDialogRow[] = [
  { id: "a", label: "Downloads", detail: "File list", checked: true },
  { id: "b", label: "File link", checked: false, note: "Now links brief.pdf; it will be replaced." },
]

function Host({
  rows = ROWS,
  onConfirm,
  onClose,
  emptyMessage,
  extraAction,
}: {
  rows?: CheckboxListDialogRow[]
  onConfirm: (checked: ReadonlySet<string>) => void | Promise<void>
  onClose?: () => void
  emptyMessage?: string
  extraAction?: { label: string; onClick: () => void }
}): React.ReactElement {
  const [open, setOpen] = React.useState(true)
  return (
    <>
      <button type="button" onClick={() => setOpen(true)}>
        Reopen
      </button>
      <CheckboxListDialog
        open={open}
        title="Where is run.png shown?"
        description="Check each element that should show it."
        rows={rows}
        emptyMessage={emptyMessage}
        extraAction={extraAction}
        confirmLabel="Save"
        busyLabel="Saving…"
        onConfirm={onConfirm}
        onClose={() => {
          onClose?.()
          setOpen(false)
        }}
      />
    </>
  )
}

const box = (name: string) => screen.getByRole("checkbox", { name })

describe("CheckboxListDialog (4.4.22)", () => {
  it("4.4.22 opens each box as its row says, with the row's detail and note", () => {
    render(<Host onConfirm={vi.fn()} />)
    const dialog = screen.getByRole("dialog")
    expect(within(dialog).getByText("Where is run.png shown?")).toBeTruthy()
    expect(box("Downloads")).toHaveAttribute("aria-checked", "true")
    expect(box("File link")).toHaveAttribute("aria-checked", "false")
    expect(within(dialog).getByText("File list")).toBeTruthy()
    expect(within(dialog).getByText("Now links brief.pdf; it will be replaced.")).toBeTruthy()
    // The mark a host's test finds the shared dialog by (the Files topic's 4.4.21).
    expect(dialog).toHaveAttribute("data-checkbox-list-dialog")
  })

  it("4.4.22 confirms with the ids left checked, then closes", async () => {
    const onConfirm = vi.fn()
    const onClose = vi.fn()
    render(<Host onConfirm={onConfirm} onClose={onClose} />)
    fireEvent.click(box("Downloads"))
    fireEvent.click(box("File link"))
    fireEvent.click(screen.getByRole("button", { name: "Save" }))
    await waitFor(() => expect(onClose).toHaveBeenCalledTimes(1))
    expect(onConfirm).toHaveBeenCalledTimes(1)
    expect([...(onConfirm.mock.calls[0]![0] as Set<string>)]).toEqual(["b"])
    expect(screen.queryByRole("dialog")).toBeNull()
  })

  it("4.4.22 Cancel confirms nothing and closes", () => {
    const onConfirm = vi.fn()
    const onClose = vi.fn()
    render(<Host onConfirm={onConfirm} onClose={onClose} />)
    fireEvent.click(box("File link"))
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }))
    expect(onConfirm).not.toHaveBeenCalled()
    expect(onClose).toHaveBeenCalledTimes(1)
  })

  it("4.4.22 keeps a failure inside the open dialog", async () => {
    const onClose = vi.fn()
    render(<Host onConfirm={vi.fn(async () => Promise.reject(new Error("Couldn't save the layout.")))} onClose={onClose} />)
    fireEvent.click(screen.getByRole("button", { name: "Save" }))
    expect(await screen.findByText("Couldn't save the layout.")).toBeTruthy()
    expect(screen.getByRole("dialog")).toBeTruthy()
    expect(onClose).not.toHaveBeenCalled()
  })

  it("4.4.22 holds the buttons while the confirm runs", async () => {
    let finish: () => void = () => {}
    render(<Host onConfirm={() => new Promise<void>((resolve) => (finish = resolve))} />)
    fireEvent.click(screen.getByRole("button", { name: "Save" }))
    const saving = await screen.findByRole("button", { name: "Saving…" })
    expect(saving).toBeDisabled()
    expect(screen.getByRole("button", { name: "Cancel" })).toBeDisabled()
    finish()
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull())
  })

  it("4.4.22 shows the empty message with no rows, and offers the extra action", () => {
    const onClick = vi.fn()
    render(
      <Host
        rows={[]}
        onConfirm={vi.fn()}
        emptyMessage="This page has no file list, file link or image."
        extraAction={{ label: "Add a file list", onClick }}
      />,
    )
    expect(screen.getByText("This page has no file list, file link or image.")).toBeTruthy()
    expect(screen.queryAllByRole("checkbox")).toHaveLength(0)
    fireEvent.click(screen.getByRole("button", { name: "Add a file list" }))
    expect(onClick).toHaveBeenCalledTimes(1)
  })

  it("4.4.22 a row the host adds while open opens as it says, and is confirmed", async () => {
    const onConfirm = vi.fn()
    function Adding(): React.ReactElement {
      const [rows, setRows] = React.useState<CheckboxListDialogRow[]>([])
      return (
        <Host
          rows={rows}
          onConfirm={onConfirm}
          emptyMessage="Nothing here."
          extraAction={{
            label: "Add a file list",
            onClick: () => setRows([{ id: "new", label: "New file list", checked: true }]),
          }}
        />
      )
    }
    render(<Adding />)
    fireEvent.click(screen.getByRole("button", { name: "Add a file list" }))
    expect(box("New file list")).toHaveAttribute("aria-checked", "true")
    fireEvent.click(screen.getByRole("button", { name: "Save" }))
    await waitFor(() => expect(onConfirm).toHaveBeenCalledTimes(1))
    expect([...(onConfirm.mock.calls[0]![0] as Set<string>)]).toEqual(["new"])
  })

  it("4.4.22 closing forgets the toggles: the next opening starts from the rows", () => {
    render(<Host onConfirm={vi.fn()} />)
    fireEvent.click(box("File link"))
    expect(box("File link")).toHaveAttribute("aria-checked", "true")
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }))
    fireEvent.click(screen.getByRole("button", { name: "Reopen" }))
    expect(box("File link")).toHaveAttribute("aria-checked", "false")
  })
})
