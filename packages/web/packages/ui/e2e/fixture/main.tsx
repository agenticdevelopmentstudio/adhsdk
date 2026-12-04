/**
 * The host the button-bar spec opens: a REAL HTDV or HMDV with a toolbar holding Save, filling the
 * viewport, with a detail long enough to scroll. The query picks the stack, its wide disclosure
 * style and whether anything is selected; the layout is left on `auto`, so the viewport width
 * decides wide or narrow exactly as it does on a hub page.
 *
 *   ?stack=htdv|hmdv&style=covered|minimized|cascading&selected=1|0
 *
 * Save counts its clicks into `output[name="saved"]`, so the spec can prove a click reached it.
 */
import { StrictMode, useState } from "react"
import { createRoot } from "react-dom/client"
import { HierarchicalTopicDetail, type TopicLevel } from "../../src/blocks/hierarchical-topic-detail"
import { HierarchicalMenuDetail } from "../../src/blocks/hierarchical-menu-detail"
import "./fixture.css"

const query = new URLSearchParams(window.location.search)
const stack = query.get("stack") === "hmdv" ? "hmdv" : "htdv"
const style = (query.get("style") ?? "covered") as "covered" | "minimized" | "cascading"
const selected = query.get("selected") !== "0"

function level(id: string, title: string, items: string[]): TopicLevel {
  return {
    id,
    title,
    items: items.map((label) => ({ id: label.toLowerCase(), label })),
    selectedId: selected ? items[0]!.toLowerCase() : null,
    onSelect: () => {},
    onClear: () => {},
  }
}

// HMDV draws its root level as the top menu, so its detail needs a level below it.
const levels: TopicLevel[] =
  stack === "hmdv"
    ? [level("companies", "Companies", ["Acme", "Globex"]), level("teams", "Teams", ["Core", "Platform"])]
    : [level("sites", "Sites", ["Docs", "Status", "Changelog"])]

function Host() {
  const [saved, setSaved] = useState(0)
  const toolbar = (
    <div className="flex w-full items-center gap-2">
      <button type="button">Deactivate</button>
      <span className="flex-1" />
      <button type="button" onClick={() => setSaved((n) => n + 1)}>
        Save
      </button>
    </div>
  )
  const body = (
    <div data-testid="long-body">
      {Array.from({ length: 80 }, (_, i) => (
        <p key={i}>Paragraph {i + 1} of a detail long enough to scroll its pane.</p>
      ))}
    </div>
  )
  return (
    <div className="flex h-dvh flex-col">
      <output name="saved">{saved}</output>
      {stack === "hmdv" ? (
        <HierarchicalMenuDetail levels={levels} rootLabel="Sites" toolbar={toolbar} disclosureStyle={style}>
          {body}
        </HierarchicalMenuDetail>
      ) : (
        <HierarchicalTopicDetail
          levels={levels}
          rootLabel="Sites"
          toolbar={toolbar}
          disclosureStyle={style === "cascading" ? "covered" : style}
        >
          {body}
        </HierarchicalTopicDetail>
      )}
    </div>
  )
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <Host />
  </StrictMode>,
)
