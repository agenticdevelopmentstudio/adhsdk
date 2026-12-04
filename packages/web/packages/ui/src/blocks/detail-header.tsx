"use client"

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  type Dispatch,
  type ReactNode,
  type SetStateAction,
} from "react"
import { createPortal } from "react-dom"
import { CircleHelp, Code2 } from "lucide-react"

import { Button } from "../components/button"
import { quietControlClass } from "../lib/quiet-control"
import { cn } from "../lib/utils"
import type { DetailStripTitle } from "./detail-title"

/** Why the header's API button is grey: the one sentence every disabled instance carries. */
export const NO_API_ENDPOINT = "This view has no API endpoint"

/** Why a header's "?" is grey: the view has no help written for it. */
export const NO_HELP = "No help for this view"

/**
 * The header's API button when there is nothing to open: the same outline "API" button the
 * api-explorer draws, disabled, with a tooltip saying why. The enabled one belongs to whoever
 * knows the endpoint and portals in through {@link DetailHeaderPortal}.
 */
export function DisabledApiButton({ reason = NO_API_ENDPOINT }: { reason?: string }) {
  return (
    // A disabled <button> swallows pointer events, so the tooltip lives on a wrapper.
    <span title={reason} className="inline-flex">
      <Button type="button" variant="outline" size="xs" disabled aria-label={`API — ${reason}`}>
        <Code2 size={14} aria-hidden />
        API
      </Button>
    </span>
  )
}

/**
 * The "?" a details header draws when its view has no help — present and disabled, so every
 * header keeps the same [API][?] shape on its right and says why there is nothing to open.
 */
export function DisabledHelpButton({
  reason = NO_HELP,
  triggerClassName,
}: {
  reason?: string
  triggerClassName?: string
}) {
  return (
    <span title={reason} className="inline-flex">
      <button
        type="button"
        disabled
        aria-label={`About this section — ${reason}`}
        className={cn(quietControlClass, "cursor-not-allowed opacity-40 hover:text-apt-text-muted", triggerClassName)}
      >
        <CircleHelp size={16} />
      </button>
    </span>
  )
}

/** Which of the detail header's two controls a pane is claiming. */
export type DetailHeaderKind = "api" | "help"

/**
 * The detail header's two portal slots and who holds each. Every details view's header carries
 * the view's API button and, on the far right, its "?" help; the pane that knows the endpoint and
 * the help text is several components below the stack that draws the header, so it CLAIMS a slot
 * and portals its control in (see {@link DetailHeaderPortal}).
 *
 * Keyed by claimant, and the LAST claimant of a kind wins — the same rule as the detail title: a
 * claimant's unmount withdraws only its own claim, so a closing pane never strips the header out
 * from under the pane now open. With no claimant the header draws the fallback: a disabled API
 * button (this view has no endpoint) and the stack's own help, else a disabled "?".
 */
export interface DetailHeaderHost {
  apiSlot: HTMLElement | null
  helpSlot: HTMLElement | null
  apiOwner: string | null
  helpOwner: string | null
  claim: (id: string, kind: DetailHeaderKind, claimed: boolean) => void
}

interface DetailHeaderState {
  host: DetailHeaderHost
  setApiSlot: (el: HTMLDivElement | null) => void
  setHelpSlot: (el: HTMLDivElement | null) => void
  fallbackHelp: ReactNode
  actions: ReactNode
}

const DetailHeaderContext = createContext<DetailHeaderState | null>(null)

/**
 * The stack's button bar, as {@link DetailButtonBar} needs it. A context of its own, apart from
 * {@link DetailHeaderContext}: callers pass the bar as a fresh JSX element on every render, and in
 * the header's context that made every API/help claimant re-render with its parent. Here the value
 * changes only when the stack gains or loses a bar (or, before the persistent host exists, with
 * the seed), and only the strip reads it.
 */
interface DetailBarState {
  /** The stack passed a bar. */
  hasBar: boolean
  /** The bar as ordinary children of the strip, only until the persistent host exists (the server
   *  render and the hydrating one); null after. */
  seed: ReactNode
  /** Registers the strip the bar's host belongs in (the one strip on screen). */
  setSlot: Dispatch<SetStateAction<HTMLDivElement | null>>
}

