// RecordSettingsDialog: while a save runs the section's fields are locked (disabled and inert), so
// the draft being saved is the draft on screen, and they unlock when the save ends.
import * as React from "react"
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"

import { RecordSettingsDialog } from "../blocks/record-settings-dialog"

afterEach(cleanup)

function renderDialog(busy: boolean): ReturnType<typeof render> {
  return render(
    <RecordSettingsDialog
      title="Site settings"
      sections={[{ key: "general", label: "General" }]}
      section="general"
      onSectionChange={vi.fn()}
      dirty
      busy={busy}
      onSave={vi.fn()}
      onClose={vi.fn()}
    >
      <label>
        Title
        <input defaultValue="Narratives run" />
      </label>
    </RecordSettingsDialog>,
  )
}

describe("RecordSettingsDialog", () => {
  it("locks the section's fields while it saves, and unlocks them after", () => {
    const view = renderDialog(true)
    const title = screen.getByLabelText("Title")
    expect(title).toBeDisabled()
    expect(title.closest("[inert]")).not.toBeNull()
    expect(screen.getByRole("button", { name: "Saving…" })).toBeDisabled()

    view.rerender(
      <RecordSettingsDialog
        title="Site settings"
        sections={[{ key: "general", label: "General" }]}
        section="general"
        onSectionChange={vi.fn()}
        dirty
        busy={false}
        onSave={vi.fn()}
        onClose={vi.fn()}
      >
        <label>
          Title
          <input defaultValue="Narratives run" />
        </label>
      </RecordSettingsDialog>,
    )
    expect(screen.getByLabelText("Title")).toBeEnabled()
    expect(screen.getByLabelText("Title").closest("[inert]")).toBeNull()
  })
})
