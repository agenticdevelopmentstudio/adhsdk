"use client";

// A site's layout, in the detail panel at `[<slug>, "layout"]`: the arranger over a draft of the
// site's document, with Save and Discard in the toolbar. Save checks the draft with the backend's
// validator, then sends `PATCH { document }` only, so the site's `templateKey` (where it started)
// is kept, and returns to the site. Discard returns to the site without a request. Leaving with an
// unsaved draft asks first. Managers only: a member is told so.

import { useState, type ReactElement } from "react";
import { ArrowLeft, PanelsTopLeft, TriangleAlert, X } from "lucide-react";
import { isNotFound } from "@adh-sdk/data";
import {
  useAdhSiteMutations,
  useManagedSite,
  validateManagedSiteDocument,
  type AdhManagedSite,
  type AdhSiteValidationError,
} from "@adh-sdk/data/adh-sites";
import { ToolbarPortal, useRailExitGuard } from "@adh-sdk/resource";
import { elementName, siteTemplates, type SiteDocument } from "@adh-sdk/site-renderer";
import { useDetailTitle } from "@adh-sdk/ui/blocks/detail-title";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { UnsavedChangesAlert } from "@adh-sdk/ui/components/unsaved-changes-alert";
import { cloneSiteDocument, emptySiteDocument, siteElementAtPointer } from "./site-document-edit";
import { SiteArranger } from "./SiteArranger";
import { useSitesContext } from "./sites-scope";

export interface SiteLayoutPaneProps {
  slug: string;
}

/** A site's layout. A member sees why they cannot change it. */
export function SiteLayoutPane({ slug }: SiteLayoutPaneProps): ReactElement {
  const { canManage } = useSitesContext();
  if (!canManage) {
    return (
      <div className="p-6">
        <EmptyState
          icon={<PanelsTopLeft aria-hidden />}
          title="Only people who manage this workspace can change a site's layout."
        />
      </div>
    );
  }
  return <ManagedSiteLayout slug={slug} />;
}

/** Reads the site, then draws its arranger. */
function ManagedSiteLayout({ slug }: SiteLayoutPaneProps) {
  const { ecosystemId, navigate } = useSitesContext();
  const site = useManagedSite(ecosystemId, slug);

  if (site.data) return <SiteLayoutEditor site={site.data} />;
  if (site.isPending) return <p className="p-6 text-sm text-apt-text-dim">Loading…</p>;
  const missing = isNotFound(site.error);
  return (
    <div className="p-6">
      <EmptyState
        icon={missing ? <PanelsTopLeft aria-hidden /> : <TriangleAlert aria-hidden />}
        title={
          <span className="text-base font-semibold text-apt-text">
            {missing ? "This site doesn’t exist" : "Couldn’t load this site"}
          </span>
        }
        description={missing ? "It may have been deleted or renamed." : site.error?.message}
        action={
          <Button variant="outline" size="sm" onClick={() => navigate({ kind: "list" })}>
            <ArrowLeft aria-hidden />
            Back to Sites
          </Button>
        }
      />
    </div>
  );
}

/**
 * The stored document as the arranger's starting draft: a copy, so editing never touches the
 * cached site. A site without a readable document starts empty.
 */
function draftFromSite(site: AdhManagedSite): SiteDocument {
  const doc = site.document as Partial<SiteDocument> | null | undefined;
  const readable =
    typeof doc === "object" &&
    doc !== null &&
    Array.isArray(doc.root) &&
    typeof doc.elements === "object" &&
    doc.elements !== null;
  return readable ? cloneSiteDocument(doc as SiteDocument) : emptySiteDocument();
}

/** One validation error as a sentence that names the element it lands in, when it lands in one. */
function errorLine(doc: SiteDocument, error: AdhSiteValidationError): string {
  const id = siteElementAtPointer(doc, error.pointer);
  if (id === null) return error.message;
  const type = doc.elements[id]?.type ?? "";
  return `${elementName(type) ?? type} (${id}): ${error.message}`;
}