const DetailBarContext = createContext<DetailBarState | null>(null)

/**
 * The header a stack owns for its detail. Both stacks (HTDV and HMDV) mount one around everything
 * they draw, so EVERY details header — the hub shell's, a feature site's, a dialog's, a console's —
 * carries the same [API][?] pair, and a pane inside claims the nearest stack's slots. The slots are
 * STATE, not refs: a ref lands during commit without a re-render, so the provider would publish
 * `null` on the mount that matters and every claimant would stay invisible.
 */
export function DetailHeaderProvider({
  fallbackHelp,
  actions,
  bar,
  children,
}: {
  /** The stack's own help, in the "?" slot while no pane claims it. */
  fallbackHelp?: ReactNode
  /** Controls about the whole view, drawn just left of the [API][?] pair on every header row the
   *  stack draws (the REST API help's Download OpenAPI JSON). Not a claimable slot: the stack that
   *  owns the view owns these, so no pane below can displace them. */
  actions?: ReactNode
  /** The view's button bar (the stack's `toolbar`), drawn by {@link DetailHeaderRow} as a strip
   *  directly under the title row, inside the detail pane. A portal slot passed here must carry
   *  `data-adh-toolbar-slot`, so the strip collapses while nothing has portalled into it.
   *
   *  It is rendered ONCE, here, into a persistent host element that the strip on screen holds, so
   *  a layout flip (wide <-> narrow, covered <-> minimized) moves the bar's DOM instead of
   *  remounting it — the same rule as the stacks' persistent detail host. A host's portal slot
   *  stays the same node, so the features portalled into it keep their state and focus. */
  bar?: ReactNode
  children: ReactNode
}) {
  const [apiSlot, setApiSlot] = useState<HTMLDivElement | null>(null)
  const [helpSlot, setHelpSlot] = useState<HTMLDivElement | null>(null)
  const [claims, setClaims] = useState<Readonly<Record<DetailHeaderKind, readonly string[]>>>({
    api: [],
    help: [],
  })
  const claim = useCallback((id: string, kind: DetailHeaderKind, claimed: boolean) => {
    setClaims((prev) => {
      const had = prev[kind].includes(id)
      if (had === claimed) return prev
      const ids = claimed ? [...prev[kind], id] : prev[kind].filter((x) => x !== id)
      return { ...prev, [kind]: ids }
    })
  }, [])
  const apiOwner = claims.api.at(-1) ?? null
  const helpOwner = claims.help.at(-1) ?? null
  const host = useMemo<DetailHeaderHost>(
    () => ({ apiSlot, helpSlot, apiOwner, helpOwner, claim }),
    [apiSlot, helpSlot, apiOwner, helpOwner, claim],
  )
  const state = useMemo(
    () => ({ host, setApiSlot, setHelpSlot, fallbackHelp, actions }),
    [host, fallbackHelp, actions],
  )

  // THE BAR'S PERSISTENT HOST. Created in a layout effect, not during render, for the reason the
  // stacks' detail host is (hierarchical-topic-detail.tsx, `detailHost`): a portal rendered while
  // hydrating must find matching markup in its container, and a container made during render has
  // none. Until it exists the strip renders the bar as ordinary children (`seed`), so the server
  // HTML carries it. The ref keeps one element through StrictMode's double-invoke.
  const hasBar = bar !== undefined && bar !== null && bar !== false
  const barHostRef = useRef<HTMLDivElement | null>(null)
  const [barHost, setBarHost] = useState<HTMLDivElement | null>(null)
  useLayoutEffect(() => {
    if (!barHostRef.current) {
      const el = document.createElement("div")
      el.className = "contents"
      el.setAttribute("data-adh-detail-bar-host", "")
      barHostRef.current = el
    }
    setBarHost(barHostRef.current)
  }, [])
  // Keep the host inside whichever strip is on screen. Moving a node that holds focus drops the
  // focus to <body>, so the focused control is focused again after the move.
  const [barSlot, setBarSlot] = useState<HTMLDivElement | null>(null)
  useLayoutEffect(() => {
    if (!barHost || !barSlot || barHost.parentNode === barSlot) return
    const focused = document.activeElement
    const refocus = focused instanceof HTMLElement && barHost.contains(focused) ? focused : null
    barSlot.appendChild(barHost)
    if (refocus && document.activeElement !== refocus) refocus.focus({ preventScroll: true })
  }, [barHost, barSlot])
  const seed = hasBar && !barHost ? bar : null
  const barState = useMemo<DetailBarState>(() => ({ hasBar, seed, setSlot: setBarSlot }), [hasBar, seed])

  return (
    <DetailHeaderContext.Provider value={state}>
      <DetailBarContext.Provider value={barState}>
        {children}
        {barHost && hasBar ? createPortal(bar, barHost) : null}
      </DetailBarContext.Provider>
    </DetailHeaderContext.Provider>
  )
}

