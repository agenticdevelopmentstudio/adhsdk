"use client";

// A site's Design topic, at `[<slug>, "design"]` (and the old `[<slug>, "layout"]`): "Design
// (<name>)" over the topic's button bar (Open Site, then Cancel and Save), the shared split-view
// control with `Layout` and `Preview`, then the two panes, the way the markdown editor shows Source
// and Preview. Layout is the arranger on a draft of the site's document; Preview draws that draft,
// unsaved, with the site's live data, logs and files. Below 64rem the two are tabs; at 64rem and
// wider the control also offers them side by side. Save checks the draft with the backend, then
// sends it as the site's document; a required prop left empty is saved as its starter
// (`withSiteStarters`), so a save never stops on a missing prop. Managers only.

import { useState, type ReactElement } from "react";
import { isNotFound } from "@adh-sdk/data";
import {
  useAdhSiteMutations,
  useManagedSite,
  validateManagedSiteDocument,
  type AdhManagedSite,
  type AdhSiteValidationError,
} from "@adh-sdk/data/adh-sites";
import { useRailExitGuard } from "@adh-sdk/resource";
import { elementName, siteTemplates, type SiteDocument } from "@adh-sdk/site-renderer";
import { LiveSite } from "@adh-sdk/site-renderer/live";
import { ButtonBar, SplitViewControl, TableSkeleton, useSplitView } from "@adh-sdk/ui/blocks";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { cn } from "@adh-sdk/ui/lib/utils";
import { draftFromSite } from "./site-settings-form";
import { siteElementAtPointer, withSiteStarters } from "./site-document-edit";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { siteDisplayName } from "./site-badges";
import { OpenSiteButton } from "./OpenSiteButton";
import { PaneReadError } from "./site-pane-parts";
import { SiteArranger } from "./SiteArranger";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { MissingSite } from "./SiteViewPane";
import { managerEmptyPart, useManagedSiteParts } from "./SiteWaiting";
import { useSitesContext } from "./sites-scope";

export interface SiteDesignPaneProps {
  slug: string;
}

/** The split-view control's labels: the arranger is the Layout, the draft drawn is the Preview. */
export const DESIGN_EDIT_LABEL = "Layout";
export const DESIGN_PREVIEW_LABEL = "Preview";

/** A site's Design topic. Waits for the site's own read: a list row carries no document. */
export function SiteDesignPane({ slug }: SiteDesignPaneProps): ReactElement {
  const { ecosystemId } = useSitesContext();
  const query = useManagedSite(ecosystemId, slug, { frameFromList: true });
  const site = query.data;
  const loaded = site !== undefined && !query.isPlaceholderData && site.document !== undefined;
  const title = siteTopicTitle("Design", site ? siteDisplayName(site) : slug);
  if (query.isError && isNotFound(query.error)) {
    return (
      <SiteTopicFrame title={title}>
        <MissingSite />
      </SiteTopicFrame>
    );
  }
  if (!site || !loaded) {
    return (
      <SiteTopicFrame title={title}>
        {query.isError ? (
          <PaneReadError
            title="Couldn't load this site"
            error={query.error.message}
            onRetry={() => void query.refetch()}
          />
        ) : (
          <TableSkeleton label="Loading the layout" />
        )}
      </SiteTopicFrame>
    );
  }
  return <SiteDesignEditor site={site} />;
}

type Faults = { errors: AdhSiteValidationError[]; truncated: boolean };

/** One validation fault as a sentence that names the element it lands in, when it lands in one. */
function errorLine(doc: SiteDocument, error: AdhSiteValidationError): string {
  const id = siteElementAtPointer(doc, error.pointer);
  if (id === null) return error.message;
  const type = doc.elements[id]?.type ?? "";
  return `${elementName(type) ?? type} (${id}): ${error.message}`;
}

