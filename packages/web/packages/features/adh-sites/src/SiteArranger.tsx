"use client";

// The arranger: build a site's page from the catalog's elements. One controlled component, used by
// the new-site wizard's Arrange step and by the layout view. It takes a document and hands back a
// changed one through `onChange`; every edit is a pure function in `site-document-edit.ts`, and a
// refused edit (which returns the same document) is never reported.
//
// Three columns, stacked below `md`: the palette (a chip per element, grouped as the catalog groups
// them), the page (the element tree as rows, reordered by drag or by Move up and Move down), and the
// settings of the selected element. With `fill`, the arranger takes its owner's height and each
// column scrolls inside itself (the wizard's Arrange, where the dialog body must not scroll).

import { useMemo, useState, type DragEvent, type ReactElement, type ReactNode } from "react";
import { Activity, ChartNoAxesColumn, Image as ImageIcon, PanelsTopLeft, Square, Type, X } from "lucide-react";
import type { LucideIcon } from "lucide-react";
import { catalogElement, elementName, siteCatalog } from "@adh-sdk/site-renderer";
import type { SiteCatalogElement, SiteDocument, SiteElement } from "@adh-sdk/site-renderer";
import { Button } from "@adh-sdk/ui/components/button";
import { DragGrip, SortableItem, SortableSurface, SortableZone, type SortableDrop } from "@adh-sdk/ui/components/dnd";
import { ReorderControl } from "@adh-sdk/ui/components/reorder-control";
import { cn } from "@adh-sdk/ui/lib/utils";

import {
  addSiteElement,
  canAddSiteElement,
  moveSiteElement,
  removeSiteElement,
  setSiteElementProp,
  shiftSiteElement,
  siteElementDataKey,
  siteElementRows,
  type SiteElementRow,
} from "./site-document-edit";
import { SitePropEditor } from "./SitePropEditor";

export interface SiteArrangerProps {
  /** The document being arranged. The arranger never changes it; it hands a new one to `onChange`. */
  document: SiteDocument;
  /** Called with the changed document after every accepted edit. */
  onChange: (document: SiteDocument) => void;
  /** The template's sample data, quoted in the Data key hints. */
  sampleData?: unknown;
  /**
   * Read-only while the owner is busy with the document (checking it, saving it): every edit path
   * (palette, drag, move, remove, settings) is off, so an edit cannot land after the document was
   * captured and be lost. Selecting a row still works.
   */
  disabled?: boolean;
  /**
   * Take the owner's height (a flex column) and scroll each column inside itself, from `md` up, so
   * a long page scrolls in the Page column and the owner never scrolls. Off, the arranger is as
   * tall as its content.
   */
  fill?: boolean;
  className?: string;
}

const RULES = siteCatalog.rules;

/** With `fill`: a column as tall as the row it sits in, laid out as a heading over a body. */
const FILL_COLUMN = "md:flex md:min-h-0 md:flex-col";
/** With `fill`: the part of a column that scrolls inside it. */
const FILL_SCROLL = "md:min-h-0 md:flex-1 md:overflow-y-auto";

const GROUPS: readonly { group: SiteCatalogElement["group"]; label: string; Icon: LucideIcon }[] = [
  { group: "text", label: "Text", Icon: Type },
  { group: "media", label: "Media", Icon: ImageIcon },
  { group: "data", label: "Data", Icon: ChartNoAxesColumn },
  { group: "status", label: "Status", Icon: Activity },
  { group: "layout", label: "Layout", Icon: PanelsTopLeft },
];

/** The `dataTransfer` type a palette chip carries: the element type. */
const CHIP_DRAG_TYPE = "application/x-adh-site-element";

/** The sortable zone of the top level, and of each container (`zone:<id>`). */
const ROOT_ZONE = "zone:root";
function zoneOf(parentId: string | null): string {
  return parentId === null ? ROOT_ZONE : `zone:${parentId}`;
}
function parentOfZone(zoneId: string): string | null {
  return zoneId === ROOT_ZONE ? null : zoneId.slice("zone:".length);
}

/** Where a palette chip adds its element, or why it cannot. */
type ChipTarget = { parentId: string | null } | { refused: string };

