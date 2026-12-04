/**
 * The stack's button bar (`toolbar`) sits inside the detail pane, directly under the detail's
 * title row, in every layout of both stacks (the cookbook's place-button-bar-under-title-row).
 * The breadcrumb stays above the rails; nothing is drawn above it any more.
 *
 * Before the adh-sites-ui redesign, the bar was a full-width strip above the breadcrumb. These
 * tests render a REAL HTDV and HMDV in each of their layouts and assert where the bar lands, that
 * an empty portal slot still collapses its strip, and that no strip is drawn without a bar.
 */
/// <reference types="@testing-library/jest-dom/vitest" />
import { afterEach, describe, expect, it } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"
import { HierarchicalTopicDetail, type TopicLevel } from "../blocks/hierarchical-topic-detail"
import { HierarchicalMenuDetail } from "../blocks/hierarchical-menu-detail"

const levels: TopicLevel[] = [
  {
    id: "companies",
    title: "Companies",
    items: [{ id: "acme", label: "Acme" }],
    selectedId: "acme",
    onSelect: () => {},
    onClear: () => {},
  },
]

// HMDV draws its root level as the top menu, so the detail header needs a level below it.
const menuLevels: TopicLevel[] = [
  levels[0]!,
  {
    id: "teams",
    title: "Teams",
    items: [{ id: "core", label: "Core" }],
    selectedId: "core",
    onSelect: () => {},
    onClear: () => {},
  },
]

const bar = (
  <div className="flex w-full items-center gap-2">
    <button type="button">Deactivate</button>
    <span className="flex-1" />
    <button type="button">Settings…</button>
  </div>
)

afterEach(cleanup)

/** The bar strip is the title row's next sibling, inside the detail pane's sticky header band, and the breadcrumb
 *  (when drawn) comes before both in document order — never a bar above it. */