/** The Design topic of a site whose document has been read. */
function SiteDesignEditor({ site }: { site: AdhManagedSite }): ReactElement {
  const { ecosystemId, siteHandle, navigate } = useSitesContext();
  const siteUrl = siteAddressUrl(usePageOrigin(), site, siteHandle);
  const { update } = useAdhSiteMutations(ecosystemId);
  const view = useSplitView({ defaultLayout: "split", defaultPane: "edit" });

  // The document the draft was seeded from: Save compares against it, so a background re-read of
  // the site does not turn an untouched draft into an edit.
  const [seed, setSeed] = useState<SiteDocument>(() => draftFromSite(site));
  const [draft, setDraft] = useState<SiteDocument>(seed);
  const [checking, setChecking] = useState(false);
  const [faults, setFaults] = useState<Faults | null>(null);
  const [checkError, setCheckError] = useState<string | undefined>(undefined);

  const dirty = JSON.stringify(draft) !== JSON.stringify(seed);
  useRailExitGuard(dirty ? { isDirty: () => true } : null);
  const busy = checking || update.isPending;

  // The empty-part blocks the Page topic draws, so the preview reads the same as the page.
  const parts = useManagedSiteParts({ ecosystemId, slug: site.slug });
  const sampleData = siteTemplates.find((t) => t.key === site.templateKey)?.sampleData;

  function change(next: SiteDocument) {
    // The arranger is read-only while busy; this is the second guard, so the checked draft is
    // always the one saved.
    if (busy) return;
    setDraft(next);
    setFaults(null);
  }

  function discard() {
    update.reset();
    setFaults(null);
    setCheckError(undefined);
    setDraft(seed);
  }

  async function save() {
    if (!dirty || busy) return;
    const toSave = withSiteStarters(draft);
    if (toSave !== draft) setDraft(toSave);
    update.reset();
    setCheckError(undefined);
    setFaults(null);
    setChecking(true);
    let valid = false;
    try {
      const result = await validateManagedSiteDocument(ecosystemId, toSave);
      valid = result.valid;
      if (!valid) setFaults({ errors: result.errors ?? [], truncated: result.truncated === true });
    } catch (error) {
      setCheckError(error instanceof Error ? error.message : "Couldn't check the layout.");
    } finally {
      setChecking(false);
    }
    if (!valid) return;
    update.mutate(
      { slug: site.slug, patch: { document: toSave } },
      {
        onSuccess: () => {
          setSeed(toSave);
          setDraft(toSave);
        },
      },
    );
  }

  const bar = (
    <ButtonBar
      ariaLabel="Design actions"
      leading={<OpenSiteButton url={siteUrl} />}
      showCreate={false}
      showDelete={false}
      actions={{
        onCancel: discard,
        canCancel: dirty && !busy,
        onSave: () => void save(),
        canSave: dirty,
        saving: busy,
      }}
    />
  );

  const split = view.effective === "split";

  return (
    <SiteTopicFrame title={siteTopicTitle("Design", siteDisplayName(site))} bar={bar}>
      <SplitViewControl
        view={view}
        subject="Design"
        editLabel={DESIGN_EDIT_LABEL}
        previewLabel={DESIGN_PREVIEW_LABEL}
      />
      <ErrorText error={checkError ?? update.error?.message} className="text-xs" />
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
      <div
        id={view.panesId}
        data-split-layout={view.effective}
        className={cn("grid min-w-0 gap-4", split && "grid-cols-2")}
      >
        {view.showEditor && (
          <section aria-label={DESIGN_EDIT_LABEL} data-slot="design-layout" className="min-w-0">
            <SiteArranger
              document={draft}
              onChange={change}
              sampleData={sampleData}
              disabled={busy}
              // Side by side the Layout pane is half the detail pane: its three columns stack, so
              // nothing in it is wider than its half and it never scrolls sideways.
              className={split ? "md:grid-cols-1" : undefined}
            />
          </section>
        )}
        {view.showPreview && (
          <section
            aria-label={DESIGN_PREVIEW_LABEL}
            data-slot="design-preview"
            className="min-w-0 rounded-xl border border-apt-border p-4"
          >
            <LiveSite
              target={{ kind: "manager", ecosystemId, slug: site.slug }}
              document={draft}
              renderEmptyPart={managerEmptyPart(parts, () => navigate({ kind: "data", slug: site.slug }))}
            />
          </section>
        )}
      </div>
    </SiteTopicFrame>
  );
}