/** The selected container when it accepts the type, else the end of the page. */
function chipTarget(doc: SiteDocument, type: string, selectedId: string | null): ChipTarget {
  if (selectedId !== null && doc.elements[selectedId]?.children && canAddSiteElement(doc, type, selectedId)) {
    return { parentId: selectedId };
  }
  if (canAddSiteElement(doc, type, null)) return { parentId: null };
  if (Object.keys(doc.elements).length >= RULES.maxElements) {
    return { refused: `The page already holds ${RULES.maxElements} elements, the most it can.` };
  }
  if (doc.root.length >= RULES.maxRoot) {
    return { refused: `The top of the page already holds ${RULES.maxRoot} elements, the most it can.` };
  }
  return { refused: "This element cannot be added here." };
}

/** What a title or subtitle with no text draws instead: the site's own title or description. */
const SITE_HEADING_HINTS: Readonly<Record<string, string>> = {
  title: "(site title)",
  subtitle: "(site description)",
};

/**
 * A row's one-line preview: its `text`, `title` or `label` prop, when that is a literal. A title
 * or subtitle with no text at all (not even a binding) previews as the site heading it draws.
 */
function previewOf(element: SiteElement): string | null {
  for (const name of ["text", "title", "label"]) {
    const value = element.props[name];
    if (typeof value === "string" && value.trim() !== "") return value;
  }
  const text = element.props.text;
  const textless = text === undefined || text === null || (typeof text === "string" && text.trim() === "");
  if (textless && Object.hasOwn(SITE_HEADING_HINTS, element.type)) return SITE_HEADING_HINTS[element.type] ?? null;
  return null;
}

function nameOf(type: string): string {
  return elementName(type) ?? type;
}

