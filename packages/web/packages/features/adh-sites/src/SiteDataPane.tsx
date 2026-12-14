"use client";

// A site's Data topic, at `[<slug>, "data"]`: "Data (<name>)" over the topic's button bar (View,
// Copy push command and Clear…, acting on the selected row), then one full-pane table of the
// site's data keys and log streams and the footer under it. The push command is the page's own
// for the part that reads the row, so a key or stream the page does not read has none. Read
// through the manager's routes, cached under the site's data and logs keys, which a clear
// refreshes. Log streams have no Clear: the backend has no route for it. Managers only; a member
// at this path sees the page.

import { useState } from "react";
import { Copy, Eye, X } from "lucide-react";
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
import { ButtonBar, TableSkeleton } from "@adh-sdk/ui/blocks";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@adh-sdk/ui/components/dialog";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { useClipboard } from "@adh-sdk/ui/hooks/useClipboard";
import { formatBytes } from "@adh-sdk/ui/lib/quantities";
import { siteDisplayName } from "./site-badges";
import { OpenSiteButton } from "./OpenSiteButton";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { siteDocumentOf } from "@adh-sdk/site-renderer";
import { sitePartCommands, type SitePart } from "./site-push-commands";
import {
  FULL_PANE_BODY,
  FULL_PANE_TABLE,
  PaneFoot,
  PaneReadError,
  WithTitle,
} from "./site-pane-parts";
import { agoText } from "./site-time";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { MissingSite } from "./SiteViewPane";
import { useSitesContext } from "./sites-scope";

export interface SiteDataPaneProps {
  slug: string;
}

/** Why Clear is off on a site that is not active: the backend refuses data writes there. */
const CLEAR_NEEDS_ACTIVE = "Activate the site to clear its data";

/** Why Clear is off on a log stream: the backend has no route that clears one. */
const CLEAR_NOT_FOR_LOGS = "A log stream can't be cleared";

/** Why Copy push command is off on a row the page does not read: it has no part to push. */
const NOT_ON_PAGE_KEY = "The page does not read this key";
const NOT_ON_PAGE_LOG = "The page does not show this log";

/** One row of the Data table: a data key or a log stream. */
type DataRow =
  | { id: string; kind: "data"; doc: AdhSiteDataDocument }
  | { id: string; kind: "log"; stream: AdhSiteLogStream };

/** A row's Key cell, and the View dialog's title: the key, or `log: <stream>`. */
function rowName(row: DataRow): string {
  return row.kind === "data" ? row.doc.key : `log: ${row.stream.stream}`;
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

/** "1 key and log" / "7 keys and logs". */
function rowCount(n: number): string {
  return n === 1 ? "1 key and log" : `${n} keys and logs`;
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
  const { copy } = useClipboard();
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [viewing, setViewing] = useState<DataRow | null>(null);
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
  const documents = data.data?.documents ?? [];
  const streams = logs.data ?? [];
  const rows: DataRow[] = [
    ...documents.map((doc): DataRow => ({ id: `data:${doc.key}`, kind: "data", doc })),
    ...streams.map((stream): DataRow => ({ id: `log:${stream.stream}`, kind: "log", stream })),
  ];
  const totalBytes = documents.reduce((sum, doc) => sum + doc.bytes, 0);
  const current = rows.find((row) => selected.has(row.id)) ?? null;

  const columns: DataTableColumn<DataRow>[] = [
    {
      key: "key",
      header: "Key",
      width: "minmax(8rem, 2fr)",
      render: (row) => <code className="font-mono text-xs text-apt-text">{rowName(row)}</code>,
    },
    {
      key: "type",
      header: "Type",
      render: (row) => (
        <span className="text-apt-text-muted">
          {row.kind === "data"
            ? row.doc.format
            : `${row.stream.lastSeq} ${row.stream.lastSeq === 1 ? "line" : "lines"}`}
        </span>
      ),
    },
    {
      key: "size",
      header: "Size",
      align: "end",
      render: (row) => (
        <span className="text-apt-text-muted tabular-nums">
          {row.kind === "data" ? formatBytes(row.doc.bytes) : "—"}
        </span>
      ),
    },
    {
      key: "updated",
      header: "Last updated",
      render: (row) => (
        <span className="text-apt-text-muted">
          {agoText(row.kind === "data" ? row.doc.updatedAt : row.stream.updatedAt, now)}
        </span>
      ),
    },
  ];

  // The frame can still be the list's row, which carries no document (it comes only on the
  // site's own read): until then the page's parts are unknown, not none, so Copy push command is
  // off with no "not on the page" title.
  const pageKnown = site.document !== undefined;
  const document = siteDocumentOf(site.document);
  const parts: SitePart[] = document ? sitePartCommands({ ecosystemId, slug: site.slug, document }) : [];
  const partOf = (row: DataRow): SitePart | null => parts.find((part) => part.ref === row.id) ?? null;
  const currentPart = current ? partOf(current) : null;
  const copyTitle =
    current && !currentPart && pageKnown ? (current.kind === "data" ? NOT_ON_PAGE_KEY : NOT_ON_PAGE_LOG) : undefined;

  const clearTitle = !current
    ? undefined
    : current.kind === "log"
      ? CLEAR_NOT_FOR_LOGS
      : !active
        ? CLEAR_NEEDS_ACTIVE
        : undefined;

  const bar = (
    <ButtonBar ariaLabel="Data actions">
      <Button variant="outline" size="sm" disabled={!current} onClick={() => setViewing(current)}>
        <Eye data-icon="inline-start" aria-hidden />
        View
      </Button>
      <WithTitle title={copyTitle}>
        <Button
          variant="outline"
          size="sm"
          disabled={!currentPart}
          onClick={() => {
            if (currentPart) void copy(currentPart.commands);
          }}
        >
          <Copy data-icon="inline-start" aria-hidden />
          Copy push command
        </Button>
      </WithTitle>
      <OpenSiteButton url={siteUrl} />
      <div className="flex-1" />
      <WithTitle title={clearTitle}>
        <Button
          variant="destructive"
          size="sm"
          disabled={!current || current.kind === "log" || !active}
          onClick={() => {
            if (current?.kind !== "data") return;
            clearData.reset();
            setConfirm(current.doc.key);
          }}
        >
          <X data-icon="inline-start" aria-hidden />
          Clear…
        </Button>
      </WithTitle>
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
            selectedIds={selected}
            onSelectionChange={setSelected}
            selectionMode="single"
            onRowActivate={(id) => setViewing(rows.find((row) => row.id === id) ?? null)}
            showSelectionCheckboxes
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
            {viewing === null
              ? ""
              : viewing.kind === "data"
                ? valueText(data.data?.data[viewing.doc.key])
                : lines.isPending
                  ? "Loading…"
                  : (lines.data ?? []).length === 0
                    ? "No lines yet."
                    : (lines.data ?? []).map((line) => line.text).join("\n")}
          </pre>
        </DialogContent>
      </Dialog>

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
          clearData.mutate(
            { slug: site.slug, key: confirm },
            {
              onSuccess: () => {
                setConfirm(null);
                setSelected(new Set());
              },
            },
          );
        }}
        onCancel={() => {
          setConfirm(null);
          clearData.reset();
        }}
      />
    </SiteTopicFrame>
  );
}
