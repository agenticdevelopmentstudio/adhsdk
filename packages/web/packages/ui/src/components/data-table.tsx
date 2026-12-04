"use client"

import * as React from "react"
import { ChevronUp, ChevronDown } from "lucide-react"

import { cn } from "../lib/utils"
import { Checkbox } from "./checkbox"
import { inlineCommitHoverScopeClass } from "./inline-commit-control"
import {
  SortableItem,
  SortableSurface,
  SortableZone,
  type DragRenderState,
  type SortableDrop,
} from "./dnd"

/** What a cell's `render` is told about its row's drag — inert unless {@link DataTableProps.reorder}. */
export interface DataTableRowContext {
  /** Spread on the element that PICKS THE ROW UP (a {@link DragGrip}). Empty when reordering is off. */
  dragHandleProps: React.HTMLAttributes<HTMLElement>
  /** This row is the one being dragged right now. */
  dragging: boolean
}

/** The row context every table hands a cell when reordering is off — module scope, so it is one object. */
const NO_DRAG: DataTableRowContext = { dragHandleProps: {}, dragging: false }

/** A table is ONE ordered zone; the id is internal and never leaves this module. */
const ROWS_ZONE = "rows"

/**
 * Reordering, opted into per table.
 *
 * The table does NOT render the grip itself. A grip has to sit in a cell, and which cell is the
 * consumer's decision — the List view already has a column for moving a row (its `ReorderControl`
 * arrows), and putting the grip anywhere else would give one act two widgets in two places. So
 * the table makes each row draggable and hands the handle to the cells via
 * {@link DataTableRowContext}; the column that wants it spreads it.
 */
export interface DataTableReorder {
  /** Where the row landed, in the ordering endpoint's own vocabulary (neighbours, not an index). */
  onDrop: (drop: SortableDrop) => void
  /** The row's name for the drag announcements ("Picked up <name>"). */
  describeRow?: (id: string) => string
  /** False for a row that must not move right now (a write in flight, a row the sort forbids). */
  canDrag?: (id: string) => boolean
}