export function SiteArranger({
  document,
  onChange,
  sampleData,
  disabled = false,
  fill = false,
  className,
}: SiteArrangerProps): ReactElement {
  const [picked, setPicked] = useState<string | null>(null);
  const [dropActive, setDropActive] = useState(false);
  const selectedId = picked !== null && Object.hasOwn(document.elements, picked) ? picked : null;

  const rows = useMemo(() => siteElementRows(document), [document]);
  const rowsByParent = useMemo(() => {
    const map = new Map<string | null, SiteElementRow[]>();
    for (const row of rows) map.set(row.parentId, [...(map.get(row.parentId) ?? []), row]);
    return map;
  }, [rows]);
  const zones = useMemo(() => {
    const list = [{ id: ROOT_ZONE, itemIds: (rowsByParent.get(null) ?? []).map((row) => row.id) }];
    for (const row of rows) {
      if (document.elements[row.id]?.children) {
        list.push({ id: zoneOf(row.id), itemIds: (rowsByParent.get(row.id) ?? []).map((child) => child.id) });
      }
    }
    return list;
  }, [document, rows, rowsByParent]);

  const apply = (next: SiteDocument): boolean => {
    if (disabled || next === document) return false;
    onChange(next);
    return true;
  };

  const add = (type: string, parentId: string | null) => {
    const { document: next, id } = addSiteElement(document, type, parentId);
    if (apply(next) && id !== null) setPicked(id);
  };

  const remove = (id: string) => {
    const next = removeSiteElement(document, id);
    // The selection goes with the element, and with anything inside it.
    if (apply(next) && selectedId !== null && !Object.hasOwn(next.elements, selectedId)) setPicked(null);
  };

  const onDrop = (drop: SortableDrop) => {
    const toParentId = parentOfZone(drop.toZoneId);
    const list = (rowsByParent.get(toParentId) ?? []).map((row) => row.id).filter((id) => id !== drop.itemId);
    const index = drop.afterId === null ? 0 : list.indexOf(drop.afterId) + 1;
    apply(moveSiteElement(document, drop.itemId, toParentId, index));
  };

  const onChipDrop = (event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    setDropActive(false);
    const type = event.dataTransfer.getData(CHIP_DRAG_TYPE);
    if (type) add(type, null);
  };

  const elementCount = Object.keys(document.elements).length;
  const nearLimit = elementCount >= RULES.maxElements * 0.9;
  const countText = nearLimit
    ? `${elementCount} of ${RULES.maxElements} elements`
    : `${elementCount} ${elementCount === 1 ? "element" : "elements"}`;

  const renderZone = (parentId: string | null): ReactNode => {
    const children = rowsByParent.get(parentId) ?? [];
    return (
      <SortableZone key={zoneOf(parentId)} id={zoneOf(parentId)} itemIds={children.map((row) => row.id)}>
        {({ setNodeRef, isOver }) => (
          <div
            ref={setNodeRef}
            className={cn("flex flex-col gap-1", isOver && parentId !== null && "rounded-md bg-apt-surface-2")}
          >
            {children.map((row) => renderRow(row))}
            {parentId !== null && children.length === 0 && (
              <p
                className="rounded-md border border-dashed border-apt-border px-2 py-1.5 text-[11px] text-apt-text-dim"
                style={{ marginLeft: `${(rowDepth(parentId) + 1) * 20}px` }}
              >
                Empty. Drag an element here, or select it and click one in the palette.
              </p>
            )}
          </div>
        )}
      </SortableZone>
    );
  };

  const rowDepth = (id: string): number => rows.find((row) => row.id === id)?.depth ?? 0;

  const renderRow = (row: SiteElementRow): ReactNode => {
    const element = document.elements[row.id];
    if (!element) return null;
    const name = nameOf(row.type);
    const preview = previewOf(element);
    const dataKey = siteElementDataKey(element);
    const selected = row.id === selectedId;
    return (
      <SortableItem key={row.id} id={row.id} enabled={!disabled}>
        {({ setNodeRef, style, handleProps }) => (
          <div ref={setNodeRef} style={style} className="flex flex-col gap-1">
            <div
              data-row={row.id}
              onClick={() => setPicked(row.id)}
              style={{ marginLeft: `${row.depth * 20}px` }}
              className={cn(
                "flex min-w-0 items-center gap-2 rounded-lg border bg-apt-bg px-2 py-1 text-sm",
                selected ? "border-apt-gold bg-apt-surface-2" : "border-apt-border hover:bg-apt-surface",
              )}
            >
              <DragGrip subject={name} {...handleProps} />
              <button
                type="button"
                aria-pressed={selected}
                onClick={() => setPicked(row.id)}
                className="flex min-w-0 flex-1 items-baseline gap-2 text-left outline-none focus-visible:underline"
              >
                <span className="shrink-0 font-medium text-apt-text">{name}</span>
                {preview !== null && <span className="min-w-0 truncate text-xs text-apt-text-muted">{preview}</span>}
              </button>
              {dataKey !== null && (
                <span className="shrink-0 rounded bg-apt-surface-2 px-1.5 py-0.5 font-mono text-[11px] text-apt-text-muted">
                  {dataKey}
                </span>
              )}
              <ReorderControl
                subject={name}
                canMoveUp={row.index > 0}
                canMoveDown={row.index < row.siblings - 1}
                onMoveUp={() => apply(shiftSiteElement(document, row.id, -1))}
                onMoveDown={() => apply(shiftSiteElement(document, row.id, 1))}
              />
              <Button
                type="button"
                variant="ghost"
                size="icon-sm"
                aria-label={`Remove ${name}`}
                title="Remove"
                className="text-apt-text-muted"
                onClick={(event) => {
                  event.stopPropagation();
                  remove(row.id);
                }}
              >
                <X aria-hidden />
              </Button>
            </div>
            {element.children && renderZone(row.id)}
          </div>
        )}
      </SortableItem>
    );
  };

  const selected = selectedId !== null ? document.elements[selectedId] : undefined;

  // A fieldset, so `disabled` turns off every button and input inside it in one place.
  return (
    <fieldset
      disabled={disabled}
      aria-busy={disabled || undefined}
      className={cn(
        "m-0 grid min-w-0 gap-3 border-0 p-0 md:grid-cols-[minmax(0,13rem)_minmax(0,1fr)_minmax(0,17rem)]",
        fill && "md:min-h-0 md:flex-1 md:grid-rows-[minmax(0,1fr)]",
        disabled && "opacity-60",
        className,
      )}
    >
      <section aria-label="Elements" className={cn("rounded-xl border border-apt-border bg-apt-bg", fill && FILL_COLUMN)}>
        <ColumnHeading icon={<Square className="size-3.5" aria-hidden />}>Elements</ColumnHeading>
        <div className={cn("flex flex-col gap-2 px-3 pt-1 pb-3", fill && FILL_SCROLL)}>
          {GROUPS.map(({ group, label, Icon }) => {
            const elements = siteCatalog.elements.filter((element) => element.group === group);
            if (elements.length === 0) return null;
            return (
              <div key={group} className="flex flex-col gap-1.5">
                <h4 className="text-[11px] font-semibold tracking-wide text-apt-text-dim uppercase">{label}</h4>
                <div className="flex flex-wrap gap-1">
                  {elements.map((element) => {
                    const target = chipTarget(document, element.type, selectedId);
                    const refused = "refused" in target ? target.refused : null;
                    const into = "parentId" in target && target.parentId !== null ? target.parentId : null;
                    return (
                      <button
                        key={element.type}
                        type="button"
                        disabled={refused !== null}
                        draggable={refused === null && !disabled}
                        title={
                          refused ??
                          (into !== null
                            ? `${element.description} Adds into the selected ${nameOf(document.elements[into]?.type ?? "")}.`
                            : element.description)
                        }
                        onClick={() => {
                          if ("parentId" in target) add(element.type, target.parentId);
                        }}
                        onDragStart={(event) => {
                          event.dataTransfer.setData(CHIP_DRAG_TYPE, element.type);
                          event.dataTransfer.setData("text/plain", element.name);
                          event.dataTransfer.effectAllowed = "copy";
                        }}
                        className={cn(
                          "inline-flex items-center gap-1 rounded-md border border-apt-border bg-apt-surface px-1.5 py-0.5 text-xs text-apt-text",
                          "hover:border-apt-gold disabled:cursor-not-allowed disabled:opacity-50",
                          "focus-visible:ring-2 focus-visible:ring-apt-gold/25 focus-visible:outline-none",
                        )}
                      >
                        <Icon className="size-3 text-apt-text-muted" aria-hidden />
                        {element.name}
                      </button>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      </section>

      <section aria-label="Page" className={cn("min-w-0 rounded-xl border border-apt-border bg-apt-bg", fill && FILL_COLUMN)}>
        <ColumnHeading
          icon={<PanelsTopLeft className="size-3.5" aria-hidden />}
          aside={<span className="text-xs font-normal text-apt-text-dim">{countText} · drag to reorder</span>}
        >
          Page
        </ColumnHeading>
        <div data-slot="site-arranger-page" className={cn("flex flex-col gap-1 px-3 pt-1 pb-3", fill && FILL_SCROLL)}>
          <SortableSurface
            zones={zones}
            onDrop={onDrop}
            describeItem={(id) => nameOf(document.elements[id]?.type ?? id)}
            describeZone={(zoneId) => {
              const parentId = parentOfZone(zoneId);
              return parentId === null ? "the page" : nameOf(document.elements[parentId]?.type ?? parentId);
            }}
            renderOverlay={(id) => (
              <div className="rounded-lg border border-apt-gold bg-apt-surface-2 px-2 py-1 text-sm font-medium text-apt-text shadow-sm">
                {nameOf(document.elements[id]?.type ?? id)}
              </div>
            )}
          >
            {renderZone(null)}
          </SortableSurface>
          <div
            onDragOver={(event) => {
              if (disabled || !event.dataTransfer.types.includes(CHIP_DRAG_TYPE)) return;
              event.preventDefault();
              event.dataTransfer.dropEffect = "copy";
              setDropActive(true);
            }}
            onDragLeave={() => setDropActive(false)}
            onDrop={onChipDrop}
            className={cn(
              "rounded-lg border border-dashed px-3 py-3 text-center text-xs text-apt-text-dim",
              dropActive ? "border-apt-gold bg-apt-surface-2" : "border-apt-border",
            )}
          >
            Drag an element here, or click one in the palette to add it at the end
          </div>
        </div>
      </section>

      <section
        aria-label="Settings"
        className={cn("min-w-0 rounded-xl border border-apt-border bg-apt-bg", fill && FILL_COLUMN, fill && FILL_SCROLL)}
      >
        {selectedId !== null && selected ? (
          <SitePropEditor
            key={selectedId}
            element={selected}
            catalogElement={catalogElement(selected.type)}
            sampleData={sampleData}
            onChange={(name, value) => apply(setSiteElementProp(document, selectedId, name, value))}
            onRemove={() => remove(selectedId)}
          />
        ) : (
          <p className="px-3 py-6 text-center text-xs text-apt-text-muted">Select an element to edit its settings.</p>
        )}
      </section>
    </fieldset>
  );
}

function ColumnHeading({ icon, aside, children }: { icon: ReactNode; aside?: ReactNode; children: ReactNode }) {
  return (
    <div className="flex items-center gap-2 px-3 py-2 text-sm font-semibold text-apt-text">
      <span className="text-apt-text-muted">{icon}</span>
      <h3>{children}</h3>
      {aside && <span className="ml-auto">{aside}</span>}
    </div>
  );
}
