// MultiStepDialog: while the create (or a step's check) runs the step's fields are locked
// (disabled and inert), so what is sent is what is on screen.
import * as React from "react"
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"

import { MultiStepDialog } from "../blocks/multi-step-dialog"

afterEach(cleanup)

function Wizard({ busy }: { busy: boolean }): React.ReactElement {
  return (
    <MultiStepDialog
      title="New site"
      steps={["Basics", "Access"]}
      current={1}
      description="Who can see the site."
      onBack={vi.fn()}
      action={{ label: busy ? "Creating…" : "Create site", onClick: vi.fn() }}
      busy={busy}
      dirty
      onClose={vi.fn()}
    >
      <label>
        Slug
        <input defaultValue="narratives-run" />
      </label>
    </MultiStepDialog>
  )
}

describe("MultiStepDialog", () => {
  it("locks the step's fields while busy, and unlocks them after", () => {
    const view = render(<Wizard busy />)
    expect(screen.getByLabelText("Slug")).toBeDisabled()
    expect(screen.getByLabelText("Slug").closest("[inert]")).not.toBeNull()
    expect(screen.getByRole("button", { name: "Back" })).toBeDisabled()
    expect(screen.getByRole("button", { name: "Creating…" })).toBeDisabled()

    view.rerender(<Wizard busy={false} />)
    expect(screen.getByLabelText("Slug")).toBeEnabled()
    expect(screen.getByLabelText("Slug").closest("[inert]")).toBeNull()
  })
})