export interface DataTableColumn<T> {
  key: string
  header: React.ReactNode
  render?: (row: T, ctx: DataTableRowContext) => React.ReactNode
  sortable?: boolean
  /** A FIXED CSS grid track for this column (e.g. `"8rem"`, `"1fr"`). Omit and the column sizes
   *  itself to its widest cell (`max-content`) — see {@link DataTableProps.autoSizeColumns}. */
  width?: string
  align?: "start" | "center" | "end"
  /** Opt this column out of user resizing (a trailing actions/commit cell has nothing to widen). */
  resizable?: boolean
}
export interface DataTableProps<T> {
  columns: DataTableColumn<T>[]
  rows: T[]
  getRowId: (row: T) => string
  /** Omit BOTH selection props for an action-list table (per-row buttons/menus,
   *  no row selection): rows stop being clickable-to-select and carry no
   *  aria-selected, so in-cell controls own the interaction. */
  selectedIds?: Set<string>
  onSelectionChange?: (ids: Set<string>) => void
  /** How many rows a selectable table may hold selected. `"multiple"` (the default) wires
   *  shift-click ranges, alt-click adds and the header's Select all. `"single"` keeps the
   *  selection to the row the user acted on: a shift-click, an alt-click or a shift-arrow selects
   *  that one row, Space or its checkbox selects it (or clears it when it is the selected row), and
   *  the header has no Select all.
   *
   *  It lives HERE rather than in each caller because only the table knows which row a gesture
   *  targeted: a caller narrowing the multi-row set it is handed cannot tell a shift-click's
   *  clicked row from the anchor's neighbour, and a Select all names no row at all. */
  selectionMode?: "single" | "multiple"
  /** OPEN this row — double-click, or Enter on the focused row.
   *
   *  Selecting and opening are different acts, and without this prop a table has to pick one:
   *  either it wires `onSelectionChange` and can multi-select but never open anything, or it
   *  repurposes `onSelectionChange` as "the user clicked a row, go open it" — which works, but
   *  costs it selection entirely, so bulk actions and a details pane become unreachable. Wire
   *  both and the table behaves the way every other dense list on the platform does: click
   *  selects, double-click opens.
   *
   *  Enter is the keyboard twin, and it is not optional garnish — a double-click-only affordance
   *  is unreachable without a mouse. In a SELECTABLE table it rides the grid's own key handler.
   *
   *  A table WITHOUT selection has nothing else a click could mean, so there a SINGLE click opens
   *  the row, and each row takes focus and opens on Enter or Space. A row that looks clickable
   *  (it has the pointer cursor) and does nothing on a click is the surprise this avoids. */
  onRowActivate?: (id: string) => void
  sort?: { key: string; dir: "asc" | "desc" }
  onSortChange?: (sort: { key: string; dir: "asc" | "desc" }) => void
  emptyLabel?: string
  loading?: boolean
  ariaLabel: string
  className?: string
  /** Size every column with no explicit `width` to its WIDEST cell (`max-content`) instead of
   *  sharing the width equally (`1fr`), and let the user drag a column's trailing border to
   *  override that. Default false, so existing tables keep their equal-share layout.
   *
   *  A trailing filler track absorbs any slack, so content-sized columns sit left-packed rather than
   *  stretching; when the columns outgrow the table it scrolls horizontally (the cells keep
   *  `truncate`, so a column dragged NARROWER than its content ellipsises rather than reflowing). */
  autoSizeColumns?: boolean
  /** Persist the user's dragged column widths under this key (localStorage), so a table remembers
   *  its layout across visits. Omit to keep them for the life of the component. */
  columnWidthsKey?: string
  /** Let rows be DRAGGED into a new order. Omit for a table whose order is not the user's to set —
   *  and omit it while a sort or a filter is in force, where a dragged position would describe the
   *  view rather than the list underneath it. See {@link DataTableReorder}. */
  reorder?: DataTableReorder
  /** Show a leading checkbox column: one box per row, plus a select-all in the header.
   *
   *  Selection works without it — click, shift-click and Space have always been wired — but a
   *  table that can be multi-selected and never says so is discoverable only by guessing. The
   *  column is built HERE rather than handed in by the caller because a caller-built column's
   *  `render` receives no selection state, so it would need its own copy of `selectedIds`; two
   *  copies of one fact disagree the first time a shift-click extends a range.
   *
   *  Ignored without `onSelectionChange`: an action-list table has no selection to show. */
  showSelectionCheckboxes?: boolean
  /** Name a row for its selection checkbox ("Select …"), overriding the guess below.
   *
   *  The guess reads the row's first non-empty string field that isn't the id, which is right
   *  often enough to be worth having and wrong in a way nothing catches: a table whose id IS its
   *  descriptive field falls through to whatever comes next, and if that next field is a category
   *  — a scope, a kind, a status — every checkbox on the page ends up with the same name. Pass
   *  this wherever a row has an obvious label; `getRowId` is usually it. */
  describeRow?: (row: T) => string
  /** Break the rows into labelled groups: a header row goes in before each row whose group label
   *  differs from the row rendered above it (and before the first row).
   *
   *  The table does NOT group or sort for the caller — rows render in the order given, so the
   *  caller orders them by group. Grouping here would be a second sort the caller cannot see, and
   *  it would fight `sort`: a header per run of equal labels is the only rule that stays honest
   *  whatever order arrives, even if that means a group shown twice under two headers.
   *
   *  A header row is presentation only. It is not selectable, takes no keyboard focus, is not in
   *  the ids that selection, ⇧-ranges and arrow keys walk, and carries no `data-col`, so the
   *  column auto-sizer never measures it — a long group label must not widen the first column.
   *
   *  Wins over `reorder`: with both given, the rows render grouped and cannot be dragged. A dragged row
   *  dropped across a header has no meaning — it would land in another group by position while
   *  its label still says the old one — so the table does not offer the gesture at all. */
  groupBy?: (row: T) => string
}

const NO_SELECTION: Set<string> = new Set()

/** The dragged px widths per column key. */
type ColumnWidths = Record<string, number>

/** A column dragged narrower than this is pointless (the header label would vanish). */
const MIN_COLUMN_PX = 48

/** The synthetic checkbox column's key. Underscored so it cannot collide with a data column. */
const SELECT_COLUMN_KEY = "__select"

/** A checkbox needs a name a screen reader can tell apart from the other rows'. The row's first
 *  string-ish field is the best guess available without asking every caller for a labeller. */
function describeRowForSelection(row: unknown, id: string): string {
  if (row !== null && typeof row === "object") {
    for (const value of Object.values(row as Record<string, unknown>)) {
      if (typeof value === "string" && value.trim() !== "" && value !== id) return value
    }
  }
  return `row ${id}`
}

