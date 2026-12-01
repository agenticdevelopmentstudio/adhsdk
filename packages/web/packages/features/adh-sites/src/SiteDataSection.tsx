"use client";

// The settings page's Data card: what has been pushed to a site (each data key, its format, size
// and age, with View and Clear) and its log streams (name, last line number, age). Read through
// the manager's routes, cached under the site's own query key so every Sites write refreshes it.
// Log streams have no Clear: the backend has no route for it.

import { useState } from "react";
import { Eye, X } from "lucide-react";
import { useQuery } from "@tanstack/react-query";
import { useTenantId } from "@adh-sdk/data";
import { useToolkitQueryClient } from "@adh-sdk/data/query";
import {
  adhSitesKeys,
  fetchSiteData,
  fetchSiteLogStreams,
  useAdhSiteMutations,
  type AdhManagedSite,
  type AdhSiteDataDocument,
  type AdhSiteLogStream,
  type AdhSiteTarget,
} from "@adh-sdk/data/adh-sites";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@adh-sdk/ui/components/dialog";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { formatBytes } from "@adh-sdk/ui/lib/quantities";
import { agoText } from "./site-time";
import { useSitesContext } from "./sites-scope";

export interface SiteDataSectionProps {
  site: AdhManagedSite;
}

/** Why Clear is off on a site that is not active: the backend refuses data writes there. */
const CLEAR_NEEDS_ACTIVE = "Activate the site to clear its data";

/** A data value as text, pretty-printed. Drawn in a `<pre>` as text, never as HTML. */
function valueText(value: unknown): string {
  if (value === undefined) return "";
  try {
    return JSON.stringify(value, null, 2) ?? String(value);
  } catch {
    return String(value);
  }
}

/** The Data card: the site's data keys and its log streams. */
export function SiteDataSection({ site }: SiteDataSectionProps) {
  const { ecosystemId, now } = useSitesContext();
  const tenant = useTenantId();
  const client = useToolkitQueryClient();
  const target: AdhSiteTarget = { kind: "manager", ecosystemId, slug: site.slug };
  const siteKey = adhSitesKeys.site(tenant, ecosystemId, site.slug);

  const data = useQuery(
    { queryKey: [...siteKey, "data"], queryFn: () => fetchSiteData(target) },
    client,
  );
  const logs = useQuery(
    { queryKey: [...siteKey, "logs"], queryFn: () => fetchSiteLogStreams(target) },
    client,
  );

  const { clearData } = useAdhSiteMutations(ecosystemId);
  const [viewing, setViewing] = useState<string | null>(null);
  const [confirm, setConfirm] = useState<string | null>(null);

  const active = site.state === "active";
  const documents = data.data?.documents ?? [];
  const streams = logs.data ?? [];
  const totalBytes = documents.reduce((sum, doc) => sum + doc.bytes, 0);

  const dataColumns: DataTableColumn<AdhSiteDataDocument>[] = [
    {
      key: "key",
      header: "Data key",
      width: "minmax(7rem, 2fr)",
      render: (doc) => <code className="font-mono text-xs text-apt-text">{doc.key}</code>,
    },
    { key: "type", header: "Type", render: (doc) => <span className="text-apt-text-muted">{doc.format}</span> },
    {
      key: "size",
      header: "Size",
      align: "end",
      render: (doc) => <span className="text-apt-text-muted tabular-nums">{formatBytes(doc.bytes)}</span>,
    },
    {
      key: "updated",
      header: "Last updated",
      render: (doc) => <span className="text-apt-text-muted">{agoText(doc.updatedAt, now)}</span>,
    },
    {
      key: "actions",
      header: "",
      align: "end",
      resizable: false,
      render: (doc) => (
        <span className="flex items-center justify-end gap-0.5">
          <Button
            variant="ghost"
            size="icon-sm"
            title="View"
            aria-label={`View ${doc.key}`}
            onClick={() => setViewing(doc.key)}
          >
            <Eye aria-hidden />
          </Button>
          {/* The title sits on a wrapper: a disabled button gets no pointer events, so no tooltip. */}
          <span title={active ? "Clear" : CLEAR_NEEDS_ACTIVE}>
            <Button
              variant="ghost"
              size="icon-sm"
              aria-label={`Clear ${doc.key}`}
              disabled={!active}
              onClick={() => {
                clearData.reset();
                setConfirm(doc.key);
              }}
            >
              <X aria-hidden />
            </Button>
          </span>
        </span>
      ),
    },
  ];

  const logColumns: DataTableColumn<AdhSiteLogStream>[] = [
    {
      key: "stream",
      header: "Stream",
      width: "minmax(7rem, 2fr)",
      render: (s) => <code className="font-mono text-xs text-apt-text">{s.stream}</code>,
    },
    {
      key: "lines",
      header: "Lines",
      align: "end",
      render: (s) => (
        <span className="text-apt-text-muted tabular-nums">
          {s.lastSeq} {s.lastSeq === 1 ? "line" : "lines"}
        </span>
      ),
    },
    {
      key: "updated",
      header: "Updated",
      render: (s) => <span className="text-apt-text-muted">{agoText(s.updatedAt, now)}</span>,
    },
  ];

  return (
    <section className="flex flex-col gap-3 rounded-xl border border-apt-border bg-apt-bg p-4">
      <div>
        <h3 className="text-sm font-semibold text-apt-text">Data</h3>
        <p className="text-xs text-apt-text-muted">
          What has been pushed to this site.{documents.length > 0 ? ` ${formatBytes(totalBytes)}.` : ""}
        </p>
      </div>

      <ErrorText error={data.error?.message} className="text-xs" />
      {data.isPending ? (
        <p className="text-xs text-apt-text-dim">Loading…</p>
      ) : documents.length === 0 ? (
        data.isError ? null : <p className="text-xs text-apt-text-dim">No data pushed yet.</p>
      ) : (
        <DataTable<AdhSiteDataDocument>
          ariaLabel="Data"
          columns={dataColumns}
          rows={documents}
          getRowId={(doc) => doc.key}
          autoSizeColumns
        />
      )}

      <h4 className="mt-2 text-xs font-medium text-apt-text-muted">Log streams</h4>
      <ErrorText error={logs.error?.message} className="text-xs" />
      {logs.isPending ? (
        <p className="text-xs text-apt-text-dim">Loading…</p>
      ) : streams.length === 0 ? (
        logs.isError ? null : <p className="text-xs text-apt-text-dim">No log streams yet.</p>
      ) : (
        <DataTable<AdhSiteLogStream>
          ariaLabel="Log streams"
          columns={logColumns}
          rows={streams}
          getRowId={(s) => s.stream}
          autoSizeColumns
        />
      )}

      <Dialog open={viewing !== null} onOpenChange={(open) => !open && setViewing(null)}>
        <DialogContent className="sm:max-w-2xl">
          <DialogHeader>
            <DialogTitle className="font-mono">{viewing}</DialogTitle>
          </DialogHeader>
          <pre className="max-h-[60vh] overflow-auto rounded-lg bg-apt-surface-2 p-3 font-mono text-xs whitespace-pre-wrap break-words text-apt-text">
            {viewing === null ? "" : valueText(data.data?.data[viewing])}
          </pre>
        </DialogContent>
      </Dialog>

      <AlertModal
        open={confirm !== null}
        destructive
        title={confirm ? `Clear ${confirm}?` : "Clear data?"}
        description={
          <>
            Removes this data key from the site. The page shows it as empty until data is pushed
            again.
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
    </section>
  );
}