/** The nearest stack's detail header, or null outside any stack. */
export function useDetailHeader(): DetailHeaderHost | null {
  return useContext(DetailHeaderContext)?.host ?? null
}

/** Whether a stack's detail header is mounted above — false on a bare page, where a view's header
 *  controls render inline instead. */
export function useHasDetailHeader(): boolean {
  return useContext(DetailHeaderContext) !== null
}

/**
 * Put `children` (one of the detail header's controls) in the nearest stack's detail header, in
 * the slot for `kind`. It claims that slot and portals in while it holds the claim — nothing at all
 * while a later claimant holds it, so one header never shows two API buttons. Outside any stack it
 * renders `children` inline, where it was declared.
 */
export function DetailHeaderPortal({ kind, children }: { kind: DetailHeaderKind; children: ReactNode }) {
  const header = useDetailHeader()
  const claim = header?.claim
  const id = useId()
  useEffect(() => {
    if (!claim) return
    claim(id, kind, true)
    return () => claim(id, kind, false)
  }, [claim, id, kind])
  if (!header) return <>{children}</>
  const owner = kind === "api" ? header.apiOwner : header.helpOwner
  const slot = kind === "api" ? header.apiSlot : header.helpSlot
  return owner === id && slot ? createPortal(children, slot) : null
}

/** The header's right-hand group: the stack's own `actions` (if any), the API slot, then the help
 *  slot on the far right — the pair always drawn, each holding its fallback until a pane claims it. */
function DetailHeaderSlots() {
  const state = useContext(DetailHeaderContext)
  if (!state) {
    return (
      <>
        <DisabledApiButton />
        <DisabledHelpButton />
      </>
    )
  }
  const { host, setApiSlot, setHelpSlot, fallbackHelp, actions } = state
  return (
    <>
      {/* Its own box, not a bare sibling: a host's server-rendered node arrives here as a child of
          a client component, and React flagged it as a keyless list child beside the two slots. */}
      {actions !== undefined && actions !== null && actions !== false && (
        <div data-adh-detail-actions="" className="flex items-center gap-1">
          {actions}
        </div>
      )}
      <div data-adh-detail-api-slot="" ref={setApiSlot} className="flex items-center">
        {host.apiOwner === null && <DisabledApiButton />}
      </div>
      <div data-adh-detail-help-slot="" ref={setHelpSlot} className="flex items-center">
        {host.helpOwner === null && (fallbackHelp ?? <DisabledHelpButton />)}
      </div>
    </>
  )
}

/**
 * The view's button bar, directly under the detail's title row (the cookbook's
 * place-button-bar-under-title-row). Drawn only when the stack passed one. The strip is a flex
 * row with no justification of its own, so its content places itself.
 *
 * AN EMPTY PORTAL SLOT COLLAPSES THE WHOLE STRIP. A host that publishes a slot for feature bars
 * (`RailHostRegistry.toolbarSlot`) mounts the slot node unconditionally, because there is nothing
 * to portal into until it is in the DOM and nothing tells the host whether any feature will use
 * it. So the bar is always truthy there, and without this every feature that portals nothing
 * would gain a blank bordered bar. Matched on `data-adh-toolbar-slot` rather than on `:empty`
 * alone, so a caller passing real content that happens to render nothing this frame is untouched.
 *
 * It is sticky with the title row: {@link DetailHeaderRow} wraps both in one band stuck to the top
 * of the detail pane's scroller, so a long form's Save/Cancel never scrolls away. The band's
 * z-index sits below a table's own sticky header.
 *
 * Exported for the NARROW layouts only: there the detail pane is off-screen and inert while a list
 * pane is current, so the stack draws this strip above its panes until the detail is on top, and
 * tells the detail's {@link DetailHeaderRow} not to (`showBar={false}`). Exactly one strip is drawn
 * at a time; the bar's persistent host moves to it.
 */
