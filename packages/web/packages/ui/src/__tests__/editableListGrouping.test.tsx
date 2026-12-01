// @vitest-environment jsdom
//
// `EditableList`'s `groupBy`: a straight hand-off to the table's group headers.
//
// The list adds nothing of its own — the caller orders `list.rows` by group, and the table puts
// a header before each change of label — so what is under test is only that the prop arrives,
// and that leaving it out leaves the list exactly as it was.
import { describe, expect, it } from "vitest"
import { render } from "@testing-library/react"
import { useEditableList } from "../blocks/use-editable-list"
import { EditableList } from "../blocks/editable-list"
import type { EditableListColumn } from "../blocks/editable-list-types"

interface Row {
  id: string
  name: string
  team: string
}

// Already ordered by team, as a grouped list's caller is expected to order it.
const rows: Row[] = [
  { id: "a", name: "Ada", team: "Engines" },
  { id: "b", name: "Bo", team: "Engines" },
  { id: "c", name: "Cy", team: "Looms" },
]

// No `sort` on the column: a sort would reorder the rows and scatter each team under repeated
// headers, which is why a grouped list usually offers none.
const columns: EditableListColumn<Row>[] = [{ key: "name", header: "Name", value: (r) => r.name }]

function Harness({ groupBy }: { groupBy?: (row: Row) => string }) {
  const list = useEditableList<Row>({ rows, getRowId: (r) => r.id, columns })
  return (
    <EditableList<Row>
      list={list}
      ariaLabel="People"
      columnWidthsKey="editable-list-grouping-test"
      describeRow={(r) => r.name}
      groupBy={groupBy}
    />
  )
}

function headerLabels(container: HTMLElement): (string | null)[] {
  return [...container.querySelectorAll("[data-group-header]")].map((h) => h.textContent)
}

describe("EditableList groupBy", () => {
  it("passes groupBy through to the table, one header per team in row order", () => {
    const { container } = render(<Harness groupBy={(r) => r.team} />)
    expect(headerLabels(container)).toEqual(["Engines", "Looms"])
  })

  it("keeps header rows out of the selection the bar acts on", () => {
    const { container } = render(<Harness groupBy={(r) => r.team} />)
    // Data rows carry aria-selected (the list is selectable by default); headers never do.
    expect(container.querySelectorAll("[aria-selected]")).toHaveLength(rows.length)
    for (const header of container.querySelectorAll("[data-group-header]")) {
      expect(header).not.toHaveAttribute("aria-selected")
    }
  })

  it("renders no headers without groupBy", () => {
    const { container } = render(<Harness />)
    expect(headerLabels(container)).toEqual([])
  })
})