function expectUnderTitleRow(container: HTMLElement) {
  const button = screen.getByRole("button", { name: "Settings…" })
  const strip = button.closest('[data-slot="detail-button-bar"]')
  expect(strip).not.toBeNull()
  // Exactly one strip and one copy of the bar, whatever the layout.
  expect(container.querySelectorAll('[data-slot="detail-button-bar"]')).toHaveLength(1)
  expect(screen.getAllByRole("button", { name: "Settings…" })).toHaveLength(1)

  const header = strip!.previousElementSibling
  expect(header).not.toBeNull()
  expect(header!.getAttribute("data-slot")).toBe("detail-header")
  // Both in one header band, stuck to the top of the detail pane's scroller (the pane's section),
  // below a table's sticky header (z-10).
  const band = strip!.parentElement!
  expect(band).toBe(header!.parentElement)
  expect(band.getAttribute("data-slot")).toBe("detail-header-band")
  expect(band.className).toContain("sticky")
  expect(band.className).toContain("top-0")
  expect(band.className).toContain("z-[5]")
  expect(band.parentElement!.tagName).toBe("SECTION")
  expect(band.parentElement!.className).toContain("overflow-auto")

  const crumbs = container.querySelector('nav[aria-label="Breadcrumb"]')
  if (crumbs) {
    // The breadcrumb precedes the bar: it sits above the rails, the bar inside the detail.
    expect(crumbs.compareDocumentPosition(strip!) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
    expect(crumbs.closest("section")).toBeNull()
  }
}

describe("the button bar sits under the detail's title row", () => {
  for (const [name, props] of [
    ["covered", { layoutMode: "wide", disclosureStyle: "covered" }],
    ["minimized", { layoutMode: "wide", disclosureStyle: "minimized" }],
    ["narrow", { layoutMode: "narrow" }],
  ] as const) {
    it(`HTDV ${name}`, () => {
      const { container } = render(
        <HierarchicalTopicDetail levels={levels} rootLabel="Sites" toolbar={bar} {...props}>
          <p>body</p>
        </HierarchicalTopicDetail>,
      )
      expectUnderTitleRow(container)
    })
  }

  for (const [name, props] of [
    ["cascading", { layoutMode: "wide", disclosureStyle: "cascading" }],
    ["covered", { layoutMode: "wide", disclosureStyle: "covered" }],
    ["minimized", { layoutMode: "wide", disclosureStyle: "minimized" }],
    ["narrow", { layoutMode: "narrow" }],
  ] as const) {
    it(`HMDV ${name}`, () => {
      const { container } = render(
        <HierarchicalMenuDetail levels={menuLevels} rootLabel="Sites" toolbar={bar} {...props}>
          <p>body</p>
        </HierarchicalMenuDetail>,
      )
      expectUnderTitleRow(container)
    })
  }
})

describe("in the narrow layout, while a list pane is current", () => {
  // Nothing selected: the root list is the current pane and the detail is off-screen and inert.
  const unselected = (ls: TopicLevel[]) => ls.map((l) => ({ ...l, selectedId: null }))

  /** The bar is drawn once, above the panes, outside every pane and outside anything inert, so it
   *  can be used before the detail is opened. */
  function expectAbovePanes(container: HTMLElement) {
    const strips = container.querySelectorAll('[data-slot="detail-button-bar"]')
    expect(strips).toHaveLength(1)
    const strip = strips[0]!
    expect(strip.closest("section")).toBeNull()
    expect(strip.closest("[inert]")).toBeNull()
    expect(strip.closest("[aria-hidden]")).toBeNull()
    expect(strip.closest("[data-htd-col]")).toBeNull()
    expect(screen.getAllByRole("button", { name: "Settings…" })).toHaveLength(1)
    // The detail's own header row draws no strip of its own meanwhile.
    const detail = container.querySelector("section")!
    expect(detail.querySelector('[data-slot="detail-button-bar"]')).toBeNull()
  }

  it("HTDV draws the bar above the panes", () => {
    const { container } = render(
      <HierarchicalTopicDetail levels={unselected(levels)} rootLabel="Sites" toolbar={bar} layoutMode="narrow">
        <p>body</p>
      </HierarchicalTopicDetail>,
    )
    expectAbovePanes(container)
  })

  it("HMDV draws the bar above the panes", () => {
    const { container } = render(
      <HierarchicalMenuDetail levels={unselected(menuLevels)} rootLabel="Sites" toolbar={bar} layoutMode="narrow">
        <p>body</p>
      </HierarchicalMenuDetail>,
    )
    expectAbovePanes(container)
  })
})

describe("the button bar strip", () => {
  it("is not drawn when the stack has no bar", () => {
    const { container } = render(
      <HierarchicalTopicDetail levels={levels} rootLabel="Sites" layoutMode="wide" disclosureStyle="covered">
        <p>body</p>
      </HierarchicalTopicDetail>,
    )
    expect(container.querySelector('[data-slot="detail-button-bar"]')).toBeNull()
    expect(container.querySelector('[data-slot="detail-header"]')).not.toBeNull()
  })

  it("collapses while a host's portal slot is empty", () => {
    const { container } = render(
      <HierarchicalTopicDetail
        levels={levels}
        layoutMode="wide"
        disclosureStyle="covered"
        toolbar={<div data-adh-toolbar-slot="" />}
      >
        <p>body</p>
      </HierarchicalTopicDetail>,
    )
    const strip = container.querySelector('[data-slot="detail-button-bar"]')
    expect(strip).not.toBeNull()
    // jsdom applies no Tailwind, so assert the rule that hides it: the strip's own `has-[…]` class.
    expect(strip!.className).toContain("has-[[data-adh-toolbar-slot]:empty]:hidden")
    expect(strip!.querySelector("[data-adh-toolbar-slot]")).not.toBeNull()
  })

  it("draws no breadcrumb bar of its own when the stack shows no breadcrumb", () => {
    const { container } = render(
      <HierarchicalTopicDetail
        levels={levels}
        layoutMode="wide"
        disclosureStyle="covered"
        showBreadcrumb={false}
        toolbar={bar}
      >
        <p>body</p>
      </HierarchicalTopicDetail>,
    )
    expect(container.querySelector('nav[aria-label="Breadcrumb"]')).toBeNull()
    expectUnderTitleRow(container)
  })
})
