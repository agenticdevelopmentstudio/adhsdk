"use client";

// A site's Data topic, at `[<slug>, "data"]`: "Data (<name>)" over the topic's button bar (Open
// Site), then one full-pane action list and the footer under it. The list has a row for each
// element on the page that holds content (`siteContentRows`), named by its catalog name and its
// id, with Edit; a row for each data key no element reads, with View and Clear…; and a row for
// each log stream, with View. A log is appended to, never edited, so its row has no Edit.
//
// Edit opens the element's content props, each with the field its shape calls for
// (`SiteValueEditor`). Save writes each prop where its value lives: a prop bound to a data key
// puts that key's whole value (the bound sub-path set inside the value held now), which the live
// page shows with no layout save; a prop with no key is set in the layout, which is saved as the
// Settings save does (`withSiteStarters`, then `update`). A value that does not parse or does not
// fit its element is refused in the field, and Save waits for it.
//
// Read through the manager's routes, cached under the site's data and logs keys, which a write
// refreshes. Clear is only for an active site, after a confirm, and so is a Save that writes a
// data key (the backend refuses data writes on a site that is not active); log streams have no
// Clear (the backend has no route for it). Managers only; a member at this path sees the page.

import { useState } from "react";
import { Eye, Pencil, X } from "lucide-react";
import { useQuery } from "@tanstack/react-query";
import { isNotFound, useTenantId } from "@adh-sdk/data";
import { useToolkitQueryClient } from "@adh-sdk/data/query";
import {
  adhSitesKeys,
  fetchSiteData,
  fetchSiteLogLines,
  fetchSiteLogStreams,
  useAdhSiteMutations,
  useManagedSite,
  type AdhManagedSite,
  type AdhSiteDataDocument,
  type AdhSiteLogStream,
  type AdhSiteTarget,
} from "@adh-sdk/data/adh-sites";
import { siteDocumentOf, type SiteDocument } from "@adh-sdk/site-renderer";
import { ButtonBar, TableSkeleton } from "@adh-sdk/ui/blocks";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import {
  Dialog,
  DialogBody,
  DialogContent,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@adh-sdk/ui/components/dialog";
import { DialogActions } from "@adh-sdk/ui/components/dialog-actions";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { formatBytes } from "@adh-sdk/ui/lib/quantities";
import { siteDisplayName } from "./site-badges";
import { OpenSiteButton } from "./OpenSiteButton";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import {
  siteContentRows,
  siteContentValue,
  siteContentWrites,
  unreadSiteDataKeys,
  type SiteContentRow,
} from "./site-data-edit";
import { FULL_PANE_BODY, FULL_PANE_TABLE, PaneFoot, PaneReadError, WithTitle } from "./site-pane-parts";
import { agoText } from "./site-time";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { SiteValueEditor } from "./SiteValueEditor";
import { MissingSite } from "./SiteViewPane";
import { useSitesContext } from "./sites-scope";

export interface SiteDataPaneProps {
  slug: string;
}

/** Why Clear is off on a site that is not active: the backend refuses data writes there. */
const CLEAR_NEEDS_ACTIVE = "Activate the site to clear its data";

/** Why Save is off on a site that is not active when the edit writes a data key: the same refusal. */
const SAVE_NEEDS_ACTIVE = "Activate the site to change its data";
const SAVE_UNWRITABLE = "This value's place in the data can't be written: it steps into a list past its end or by a name, or into a single value.";

/** One row of the Data list: an element that holds content, a data key no element reads, or a log. */
type DataRow =
  | { id: string; kind: "element"; content: SiteContentRow }
  | { id: string; kind: "data"; doc: AdhSiteDataDocument }
  | { id: string; kind: "log"; stream: AdhSiteLogStream };

/** A row's name, as its buttons and the View dialog say it. */
function rowName(row: DataRow): string {
  switch (row.kind) {
    case "element":
      return `${row.content.name} (${row.content.id})`;
    case "data":
      return row.doc.key;
    default:
      return `log: ${row.stream.stream}`;
  }
}

/** A data value as text, pretty-printed. Drawn in a `<pre>` as text, never as HTML. */
function valueText(value: unknown): string {
  if (value === undefined) return "";
  try {
    return JSON.stringify(value, null, 2) ?? String(value);
  } catch {
    return String(value);
  }
}

/** "1 entry" / "7 entries". */
function rowCount(n: number): string {
  return n === 1 ? "1 entry" : `${n} entries`;
}

/** A site's Data topic. */
export function SiteDataPane({ slug }: SiteDataPaneProps) {
  const { ecosystemId } = useSitesContext();
  // The frame draws from the list's row until the site's own read lands; the data is its own read.
  const query = useManagedSite(ecosystemId, slug, { frameFromList: true });
  const site = query.data;
  const missing = query.isError && isNotFound(query.error);
  if (missing) {
    return (
      <SiteTopicFrame title={siteTopicTitle("Data", slug)}>
        <MissingSite />
      </SiteTopicFrame>
    );
  }
  if (!site) {
    return (
      <SiteTopicFrame title={siteTopicTitle("Data", slug)}>
        {query.isError ? (
          <PaneReadError
            title="Couldn't load this site"
            error={query.error.message}
            onRetry={() => void query.refetch()}
          />
        ) : (
          <TableSkeleton label="Loading data" className="m-6" />
        )}
      </SiteTopicFrame>
    );
  }
  return <SiteDataTopic site={site} />;
}

/** The Data topic of a site that has loaded. */
function SiteDataTopic({ site }: { site: AdhManagedSite }) {
  const { ecosystemId, now, siteHandle } = useSitesContext();
  const siteUrl = siteAddressUrl(usePageOrigin(), site, siteHandle);
  const tenant = useTenantId();
  const client = useToolkitQueryClient();
  const target: AdhSiteTarget = { kind: "manager", ecosystemId, slug: site.slug };
  const logsKey = adhSitesKeys.logs(tenant, ecosystemId, site.slug);

  // The same data entry the live page's feed reads and writes, and the hover warms.
  const data = useQuery(
    { queryKey: adhSitesKeys.data(tenant, ecosystemId, site.slug), queryFn: () => fetchSiteData(target) },
    client,
  );
  const logs = useQuery({ queryKey: logsKey, queryFn: () => fetchSiteLogStreams(target) }, client);

  const { clearData } = useAdhSiteMutations(ecosystemId);
  const [viewing, setViewing] = useState<DataRow | null>(null);
  const [editing, setEditing] = useState<SiteContentRow | null>(null);
  const [confirm, setConfirm] = useState<string | null>(null);

  const viewingStream = viewing?.kind === "log" ? viewing.stream.stream : null;
  const lines = useQuery(
    {
      queryKey: [...logsKey, viewingStream],
      queryFn: () => fetchSiteLogLines(target, viewingStream ?? ""),
      enabled: viewingStream !== null,
    },
    client,
  );

  const active = site.state === "active";
  // The frame can still be the list's row, which carries no document (it comes only on the
  // site's own read): until then the page's elements are unknown, so every key is listed as one.
  const document = siteDocumentOf(site.document);
  const documents = data.data?.documents ?? [];
  const values = data.data?.data ?? {};
  const streams = logs.data ?? [];
  const unread = new Set(unreadSiteDataKeys(document, documents.map((doc) => doc.key)));
  const rows: DataRow[] = [
    ...(document ? siteContentRows(document) : []).map(
      (content): DataRow => ({ id: `element:${content.id}`, kind: "element", content }),
    ),
    ...documents
      .filter((doc) => unread.has(doc.key))
      .map((doc): DataRow => ({ id: `data:${doc.key}`, kind: "data", doc })),
    ...streams.map((stream): DataRow => ({ id: `log:${stream.stream}`, kind: "log", stream })),
  ];
  const totalBytes = documents.reduce((sum, doc) => sum + doc.bytes, 0);
  const updatedOf = (row: DataRow): string | null => {
    if (row.kind === "data") return row.doc.updatedAt;
    if (row.kind === "log") return row.stream.updatedAt;
    const [only, ...more] = row.content.keys;
    if (only === undefined || more.length > 0) return null;
    return documents.find((doc) => doc.key === only)?.updatedAt ?? null;
  };

  const columns: DataTableColumn<DataRow>[] = [
    {
      key: "name",
      header: "Name",
      width: "minmax(10rem, 2fr)",
      render: (row) =>
        row.kind === "element" ? (
          <span className="flex min-w-0 items-baseline gap-2">
            <span className="text-apt-text">{row.content.name}</span>
            <code className="truncate font-mono text-xs text-apt-text-muted">{row.content.id}</code>
          </span>
        ) : (
          <code className="font-mono text-xs text-apt-text">{rowName(row)}</code>
        ),
    },
    {
      key: "source",
      header: "Details",
      render: (row) => (
        <span className="text-apt-text-muted">
          {row.kind === "element"
            ? row.content.keys.length > 0
              ? row.content.keys.join(", ")
              : "Page layout"
            : row.kind === "data"
              ? `${row.doc.format}, ${formatBytes(row.doc.bytes)}`
              : `${row.stream.lastSeq} ${row.stream.lastSeq === 1 ? "line" : "lines"}`}
        </span>
      ),
    },
    {
      key: "updated",
      header: "Last updated",
      render: (row) => <span className="text-apt-text-muted">{agoText(updatedOf(row), now)}</span>,
    },
    {
      key: "actions",
      header: <span className="sr-only">Actions</span>,
      align: "end",
      resizable: false,
      render: (row) => (
        <span className="flex items-center justify-end gap-1.5">
          {row.kind === "element" ? (
            <Button
              variant="outline"
              size="xs"
              aria-label={`Edit ${rowName(row)}`}
              onClick={() => setEditing(row.content)}
            >
              <Pencil data-icon="inline-start" aria-hidden />
              Edit
            </Button>
          ) : (
            <Button variant="outline" size="xs" aria-label={`View ${rowName(row)}`} onClick={() => setViewing(row)}>
              <Eye data-icon="inline-start" aria-hidden />
              View
            </Button>
          )}
          {row.kind === "data" ? (
            <WithTitle title={active ? undefined : CLEAR_NEEDS_ACTIVE}>
              <Button
                variant="destructive"
                size="xs"
                aria-label={`Clear ${row.doc.key}…`}
                disabled={!active}
                onClick={() => {
                  clearData.reset();
                  setConfirm(row.doc.key);
                }}
              >
                <X data-icon="inline-start" aria-hidden />
                Clear…
              </Button>
            </WithTitle>
          ) : null}
        </span>
      ),
    },
  ];

  const bar = (
    <ButtonBar ariaLabel="Data actions">
      <OpenSiteButton url={siteUrl} />
    </ButtonBar>
  );

  const pending = data.isPending || logs.isPending;
  const failed = data.isError || logs.isError;

  return (
    <SiteTopicFrame
      title={siteTopicTitle("Data", siteDisplayName(site))}
      bar={bar}
      bodyClassName={FULL_PANE_BODY}
    >
      {pending ? (
        <TableSkeleton label="Loading data" className="m-6" />
      ) : failed ? (
        <PaneReadError
          title="Couldn't load this site's data"
          error={data.error?.message ?? logs.error?.message}
          onRetry={() => {
            void data.refetch();
            void logs.refetch();
          }}
        />
      ) : rows.length === 0 ? (
        <EmptyState className="m-6" title="No data yet" description="Nothing has been pushed to this site." />
      ) : (
        <>
          <DataTable<DataRow>
            ariaLabel="Data"
            className={FULL_PANE_TABLE}
            columns={columns}
            rows={rows}
            getRowId={(row) => row.id}
            describeRow={rowName}
            autoSizeColumns
          />
          <PaneFoot parts={[rowCount(rows.length), formatBytes(totalBytes)]} />
        </>
      )}

      <Dialog open={viewing !== null} onOpenChange={(open) => !open && setViewing(null)}>
        <DialogContent className="sm:max-w-2xl">
          <DialogHeader>
            <DialogTitle className="font-mono">{viewing ? rowName(viewing) : ""}</DialogTitle>
          </DialogHeader>
          {viewing?.kind === "log" ? <ErrorText error={lines.error?.message} className="text-xs" /> : null}
          <pre className="max-h-[60vh] overflow-auto rounded-lg bg-apt-surface-2 p-3 font-mono text-xs whitespace-pre-wrap break-words text-apt-text">
            {viewing?.kind === "data"
              ? valueText(values[viewing.doc.key])
              : viewing?.kind === "log"
                ? lines.isPending
                  ? "Loading…"
                  : (lines.data ?? []).length === 0
                    ? "No lines yet."
                    : (lines.data ?? []).map((line) => line.text).join("\n")
                : ""}
          </pre>
        </DialogContent>
      </Dialog>

      {editing !== null && document !== null ? (
        <EditContentDialog
          key={editing.id}
          slug={site.slug}
          ecosystemId={ecosystemId}
          document={document}
          active={active}
          row={editing}
          values={values}
          formats={Object.fromEntries(documents.map((doc) => [doc.key, doc.format]))}
          onClose={() => setEditing(null)}
        />
      ) : null}

      <AlertModal
        open={confirm !== null}
        destructive
        title={confirm ? `Clear ${confirm}?` : "Clear data?"}
        description={
          <>
            Removes this data key from the site. The page shows it as empty until data is pushed again.
            <DialogErrorText error={clearData.error?.message} />
          </>
        }
        confirmLabel="Clear"
        cancelLabel="Cancel"
        busy={clearData.isPending}
        onConfirm={() => {
          if (confirm === null) return;
          clearData.mutate({ slug: site.slug, key: confirm }, { onSuccess: () => setConfirm(null) });
        }}
        onCancel={() => {
          setConfirm(null);
          clearData.reset();
        }}
      />
    </SiteTopicFrame>
  );
}

/** Same value, by its JSON: a field back where it started is no change. */
function sameValue(a: unknown, b: unknown): boolean {
  return JSON.stringify(a) === JSON.stringify(b);
}

/**
 * Edit for one element: a field per content prop, Save held while nothing changed or any field is
 * refused. Save puts each changed data key, then saves the layout when a layout prop changed. On a
 * site that is not active the backend refuses data writes, so Save is held, with the reason,
 * whenever the edit would put a data key; an edit to the layout alone still saves.
 */
function EditContentDialog({
  slug,
  ecosystemId,
  document,
  active,
  row,
  values,
  formats,
  onClose,
}: {
  slug: string;
  ecosystemId: string;
  document: SiteDocument;
  active: boolean;
  row: SiteContentRow;
  values: Readonly<Record<string, unknown>>;
  formats: Readonly<Record<string, string>>;
  onClose: () => void;
}) {
  const { putData, update } = useAdhSiteMutations(ecosystemId);
  // The values the fields start from, fixed when the dialog opens.
  const [initial] = useState(
    () => new Map(row.props.map((prop) => [prop.name, siteContentValue(prop, values)] as const)),
  );
  const [changes, setChanges] = useState<Map<string, unknown>>(() => new Map());
  const [faults, setFaults] = useState<Map<string, string>>(() => new Map());
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | undefined>(undefined);

  const change = (name: string, value: unknown, fault: string | null) => {
    setChanges((old) => {
      const next = new Map(old);
      if (fault === null && sameValue(value, initial.get(name))) next.delete(name);
      else next.set(name, value);
      return next;
    });
    setFaults((old) => {
      const next = new Map(old);
      if (fault === null) next.delete(name);
      else next.set(name, fault);
      return next;
    });
  };

  const writes = siteContentWrites(document, row, changes, values, formats);
  const needsActive = !active && writes.puts.length > 0;
  const unwritable = writes.unwritable.length > 0;

  const save = async () => {
    setSaving(true);
    setError(undefined);
    try {
      for (const put of writes.puts) await putData.mutateAsync({ slug, ...put });
      if (writes.document) await update.mutateAsync({ slug, patch: { document: writes.document } });
      onClose();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Couldn't save.");
    } finally {
      setSaving(false);
    }
  };

  return (
    <Dialog open onOpenChange={(open) => !open && !saving && onClose()}>
      <DialogContent className="sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>{`Edit ${row.name} (${row.id})`}</DialogTitle>
        </DialogHeader>
        <DialogBody className="flex flex-col gap-4">
          {row.props.map((prop) => (
            <SiteValueEditor
              key={prop.name}
              elementName={row.name}
              prop={prop}
              initial={initial.get(prop.name)}
              onChange={(value, fault) => change(prop.name, value, fault)}
            />
          ))}
          {needsActive ? <p className="text-sm text-apt-text-muted">{SAVE_NEEDS_ACTIVE}</p> : null}
          {unwritable ? <p className="text-sm text-apt-text-muted">{SAVE_UNWRITABLE}</p> : null}
          <DialogErrorText error={error} />
        </DialogBody>
        <DialogFooter>
          <DialogActions
            cancelLabel="Cancel"
            onCancel={onClose}
            confirmLabel="Save"
            onConfirm={() => void save()}
            busy={saving}
            confirmDisabled={changes.size === 0 || faults.size > 0 || needsActive || unwritable}
            focusOnMount={false}
          />
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