/** The arranger and its Save and Discard, for a loaded site. */
function SiteLayoutEditor({ site }: { site: AdhManagedSite }) {
  const { ecosystemId, navigate } = useSitesContext();
  const { update } = useAdhSiteMutations(ecosystemId);

  const [initial] = useState(() => draftFromSite(site));
  const [draft, setDraft] = useState<SiteDocument>(initial);
  const [checking, setChecking] = useState(false);
  const [faults, setFaults] = useState<{ errors: AdhSiteValidationError[]; truncated: boolean } | null>(null);
  const [checkError, setCheckError] = useState<string | undefined>(undefined);
  const [leaving, setLeaving] = useState(false);

  const dirty = JSON.stringify(draft) !== JSON.stringify(initial);
  useRailExitGuard(dirty ? { isDirty: () => true } : null);

  const sampleData = siteTemplates.find((t) => t.key === site.templateKey)?.sampleData;
  const busy = checking || update.isPending;
  const name = site.title || site.slug;

  const backToSite = () => navigate({ kind: "site", slug: site.slug });

  function change(next: SiteDocument) {
    // The arranger is read-only while busy; this is the second guard, so the captured draft is
    // always the one saved.
    if (busy) return;
    setDraft(next);
    setFaults(null);
  }

  async function save() {
    if (!dirty || busy) return;
    update.reset();
    setCheckError(undefined);
    setFaults(null);
    setChecking(true);
    const document = draft;
    let valid = false;
    try {
      const result = await validateManagedSiteDocument(ecosystemId, document);
      valid = result.valid;
      if (!valid) setFaults({ errors: result.errors ?? [], truncated: result.truncated === true });
    } catch (error) {
      setCheckError(error instanceof Error ? error.message : "Couldn't check the layout.");
    } finally {
      setChecking(false);
    }
    if (!valid) return;
    update.mutate({ slug: site.slug, patch: { document } }, { onSuccess: backToSite });
  }

  function close() {
    if (dirty) setLeaving(true);
    else backToSite();
  }

  const titleNode = (
    <span className="flex min-w-0 items-center gap-2">
      <span className="truncate">{name} · Layout</span>
      <Button variant="outline" size="xs" onClick={close}>
        <X aria-hidden />
        Close layout
      </Button>
    </span>
  );
  const title = useDetailTitle(titleNode);

  return (
    <div className="flex min-w-0 flex-col gap-4 p-6">
      {title.portal}
      {!title.hoisted && <h2 className="text-lg font-semibold text-apt-text">{titleNode}</h2>}

      <ToolbarPortal>
        <div className="flex items-center justify-end gap-2">
          <Button
            variant="ghost"
            size="xs"
            disabled={update.isPending}
            onClick={() => {
              update.reset();
              backToSite();
            }}
          >
            Discard
          </Button>
          <Button size="xs" disabled={!dirty || busy} onClick={() => void save()}>
            {checking ? "Checking…" : "Save"}
          </Button>
        </div>
      </ToolbarPortal>

      <ErrorText error={checkError ?? update.error?.message} />
      {faults && (
        <div role="alert" className="flex flex-col gap-1 rounded-lg border border-apt-red/40 bg-apt-red/5 p-3">
          <p className="text-sm font-medium text-apt-red">The layout can&apos;t be saved yet:</p>
          <ul className="list-disc pl-5 text-xs text-apt-text">
            {faults.errors.map((error, i) => (
              <li key={`${error.pointer}-${i}`}>{errorLine(draft, error)}</li>
            ))}
          </ul>
          {faults.truncated && <p className="text-xs text-apt-text-muted">There are more problems than these.</p>}
        </div>
      )}

      <SiteArranger document={draft} onChange={change} sampleData={sampleData} disabled={busy} />

      <UnsavedChangesAlert
        open={leaving}
        onDiscard={() => {
          setLeaving(false);
          backToSite();
        }}
        onStay={() => setLeaving(false)}
      />
    </div>
  );
}
