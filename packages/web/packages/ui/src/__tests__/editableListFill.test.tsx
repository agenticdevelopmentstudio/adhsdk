// @vitest-environment jsdom
//
// `EditableList`'s `fill`: the list takes the height its container leaves, so the table runs to
// the bottom of the pane and scrolls inside it, instead of stopping at a fixed fraction of the
// window. jsdom lays nothing out, so what is pinned is the class contract that makes it so.
import { afterEach, describe, expect, it } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"
import { useEditableList } from "../blocks/use-editable-list"
import { EditableList } from "../blocks/editable-list"
import type { EditableListColumn } from "../blocks/editable-list-types"

afterEach(cleanup)

interface Row {
  id: string
  name: string
}

const rows: Row[] = [{ id: "a", name: "Ada" }]
const columns: EditableListColumn<Row>[] = [{ key: "name", header: "Name", value: (r) => r.name }]

function Harness({ fill }: { fill?: boolean }) {
  const list = useEditableList<Row>({ rows, getRowId: (r) => r.id, columns })
  return (
    <EditableList<Row>
      list={list}
      ariaLabel="People"
      columnWidthsKey="editable-list-fill-test"
      describeRow={(r) => r.name}
      fill={fill}
      className="root-marker"
    />
  )
}

const table = () => screen.getByLabelText("People", { selector: "[aria-label='People']:not([role='toolbar'])" })

describe("EditableList fill", () => {
  it("grows the list and its table into the space left, with no height cap", () => {
    const { container } = render(<Harness fill />)
    const root = container.querySelector(".root-marker") as HTMLElement
    expect(root.className).toContain("flex-1")
    expect(root.className).toContain("min-h-0")
    expect(table().className).toContain("flex-1")
    expect(table().className).not.toContain("max-h-[60vh]")
  })

  it("keeps the default height cap without fill", () => {
    const { container } = render(<Harness />)
    const root = container.querySelector(".root-marker") as HTMLElement
    expect(root.className).not.toContain("flex-1")
    expect(table().className).toContain("max-h-[60vh]")
  })
})
