"use client";

// The manager's archived sites, at `["archived"]`: "Archived" over its button bar (Activate and
// Delete… for the selected rows, and "Delete after: N days…" at the right), then one full-pane
// table of the archived sites, each with its countdown to deletion, and the footer under it.
// Archived sites never appear as rows of the Sites level; the level's Archived row opens this.

import { useState } from "react";
import { Play, Trash2 } from "lucide-react";
import { useAdhSiteMutations, useManagedSites, useSitesSettings, type AdhManagedSite } from "@adh-sdk/data/adh-sites";
import { ButtonBar, TableSkeleton } from "@adh-sdk/ui/blocks";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@adh-sdk/ui/components/dialog";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { siteDisplayName, siteTemplateName } from "./site-badges";
import { FULL_PANE_BODY, FULL_PANE_TABLE, PaneFoot, PaneReadError } from "./site-pane-parts";
import { agoText, untilText } from "./site-time";
import { SiteTopicFrame } from "./SiteTopicFrame";
import { useSitesContext } from "./sites-scope";

/** The fewest and most days the retention dialog takes. */
const MIN_DAYS = 1;
const MAX_DAYS = 90;

/** "1 day" / "7 days". */
function daysText(n: number): string {
  return n === 1 ? "1 day" : `${n} days`;
}

/** The manager's Archived detail. */
export function ArchivedSitesPane() {
  const { ecosystemId, now } = useSitesContext();
  const archived = useManagedSites(ecosystemId, "archived");
  const settings = useSitesSettings(ecosystemId);
  const { setState, remove, saveSettings } = useAdhSiteMutations(ecosystemId);

  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [activating, setActivating] = useState(0);
  const [activateError, setActivateError] = useState<string | null>(null);
  const [confirming, setConfirming] = useState<AdhManagedSite[] | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState<string | null>(null);
  const [editingDays, setEditingDays] = useState(false);

  const sites = archived.data ?? [];
  const chosen = sites.filter((site) => selected.has(site.slug));
  const days = settings.data?.archivedDeleteAfterDays;

  async function activate(targets: AdhManagedSite[]) {
    setActivateError(null);
    setActivating((n) => n + targets.length);
    const results = await Promise.allSettled(
      targets.map((site) => setState.mutateAsync({ slug: site.slug, state: "active" })),
    );
    setActivating((n) => n - targets.length);
    const failed = results.find((r): r is PromiseRejectedResult => r.status === "rejected");
    if (failed) setActivateError(failed.reason instanceof Error ? failed.reason.message : String(failed.reason));
    setSelected(new Set());
  }

  async function deleteSites(targets: AdhManagedSite[]) {
    setDeleteError(null);
    setDeleting(true);
    const results = await Promise.allSettled(targets.map((site) => remove.mutateAsync({ slug: site.slug })));
    setDeleting(false);
    const failed = results.find((r): r is PromiseRejectedResult => r.status === "rejected");
    if (failed) {
      setDeleteError(failed.reason instanceof Error ? failed.reason.message : String(failed.reason));
      // Keep what is left to delete in the confirm, so Retry acts only on what failed.
      setConfirming(targets.filter((_, i) => results[i]?.status === "rejected"));
      return;
    }
    setConfirming(null);
    setSelected(new Set());
  }

  const columns: DataTableColumn<AdhManagedSite>[] = [
    {
      key: "site",
      header: "Site",
      width: "minmax(10rem, 2fr)",
      render: (site) => (
        <span className="flex min-w-0 flex-col">
          <span className="truncate text-apt-text">{siteDisplayName(site)}</span>
          <span className="truncate font-mono text-xs text-apt-text-dim">/{site.slug}</span>
        </span>
      ),
    },
    {
      key: "template",
      header: "Template",
      render: (site) => <span className="text-apt-text-muted">{siteTemplateName(site.templateKey)}</span>,
    },
    {
      key: "archived",
      header: "Archived",
      render: (site) => (
        <span className="text-apt-text-muted">
          {site.stateChangedAt ? `archived ${agoText(site.stateChangedAt, now)}` : "—"}
        </span>
      ),
    },
    {
      key: "deletes",
      header: "Deletes",
      render: (site) =>
        site.schedule.deletesAt ? (
          <span className="text-apt-red">deletes in {untilText(site.schedule.deletesAt, now)}</span>
        ) : (
          <span className="text-apt-text-dim">—</span>
        ),
    },
  ];

  const none = chosen.length === 0;
  // An Activate or a delete in flight holds both: the other would race it on the same sites.
  const busy = activating > 0 || deleting;
  const bar = (
    <ButtonBar ariaLabel="Archived actions">
      <Button variant="outline" size="sm" disabled={none || busy} onClick={() => void activate(chosen)}>
        <Play data-icon="inline-start" aria-hidden />
        Activate
      </Button>
      <Button
        variant="destructive"
        size="sm"
        disabled={none || busy}
        onClick={() => {
          setDeleteError(null);
          setConfirming(chosen);
        }}
      >
        <Trash2 data-icon="inline-start" aria-hidden />
        Delete…
      </Button>
      <div className="flex-1" />
      <Button
        variant="outline"
        size="sm"
        disabled={days === undefined}
        onClick={() => {
          saveSettings.reset();
          setEditingDays(true);
        }}
      >
        Delete after: {days === undefined ? "…" : daysText(days)}…
      </Button>
    </ButtonBar>
  );

  const confirmTitle =
    confirming === null
      ? "Permanently delete?"
      : confirming.length === 1 && confirming[0]
        ? `Permanently delete ${siteDisplayName(confirming[0])}?`
        : `Permanently delete ${confirming.length} sites?`;

  return (
    <SiteTopicFrame title="Archived" bar={bar} bodyClassName={FULL_PANE_BODY}>
      {activateError ? <ErrorText error={activateError} className="px-6 pt-3 text-xs" /> : null}
      {archived.isPending ? (
        <TableSkeleton label="Loading archived sites" className="m-6" />
      ) : archived.isError ? (
        <PaneReadError
          title="Couldn't load the archived sites"
          error={archived.error.message}
          onRetry={() => void archived.refetch()}
        />
      ) : sites.length === 0 ? (
        <EmptyState
          className="m-6"
          title="No archived sites"
          description="A site moves here when it is archived, by you or by its lifespan. It can be activated again until it is deleted."
        />
      ) : (
        <>
          <DataTable<AdhManagedSite>
            ariaLabel="Archived sites"
            className={FULL_PANE_TABLE}
            columns={columns}
            rows={[...sites]}
            getRowId={(site) => site.slug}
            describeRow={siteDisplayName}
            selectedIds={selected}
            onSelectionChange={setSelected}
            showSelectionCheckboxes
            autoSizeColumns
          />
          <PaneFoot
            parts={[
              sites.length === 1 ? "1 archived site" : `${sites.length} archived sites`,
              "They do not serve and refuse data",
              `Each is deleted ${days === undefined ? "…" : daysText(days)} after it was archived`,
            ]}
          />
        </>
      )}

      <AlertModal
        open={confirming !== null}
        destructive
        title={confirmTitle}
        description={
          <>
            Deleting a site deletes its page, data, logs and files. This cannot be undone.
            <DialogErrorText error={deleteError ?? undefined} />
          </>
        }
        confirmLabel="Permanently delete"
        cancelLabel="Cancel"
        busy={deleting}
        onConfirm={() => {
          if (confirming) void deleteSites(confirming);
        }}
        onCancel={() => {
          setConfirming(null);
          setDeleteError(null);
        }}
      />

      {editingDays && days !== undefined ? (
        <DeleteAfterDialog
          days={days}
          saving={saveSettings.isPending}
          error={saveSettings.error?.message}
          onCancel={() => setEditingDays(false)}
          onSave={(next) =>
            saveSettings.mutate({ archivedDeleteAfterDays: next }, { onSuccess: () => setEditingDays(false) })
          }
        />
      ) : null}
    </SiteTopicFrame>
  );
}