export function DetailButtonBar() {
  const barState = useContext(DetailBarContext)
  const setSlot = barState?.setSlot
  // Registers this strip as the bar host's home, and withdraws only its own registration, so a
  // strip unmounting in the commit another mounts never clears the newcomer.
  const slotRef = useCallback(
    (el: HTMLDivElement | null) => {
      if (!setSlot || !el) return
      setSlot(el)
      return () => setSlot((cur) => (cur === el ? null : cur))
    },
    [setSlot],
  )
  if (!barState?.hasBar) return null
  return (
    <div
      ref={slotRef}
      data-slot="detail-button-bar"
      className="flex min-h-[var(--adh-chrome-bar-height,2.75rem)] shrink-0 items-center gap-2 border-b border-apt-border bg-apt-bg px-4 py-1 has-[[data-adh-toolbar-slot]:empty]:hidden"
    >
      {/* The bar itself lives in the provider's persistent host, which the provider moves in here;
          `seed` is the bar as plain children only until that host exists. */}
      {barState.seed}
    </div>
  )
}

/**
 * The detail pane's top strip — the ONE header row of a details view, level with the rails'
 * titled headers. Left to right: the stack's own control for the detail (a cover toggle or Back)
 * and its other controls, the detail's title, then the view's API button and its "?" help on the far right. The pair is
 * always there: a pane portals its own in (see {@link DetailHeaderPortal}), and what nothing has
 * claimed is drawn disabled.
 *
 * When the stack has a button bar, it follows directly under this row in the same pane (see
 * {@link DetailButtonBar}): the row returns both in one sticky band at the top of the detail's
 * scroller (`data-slot="detail-header-band"`).
 */
export function DetailHeaderRow({
  lead,
  leadCell = false,
  tools,
  title,
  showBar = true,
}: {
  /** The stack's control for the detail: a cover toggle or a Back button. */
  lead?: ReactNode
  /** Seat `lead` in a fixed square cell, so a cover toggle lines up with the rails' toggles. */
  leadCell?: boolean
  /** The stack's other controls for the detail, beside `lead` (the `<<< | >>>` cover-all). */
  tools?: ReactNode
  /** Names what the detail is showing: the stack's strip title (detail-title.tsx `detailStripTitle`), whose
   *  cell is a pane's hoisted title or the stack's own. */
  title?: DetailStripTitle
  /** Draw the stack's button bar under this row. False only where the stack draws the bar
   *  elsewhere for now (a narrow stack while a list pane is current; see {@link DetailButtonBar}). */
  showBar?: boolean
}) {
  const hasLead = lead !== undefined && lead !== null && lead !== false
  return (
    // THE HEADER BAND: the title row and the bar under it, stuck to the top of the detail pane's
    // scroller, so an editor's Save/Cancel stays in reach at the bottom of a long form. Its z-index
    // (5) is below a table's sticky header (DataTable's z-10), and both rows are opaque, so content
    // scrolls under the band, never through it. `data-slot="detail-header-band"` is also what the
    // HMDV cascade measures to keep its child lists below the bar.
    <div data-slot="detail-header-band" className="sticky top-0 z-[5] flex shrink-0 flex-col">
    <div
      data-slot="detail-header"
      className={cn(
        "flex min-h-[2.15rem] shrink-0 items-center gap-2 border-b border-apt-border bg-apt-nav",
        leadCell && hasLead ? "pr-2" : "px-2",
      )}
    >
      {hasLead &&
        (leadCell ? <div className="flex w-8 shrink-0 items-center justify-center">{lead}</div> : lead)}
      {tools}
      {/* The cell is always mounted when given — it holds the slot a pane's title portals into. */}
      {title ? title.cell : <span className="min-w-0 flex-1" />}
      <div className="flex shrink-0 items-center gap-1">
        <DetailHeaderSlots />
      </div>
    </div>
    {showBar && <DetailButtonBar />}
    </div>
  )
}
