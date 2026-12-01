"use client";

// The manager's Archived section under the sites list: a folding card of the archived sites, each
// with its countdown to deletion, Activate and Delete, and the ecosystem's "deleted after N days"
// setting at its foot.

import { useState, type FormEvent } from "react";
import { Play, Trash2 } from "lucide-react";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import { Disclosure } from "@adh-sdk/ui/components/disclosure";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { Input } from "@adh-sdk/ui/components/input";
import { useSitesSettings, type AdhManagedSite, type AdhSiteMutations } from "@adh-sdk/data/adh-sites";
import { agoText, untilText } from "./site-time";
import { SiteStateBadge, siteTemplateName } from "./site-badges";
import { useSitesContext } from "./sites-scope";

export interface ArchivedSitesCardProps {
  archived: readonly AdhManagedSite[];
  /** Unfold the card: the `["archived"]` path. Folded by default; turning this on unfolds it. */
  open: boolean;
  /** The pane's writes, so a failed Activate shows in the pane's error line with its other errors:
   *  above the live list, or under the empty state when there are no live sites (a failed Delete
   *  shows in its dialog, a failed settings save beside its input). */
  mutations: AdhSiteMutations;
}

/** The fewest and most days an archived site may wait before it is deleted (adhbackend `siteSettingsSchema`). */
const MIN_DAYS = 1;
const MAX_DAYS = 365;

/** The archived sites, folded under "Archived (N)". Not drawn when there are none. */
export function ArchivedSitesCard({ archived, open: openProp, mutations }: ArchivedSitesCardProps) {
  const { now } = useSitesContext();
  const [open, setOpen] = useState(openProp);
  // Follow the path when it asks for the section (the rail's "Archived" row), without folding it
  // again when the path moves on: the reader may have unfolded it by hand.
  const [lastProp, setLastProp] = useState(openProp);
  if (lastProp !== openProp) {
    setLastProp(openProp);
    if (openProp) setOpen(true);
  }

  const [confirm, setConfirm] = useState<AdhManagedSite | null>(null);
  const { setState, remove } = mutations;

  if (archived.length === 0) return null;

  const busySlug = setState.isPending ? setState.variables?.slug : undefined;

  const columns: DataTableColumn<AdhManagedSite>[] = [
    {
      key: "site",
      header: "Site",
      width: "minmax(10rem, 2fr)",
      render: (site) => (
        <span className="flex min-w-0 flex-col">
          <span className="truncate font-medium text-apt-text-muted">{site.title || site.slug}</span>
          <span className="truncate font-mono text-xs text-apt-text-dim">/{site.slug}</span>
        </span>
      ),
    },
    {
      key: "template",
      header: "Template",
      render: (site) => <span className="text-apt-text-dim">{siteTemplateName(site.templateKey)}</span>,
    },
    { key: "state", header: "State", render: (site) => <SiteStateBadge state={site.state} /> },
    {
      key: "archived",
      header: "Archived",
      render: (site) => (
        <span className="text-apt-text-dim">
          {site.stateChangedAt ? `archived ${agoText(site.stateChangedAt, now)}` : "—"}
        </span>
      ),
    },
    {
      key: "deletes",
      header: "Deletes",
      render: (site) =>
        site.schedule.deletesAt ? (
          <span className="inline-flex items-center gap-1 text-apt-red">
            <Trash2 className="size-3" aria-hidden />
            deletes in {untilText(site.schedule.deletesAt, now)}
          </span>
        ) : (
          <span className="text-apt-text-dim">—</span>
        ),
    },
    {
      key: "actions",
      header: "",
      align: "end",
      resizable: false,
      render: (site) => (
        <span className="flex items-center justify-end gap-1">
          <Button
            variant="outline"
            size="xs"
            aria-label={`Activate ${site.title || site.slug}`}
            disabled={busySlug === site.slug}
            onClick={() => setState.mutate({ slug: site.slug, state: "active" })}
          >
            <Play aria-hidden />
            Activate
          </Button>
          <Button
            variant="destructive"
            size="xs"
            aria-label={`Delete ${site.title || site.slug}`}
            onClick={() => {
              remove.reset();
              setConfirm(site);
            }}
          >
            <Trash2 aria-hidden />
            Delete
          </Button>
        </span>
      ),
    },
  ];

  return (
    <>
      <Disclosure
        title={`Archived (${archived.length})`}
        open={open}
        onOpenChange={setOpen}
        className="mt-4"
      >
        <DataTable<AdhManagedSite>
          ariaLabel="Archived sites"
          columns={columns}
          rows={[...archived]}
          getRowId={(site) => site.slug}
          autoSizeColumns
        />
        <ArchivedDeleteAfter saveSettings={mutations.saveSettings} />
      </Disclosure>

      <AlertModal
        open={confirm !== null}
        destructive
        title={confirm ? `Delete “${confirm.title || confirm.slug}”?` : "Delete site?"}
        description={
          <>
            Removes the page, its data, its logs and its files now. This cannot be undone.
            <DialogErrorText error={remove.error?.message} />
          </>
        }
        confirmLabel="Delete"
        cancelLabel="Cancel"
        busy={remove.isPending}
        onConfirm={() => {
          if (!confirm) return;
          remove.mutate({ slug: confirm.slug }, { onSuccess: () => setConfirm(null) });
        }}
        onCancel={() => {
          setConfirm(null);
          remove.reset();
        }}
      />
    </>
  );
}

/** The card's foot: "Archived sites are deleted after N days · Change", and the inline editor. */
function ArchivedDeleteAfter({ saveSettings }: Pick<AdhSiteMutations, "saveSettings">) {
  const { ecosystemId } = useSitesContext();
  const settings = useSitesSettings(ecosystemId);
  const [draft, setDraft] = useState<string | null>(null);

  const days = settings.data?.archivedDeleteAfterDays;
  const parsed = draft === null ? NaN : Number(draft);
  const valid = Number.isInteger(parsed) && parsed >= MIN_DAYS && parsed <= MAX_DAYS;

  function save(e: FormEvent) {
    e.preventDefault();
    if (!valid) return;
    saveSettings.mutate({ archivedDeleteAfterDays: parsed }, { onSuccess: () => setDraft(null) });
  }

  return (
    <div className="mt-3 border-t border-apt-border pt-2 text-xs text-apt-text-muted">
      {draft === null ? (
        <span>
          Archived sites are deleted after {days === undefined ? "…" : `${days} ${days === 1 ? "day" : "days"}`} ·{" "}
          <Button
            variant="link"
            size="xs"
            className="h-auto px-0"
            disabled={days === undefined}
            onClick={() => {
              saveSettings.reset();
              setDraft(String(days ?? ""));
            }}
          >
            Change
          </Button>
        </span>
      ) : (
        <form className="flex flex-wrap items-center gap-2" onSubmit={save}>
          <label className="flex items-center gap-2">
            Archived sites are deleted after
            <Input
              type="number"
              min={MIN_DAYS}
              max={MAX_DAYS}
              step={1}
              value={draft}
              onChange={(e) => setDraft(e.target.value)}
              aria-label="Days before an archived site is deleted"
              className="h-7 w-20"
            />
            days
          </label>
          <Button type="submit" size="xs" disabled={!valid || saveSettings.isPending}>
            Save
          </Button>
          <Button type="button" variant="ghost" size="xs" onClick={() => setDraft(null)}>
            Cancel
          </Button>
          <ErrorText error={saveSettings.error?.message} className="w-full text-xs" />
        </form>
      )}
    </div>
  );
}