/** Adapt a row-shaped labeller to the id-shaped one the drag announcements want. */
function describeIdWith<T>(
  rows: T[],
  getRowId: (row: T) => string,
  describeRow: (row: T) => string,
): (id: string) => string {
  return (id) => {
    const row = rows.find((r) => getRowId(r) === id)
    return row === undefined ? id : describeRow(row)
  }
}

function readWidths(key: string | undefined): ColumnWidths {
  if (!key || typeof window === "undefined") return {}
  try {
    const raw = window.localStorage.getItem(`data-table-cols:${key}`)
    return raw ? (JSON.parse(raw) as ColumnWidths) : {}
  } catch {
    return {}
  }
}

export function DataTable<T>({
  columns, rows, getRowId, selectedIds = NO_SELECTION, onSelectionChange, selectionMode = "multiple", onRowActivate,
  sort, onSortChange, emptyLabel = "No items.", loading = false, ariaLabel, className,
  autoSizeColumns = false, columnWidthsKey, reorder: reorderProp, showSelectionCheckboxes = false,
  describeRow, groupBy,
}: DataTableProps<T>): React.ReactElement {
  // `groupBy` wins over `reorder` (see its doc comment): a grouped table simply is not a
  // reordering one, so everything below reads this and never learns grouping exists.
  const reorder = groupBy ? undefined : reorderProp
  const selectable = onSelectionChange != null
  const single = selectionMode === "single"
  const baseId = React.useId()
  const anchorRef = React.useRef<string | null>(null)
  const ids = React.useMemo(() => rows.map(getRowId), [rows, getRowId])
  const [focusedId, setFocusedId] = React.useState<string | null>(null)
  // Action-list mode's one Tab stop (a roving tabindex): the row last focused, or the first row.
  const [tabStopId, setTabStopId] = React.useState<string | null>(null)
  const rovingId = tabStopId != null && ids.includes(tabStopId) ? tabStopId : (ids[0] ?? null)

  // The synthetic leading column. `columns` below means "what the table renders", so the width
  // template, the header row, the cells and the auto-size measuring pass all pick it up without
  // any of them learning that a checkbox exists.
  //
  // Placed after `ids` (rather than immediately after `selectable`, above) because `allSelected`
  // below reads it, and `const` bindings are not hoisted — sitting any earlier is a
  // temporal-dead-zone crash the first time a selectable table renders.
  const allSelected = selectable && ids.length > 0 && ids.every((id) => selectedIds.has(id))
  const selectColumn: DataTableColumn<T> = {
    key: SELECT_COLUMN_KEY,
    width: "2.75rem",
    // Nothing to widen, and a drag handle on a 44px column is mostly a way to break it.
    resizable: false,
    // A single-select table has no "all" to select: the header cell stays empty.
    header: single ? null : (
      <Checkbox
        aria-label="Select all"
        checked={allSelected}
        // Adds and removes THE ROWS THIS TABLE IS SHOWING, leaving any other selected id alone.
        // `new Set(ids)` and `new Set()` were symmetrical and both wrong the moment the list is
        // paginated or filtered above the table: the first silently DROPPED a selection made on
        // another page while the checkbox said "select all", and the second cleared rows the user
        // could not see and had not asked about. What "all" means here is what is on screen.
        onCheckedChange={() => {
          const next = new Set(selectedIds)
          for (const id of ids) {
            if (allSelected) next.delete(id)
            else next.add(id)
          }
          onSelectionChange?.(next)
        }}
      />
    ),
    render: (row) => {
      const id = getRowId(row)
      return (
        // The stopPropagation is the whole point. The checkbox's clickable surface sits INSIDE
        // this cell, so without it the click bubbles up to the row's own onClick and calls
        // selectOne() — REPLACING the selection with this one row. Ticking three boxes would
        // leave one ticked.
        <span onClick={(e) => e.stopPropagation()} className="flex items-center">
          <Checkbox
            aria-label={`Select ${describeRow?.(row) ?? describeRowForSelection(row, id)}`}
            checked={selectedIds.has(id)}
            onCheckedChange={() => toggle(id)}
          />
        </span>
      )
    },
  }
  const renderedColumns =
    selectable && showSelectionCheckboxes ? [selectColumn, ...columns] : columns

  // The user's dragged column widths (px), seeded from storage on first render and written back on
  // every change. A column with no entry falls back to its declared `width`, else the auto size.
  const [widths, setWidths] = React.useState<ColumnWidths>(() => readWidths(columnWidthsKey))
  const [dragging, setDragging] = React.useState(false)
  const setWidth = React.useCallback(
    (key: string, px: number | null) => {
      setWidths((prev) => {
        const next = { ...prev }
        if (px == null) delete next[key]
        else next[key] = Math.max(MIN_COLUMN_PX, Math.round(px))
        if (columnWidthsKey && typeof window !== "undefined") {
          try {
            window.localStorage.setItem(`data-table-cols:${columnWidthsKey}`, JSON.stringify(next))
          } catch {
            // storage full / blocked — the widths still apply for this session
          }
        }
        return next
      })
    },
    [columnWidthsKey],
  )

  /** True when the page holds a text selection that starts inside `row`: the click ends a drag. */
  function endsTextSelection(row: HTMLElement): boolean {
    const sel = typeof window === "undefined" ? null : window.getSelection()
    return sel != null && !sel.isCollapsed && sel.anchorNode != null && row.contains(sel.anchorNode)
  }

  function rowDomId(id: string): string {
    return `${baseId}-row-${id}`
  }

  function selectOne(id: string): void {
    anchorRef.current = id
    setFocusedId(id)
    onSelectionChange?.(new Set([id]))
  }
  function toggle(id: string): void {
    // Single: a row not selected becomes the selection; the selected row clears it.
    if (single && !selectedIds.has(id)) return selectOne(id)
    const next = single ? new Set<string>([id]) : new Set(selectedIds)
    next.has(id) ? next.delete(id) : next.add(id)
    anchorRef.current = id
    setFocusedId(id)
    onSelectionChange?.(next)
  }
  function addToSelection(id: string): void {
    if (single) return selectOne(id)
    if (selectedIds.has(id)) return
    const next = new Set(selectedIds)
    next.add(id)
    anchorRef.current = id
    setFocusedId(id)
    onSelectionChange?.(next)
  }
  function range(toId: string): void {
    if (single) return selectOne(toId)
    const anchor = anchorRef.current ?? toId
    const i = ids.indexOf(anchor)
    const j = ids.indexOf(toId)
    if (i < 0 || j < 0) return selectOne(toId)
    const [lo, hi] = i <= j ? [i, j] : [j, i]
    setFocusedId(toId)
    onSelectionChange?.(new Set(ids.slice(lo, hi + 1)))
  }

  function onRowClick(e: React.MouseEvent, id: string): void {
    // A click that lands on an in-cell control still SELECTS the row (so the details pane follows
    // the row you are editing) but must not steal the control's own click — and it must never
    // SHRINK a selection, which is what makes this a guard rather than the bare `selectOne` it
    // used to be.
    //
    // The two shapes this component serves pull in opposite directions here. A details-pane list
    // selects exactly one row, and "clicking into a cell moves the pane to that row" is the whole
    // reason a control click touches the selection at all. A bulk-action table selects many, and
    // there `selectOne` is destructive: the operator ticks thirty rows, opens one row's inline
    // menu to check something, and the toolbar count quietly becomes 1 — so the Delete they press
    // next acts on one row instead of thirty. The checkbox column defends itself with a
    // stopPropagation wrapper; nothing else in a cell does, and asking every consumer to remember
    // one is a convention rather than a guarantee.
    //
    // So: a control click still moves a single selection, and leaves a multiple one alone. Neither
    // use case loses anything, and the case that loses data cannot happen.
    if (fromCellControl(e.target)) {
      if (selectedIds.size > 1) return
      selectOne(id)
      return
    }
    if (e.shiftKey) range(id)
    else if (e.altKey) addToSelection(id)
    else selectOne(id)
  }

  function move(delta: number, extend: boolean): void {
    const cur = focusedId ?? anchorRef.current ?? (selectedIds.size ? [...selectedIds][0] : null)
    const i = cur == null ? -1 : ids.indexOf(cur)
    const ni = Math.min(ids.length - 1, Math.max(0, (i < 0 ? 0 : i) + delta))
    const target = ids[ni]
    if (target == null) return
    if (extend) range(target)
    else selectOne(target)
  }

  /** An event that came from a control INSIDE a cell (an inline editor, a select, a button). The
   *  grid must keep its hands off those: its Arrow/Space handlers call preventDefault, which would
   *  swallow a space typed into an inline editor or a native select's keyboard use; and its
   *  mousedown-preventDefault would stop the control from taking focus at all. This is what lets a
   *  SELECTABLE table also be inline-editable (row selection drives a details pane while the cells
   *  stay editable) — previously the two were mutually exclusive. */
  function fromCellControl(target: EventTarget | null): boolean {
    return (
      target instanceof Element &&
      target.closest(
        // `[role='button']` is not padding: a drag handle is a SPAN carrying dnd-kit's attributes
        // (a `<button>` there would nest one role="button" inside another), and while it holds
        // focus during a keyboard drag every Arrow and Space belongs to the drag, not to the grid.
        "input, textarea, select, button, a, [role='button'], [contenteditable='true']",
      ) != null
    )
  }

  /** An event that bubbled out of a PORTAL rather than out of this element — a cell's select
   *  listbox, a menu, a dialog opened from a row. React delivers it up the COMPONENT tree, so the
   *  row and the grid hear it although it happened nowhere inside them, and `fromCellControl`
   *  cannot catch it: an option in a listbox is none of the controls it names. Unguarded, Arrow
   *  keys in a row's open visibility select also moved the grid's selection, Enter on a level
   *  opened the Edit dialog for whichever row the grid had focused, and a click on a disabled
   *  option collapsed a multi-row selection to that one row. */
  function fromPortal(e: React.SyntheticEvent): boolean {
    return !(e.target instanceof Node && e.currentTarget.contains(e.target))
  }

  function onKeyDown(e: React.KeyboardEvent): void {
    if (fromPortal(e) || fromCellControl(e.target)) return
    if (e.key === "ArrowDown") { e.preventDefault(); move(1, e.shiftKey) }
    else if (e.key === "ArrowUp") { e.preventDefault(); move(-1, e.shiftKey) }
    else if (e.key === " ") {
      const cur = focusedId ?? anchorRef.current
      if (cur != null) { e.preventDefault(); toggle(cur) }
    }
    else if (e.key === "Enter" && onRowActivate) {
      // The keyboard twin of the double-click. Claimed only when a consumer asked for activation,
      // so a table without it leaves Enter to whatever encloses the grid (a form, a dialog).
      const cur = focusedId ?? anchorRef.current
      if (cur != null) { e.preventDefault(); onRowActivate(cur) }
    }
  }

  function onGridFocus(): void {
    if (focusedId == null && ids.length > 0) {
      setFocusedId(ids[0] ?? null)
    }
  }

  function onHeader(col: DataTableColumn<T>): void {
    if (!col.sortable || !onSortChange) return
    const dir = sort && sort.key === col.key && sort.dir === "asc" ? "desc" : "asc"
    onSortChange({ key: col.key, dir })
  }

  // AUTO-SIZING, in two pre-paint passes. Every row is its OWN grid (they must be, to carry row
  // background/selection), so a `max-content` track would size each row independently — the header
  // to "Title", the body cell to its content — and the columns would not line up. So: render once
  // with `max-content` (each cell at its natural width), MEASURE the widest cell per column, then
  // lock that in as an explicit px track shared by every row. `null` means "needs measuring".
  const gridRef = React.useRef<HTMLDivElement>(null)
  const [autoWidths, setAutoWidths] = React.useState<ColumnWidths | null>(null)
  // Re-measure whenever the rows or the columns change (new content ⇒ new natural widths).
  const sig = `${ids.join("|")}::${renderedColumns.map((c) => c.key).join(",")}`
  const measuredSig = React.useRef<string | null>(null)
  // Bumped when the grid goes from not laid out (zero width) to laid out, so a measurement that
  // had to be skipped is retried. A table mounted inside a pane that is not yet displayed measures
  // every cell at 0px; locking THAT in collapsed every auto-sized column onto the first one — and an
  // EMPTY table never re-measured, because its signature (no ids) never changes. That is how the
  // settings Archived list drew "Name", "Handle" and "Archived" on top of each other.
  const [layoutTick, setLayoutTick] = React.useState(0)

  React.useEffect(() => {
    const el = gridRef.current
    if (!autoSizeColumns || !el || typeof ResizeObserver === "undefined") return
    let laidOut = el.getBoundingClientRect().width > 0
    const ro = new ResizeObserver(() => {
      const now = el.getBoundingClientRect().width > 0
      if (now && !laidOut) setLayoutTick((t) => t + 1)
      laidOut = now
    })
    ro.observe(el)
    return () => ro.disconnect()
  }, [autoSizeColumns])

  React.useLayoutEffect(() => {
    if (!autoSizeColumns) return
    if (measuredSig.current === sig) return
    // Pass 1 — drop the measured widths so the next layout renders at `max-content`.
    if (autoWidths !== null) {
      setAutoWidths(null)
      return
    }
    // Pass 2 — every cell is now at its natural width; take each column's widest.
    const el = gridRef.current
    if (!el) return
    // Not laid out (inside an undisplayed pane): every width reads 0. Leave the tracks at
    // `max-content` and let the ResizeObserver above retry once the grid has a size.
    if (el.getBoundingClientRect().width === 0) return
    const next: ColumnWidths = {}
    for (const c of renderedColumns) {
      let max = 0
      el.querySelectorAll(`[data-col="${c.key}"]`).forEach((cell) => {
        max = Math.max(max, cell.getBoundingClientRect().width)
      })
      next[c.key] = Math.ceil(max)
    }
    measuredSig.current = sig
    setAutoWidths(next)
  }, [autoSizeColumns, sig, renderedColumns, autoWidths, layoutTick])

  // The grid track for each column: a width the USER dragged wins, then the column's declared
  // `width`, then the measured natural width — falling back to `max-content` for the one measuring
  // pass, or to an equal `1fr` share when auto-sizing is off.
  //
  // In auto-size mode a trailing `minmax(0,1fr)` FILLER track (one more track than there are cells)
  // soaks up any leftover width, so content-sized columns pack to the left instead of stretching.
  // A column that declares its own `fr` track has already claimed that width, so the filler stands
  // down: beside it, the filler would take an equal share and leave it as dead space at the right
  // while that column's content truncates.
  const trackOf = (c: DataTableColumn<T>): string => {
    const dragged = widths[c.key]
    if (dragged != null) return `${dragged}px`
    if (c.width) return c.width
    if (!autoSizeColumns) return "1fr"
    const measured = autoWidths?.[c.key]
    return measured != null ? `${measured}px` : "max-content"
  }
  const tracks = renderedColumns.map(trackOf)
  const needsFiller = autoSizeColumns && !tracks.some((t) => /\dfr\b/.test(t))
  const template = tracks.join(" ") + (needsFiller ? " minmax(0,1fr)" : "")

  // Drag the trailing border of a header cell: the new width is the pointer's distance from that
  // cell's left edge. Double-click clears the override, returning the column to its content size.
  const onColumnDragStart = (e: React.PointerEvent<HTMLDivElement>, key: string) => {
    e.preventDefault()
    e.stopPropagation()
    const header = e.currentTarget.parentElement
    if (!header) return
    const left = header.getBoundingClientRect().left
    e.currentTarget.setPointerCapture(e.pointerId)
    setDragging(true)
    const onMove = (ev: PointerEvent) => setWidth(key, ev.clientX - left)
    const onUp = (ev: PointerEvent) => {
      setDragging(false)
      window.removeEventListener("pointermove", onMove)
      window.removeEventListener("pointerup", onUp)
      void ev
    }
    window.addEventListener("pointermove", onMove)
    window.addEventListener("pointerup", onUp)
  }

  // In action-list mode (no selection) the container is a plain scrolling table:
  // NO grid keyboard/focus machinery, because its Arrow/Space handlers call
  // preventDefault on events BUBBLING from in-cell controls (inputs, selects,
  // buttons) — which would swallow typing a space, changing a native <select>,
  // or Space-activating a row button. Only the selectable grid claims those keys.
  const gridProps = selectable
    ? {
        role: "grid" as const,
        tabIndex: 0,
        "aria-multiselectable": !single,
        onKeyDown,
        onFocus: onGridFocus,
        "aria-activedescendant": focusedId ? rowDomId(focusedId) : undefined,
      }
    : { role: "table" as const }

  // A table is ONE ordered zone — there is no such thing as dragging a row into another table —
  // so the zone id is a constant and the model is just the rendered ids.
  const zones = React.useMemo(() => [{ id: ROWS_ZONE, itemIds: ids }], [ids])

  /** One row. `drag` is null in a table that does not reorder, and the cells are told so. */
  const renderRow = (row: T, drag: DragRenderState | null): React.ReactElement => {
    const id = getRowId(row)
    const selected = selectable && selectedIds.has(id)
    const focused = focusedId === id
    const ctx: DataTableRowContext = drag
      ? { dragHandleProps: drag.handleProps, dragging: drag.dragging }
      : NO_DRAG
    return (
      <div key={id} id={rowDomId(id)} role="row"
        ref={drag?.setNodeRef}
        aria-selected={selectable ? selected : undefined}
        data-selected={selected || undefined}
        data-focused={focused || undefined}
        // The preventDefault keeps a row click from stealing focus into the grid — but NOT when
        // the click is on an in-cell control, which must be allowed to focus itself (an inline
        // editor you cannot click into is no editor at all).
        // A portaled popup's own mousedown is not the row's either: preventing it would stop the
        // popup's option from taking the press at all.
        onMouseDown={selectable ? (e) => { if (!fromPortal(e) && !fromCellControl(e.target)) e.preventDefault() } : undefined}
        onClick={
          selectable
            ? (e) => { if (!fromPortal(e)) onRowClick(e, id) }
            : onRowActivate
              ? (e) => {
                  if (fromPortal(e) || fromCellControl(e.target)) return
                  // The second click of a double-click is not a second open, and a click that ends
                  // a drag across the row's text is the reader copying it, not opening the row.
                  if (e.detail > 1 || endsTextSelection(e.currentTarget)) return
                  onRowActivate(id)
                }
              : undefined
        }
        // Without selection a row is the only way in, so it is reachable from the keyboard itself:
        // the list is one Tab stop, and the arrow keys (and Home/End) move between its rows.
        tabIndex={!selectable && onRowActivate ? (id === rovingId ? 0 : -1) : undefined}
        onFocus={!selectable && onRowActivate ? () => setTabStopId(id) : undefined}
        onKeyDown={
          !selectable && onRowActivate
            ? (e) => {
                if (fromPortal(e) || fromCellControl(e.target)) return
                if (e.key === "Enter" || e.key === " ") { e.preventDefault(); onRowActivate(id); return }
                const at = ids.indexOf(id)
                const next = e.key === "ArrowDown" ? ids[at + 1]
                  : e.key === "ArrowUp" ? ids[at - 1]
                  : e.key === "Home" ? ids[0]
                  : e.key === "End" ? ids[ids.length - 1]
                  : undefined
                if (next == null) return
                e.preventDefault()
                setTabStopId(next)
                document.getElementById(rowDomId(next))?.focus()
              }
            : undefined
        }
        // Same carve-out as the click: a double-click that lands on an in-cell control belongs
        // to the control (double-clicking a word in an inline editor selects it), not to the row.
        onDoubleClick={
          selectable && onRowActivate
            ? (e) => { if (!fromPortal(e) && !fromCellControl(e.target)) onRowActivate(id) }
            : undefined
        }
        className={cn(inlineCommitHoverScopeClass, "grid border-t border-apt-border text-sm text-apt-text",
          (selectable || onRowActivate) && "cursor-pointer",
          !selectable && onRowActivate && "outline-none focus-visible:bg-apt-surface-2 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-apt-gold/25",
          selected ? "bg-apt-highlight/15" : "hover:bg-apt-surface-2")}
        // The drag's transform comes LAST: while a row is being dragged its position is the
        // pointer's, not the layout's.
        style={{ gridTemplateColumns: template, ...drag?.style }}>
        {renderedColumns.map((col) => (
          // `truncate` (with min-w-0) matters even when a column sizes to its content: the moment
          // the user DRAGS it narrower than that, the cell must ellipsise rather than reflow and
          // knock every row out of alignment.
          <div key={col.key} role={selectable ? "gridcell" : "cell"} data-col={col.key} className={cn("min-w-0 truncate px-3 py-1.5", col.align === "end" && "text-right", col.align === "center" && "text-center")}>
            {col.render ? col.render(row, ctx) : String((row as Record<string, unknown>)[col.key] ?? "")}
          </div>
        ))}
      </div>
    )
  }

  /** The rows with a header row before each change of group label. The header shares the rows'
   *  grid template so the grid stays a stack of rows, and its one cell spans every track. It has
   *  no id, no handlers and no `data-col`: nothing that selects, focuses or measures can see it. */
  function renderGrouped(labelOf: (row: T) => string): React.ReactElement[] {
    const out: React.ReactElement[] = []
    let previous: string | null = null
    rows.forEach((row, index) => {
      const label = labelOf(row)
      if (label !== previous) {
        out.push(
          // Keyed by position as well as label: a caller whose order splits a group gets that
          // label twice, and two siblings must not share a key.
          <div key={`group-header-${index}-${label}`} role="row" data-group-header
            className="grid border-t border-apt-border bg-apt-surface-2"
            style={{ gridTemplateColumns: template }}>
            <div role={selectable ? "gridcell" : "cell"}
              className="min-w-0 truncate px-3 py-1.5 text-xs font-semibold text-apt-text-muted"
              style={{ gridColumn: "1 / -1" }}>
              {label}
            </div>
          </div>,
        )
        previous = label
      }
      out.push(renderRow(row, null))
    })
    return out
  }

  const body = loading ? (
    <div role="status" className="px-3 py-6 text-sm text-apt-text-muted">Loading…</div>
  ) : rows.length === 0 ? (
    <div className="px-3 py-6 text-sm text-apt-text-muted">{emptyLabel}</div>
  ) : reorder ? (
    rows.map((row) => {
      const id = getRowId(row)
      return (
        <SortableItem key={id} id={id} enabled={reorder.canDrag?.(id) ?? true}>
          {(drag) => renderRow(row, drag)}
        </SortableItem>
      )
    })
  ) : groupBy ? (
    renderGrouped(groupBy)
  ) : (
    rows.map((row) => renderRow(row, null))
  )

  // `dropRef` is the zone's droppable, and it goes on the SCROLLER rather than a wrapper around the
  // rows: a `role="grid"` may only hold rows and rowgroups, so an extra div would have to be given
  // a role to stay valid, and the zone exists to catch a drop over EMPTY space — which is exactly
  // the space the scroller has and a tight wrapper does not.
  const table = (dropRef?: (node: HTMLElement | null) => void): React.ReactElement => (
    <div {...gridProps}
      ref={(node) => { gridRef.current = node; dropRef?.(node) }}
      aria-label={ariaLabel}
      className={cn("overflow-auto rounded-lg border border-apt-border outline-none",
        selectable && "focus-visible:ring-2 focus-visible:ring-apt-gold/25", className)}>
      <div role="row" className="sticky top-0 z-10 grid bg-apt-surface-2 text-xs font-medium text-apt-text-muted"
        style={{ gridTemplateColumns: template }}>
        {renderedColumns.map((col, colIndex) => (
          <div key={col.key} role="columnheader" data-col={col.key}
            aria-sort={sort?.key === col.key ? (sort.dir === "asc" ? "ascending" : "descending") : undefined}
            className={cn("relative px-3 py-2", col.align === "end" && "text-right", col.align === "center" && "text-center")}>
            {col.sortable && onSortChange ? (
              <button type="button" onClick={() => onHeader(col)} className="inline-flex items-center gap-1 hover:text-apt-text">
                {col.header}
                {sort?.key === col.key && (sort.dir === "asc" ? <ChevronUp size={12} /> : <ChevronDown size={12} />)}
              </button>
            ) : col.header}
            {/* Resize handle on the column's TRAILING border (auto-size mode). Drag sets an explicit
                px width; double-click drops it, so the column springs back to fitting its content.
                It straddles the border, half over the next column, EXCEPT on the last column: its
                border is the grid's own edge, or a filler track's that can shrink to nothing once
                the columns fill the box, and a handle half past it made the scroller 3px wider than
                its box, so a horizontal scroll bar showed on every such list (Hub Config) whether
                or not anything was cut off. */}
            {autoSizeColumns && col.resizable !== false && (
              <div
                role="separator"
                aria-orientation="vertical"
                aria-label={`Resize column ${col.key}`}
                onPointerDown={(e) => onColumnDragStart(e, col.key)}
                onDoubleClick={() => setWidth(col.key, null)}
                className={cn("absolute top-0 right-0 z-10 h-full w-1.5 cursor-col-resize touch-none bg-transparent transition-colors hover:bg-apt-gold/40",
                  colIndex !== renderedColumns.length - 1 && "translate-x-1/2")}
              />
            )}
          </div>
        ))}
      </div>
      {body}
    </div>
  )

  if (!reorder) return table()
  return (
    <SortableSurface
      zones={zones}
      onDrop={reorder.onDrop}
      // A row has ONE name, so the drag announcements fall back to the table's own `describeRow`
      // rather than making a table that reorders AND selects say two different things about the
      // same row. `reorder.describeRow` still wins where it is given: it takes an id, so it can
      // name a row this table is not currently holding.
      describeItem={reorder.describeRow ?? (describeRow ? describeIdWith(rows, getRowId, describeRow) : undefined)}
      describeZone={() => ariaLabel}
    >
      <SortableZone id={ROWS_ZONE} itemIds={ids}>
        {({ setNodeRef }) => table(setNodeRef)}
      </SortableZone>
    </SortableSurface>
  )
}