/** "Delete archived sites after": a Days field, Cancel and Save. */
function DeleteAfterDialog({
  days,
  saving,
  error,
  onCancel,
  onSave,
}: {
  days: number;
  saving: boolean;
  error: string | undefined;
  onCancel: () => void;
  onSave: (days: number) => void;
}) {
  const [draft, setDraft] = useState(String(days));
  const parsed = Number(draft);
  const valid =
    draft.trim() !== "" && Number.isInteger(parsed) && parsed >= MIN_DAYS && parsed <= MAX_DAYS && parsed !== days;
  return (
    <Dialog open onOpenChange={(open) => !open && onCancel()}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Delete archived sites after</DialogTitle>
          {/* The setting is the ecosystem's (`useSitesSettings(ecosystemId)`), not the workspace's. */}
          <DialogDescription>Applies to every archived site in this ecosystem.</DialogDescription>
        </DialogHeader>
        <form
          id="archived-delete-after"
          className="flex flex-col gap-2"
          onSubmit={(e) => {
            e.preventDefault();
            if (valid && !saving) onSave(parsed);
          }}
        >
          <Label htmlFor="archived-delete-after-days">Days</Label>
          <Input
            id="archived-delete-after-days"
            type="number"
            min={MIN_DAYS}
            max={MAX_DAYS}
            step={1}
            value={draft}
            onChange={(e) => setDraft(e.target.value)}
            className="w-28"
          />
          <p className="text-xs text-apt-text-dim">
            Between {MIN_DAYS} and {MAX_DAYS}. Sites already archived keep the date they were given.
          </p>
        </form>
        <ErrorText error={error} className="text-xs" />
        <DialogFooter>
          <Button variant="ghost" onClick={onCancel}>
            Cancel
          </Button>
          <Button type="submit" form="archived-delete-after" disabled={!valid || saving}>
            Save
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
