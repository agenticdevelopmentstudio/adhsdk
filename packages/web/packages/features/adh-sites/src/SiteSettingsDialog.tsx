"use client";

// A site's settings, as one dialog over the site's Page topic at `[<slug>, "settings"]` (opened
// on General) and `[<slug>, "layout"]` (opened on Layout). Built on the ui tier's
// RecordSettingsDialog: General, Access, Lifespan and Layout are one draft that Save sends as one
// PATCH (./site-settings-form.ts); the Danger zone acts at once, after a confirmation. It draws
// at once from the site's list row; the Layout section waits for the site's own read, since a row
// carries no document. A required prop left empty in the layout is saved as its starter
// (`withSiteStarters`), so a save never stops on a missing prop. Managers only: a member gets no
// dialog.

import { useId, useState, type ReactElement, type ReactNode } from "react";
import { Eye, Moon, Sun, type LucideIcon } from "lucide-react";
import {
  siteRefusalCode,
  useAdhSiteMutations,
  useManagedSite,
  useSitesSettings,
  validateManagedSiteDocument,
  type AdhManagedSite,
  type AdhSiteValidationError,
} from "@adh-sdk/data/adh-sites";
import { useRailExitGuard } from "@adh-sdk/resource";
import { elementName, siteTemplates, type SiteDocument } from "@adh-sdk/site-renderer";
import { TableSkeleton } from "@adh-sdk/ui/blocks";
import { RecordSettingsDialog, type RecordSettingsSection } from "@adh-sdk/ui/blocks/record-settings-dialog";
import { TypedConfirmDialog } from "@adh-sdk/ui/blocks/typed-confirm-dialog";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { CopyableLink } from "@adh-sdk/ui/components/copyable-link";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import type { HelpEntry } from "@adh-sdk/ui/components/help-content";
import { fieldShellClass, Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { cn } from "@adh-sdk/ui/lib/utils";
import {
  changedSections,
  draftFromSite,
  formFromSite,
  formWithLifespan,
  lifespanFromForm,
  patchFromForm,
  type SiteSettingsForm,
  type SiteSettingsSectionKey,
  type SiteThemeChoice,
} from "./site-settings-form";
import { siteElementAtPointer, withSiteStarters } from "./site-document-edit";
import { nextSweepStep, untilText } from "./site-time";
import { SiteLifespanFields, SiteVisibilityField } from "./SiteAccessFields";
import { SiteArranger } from "./SiteArranger";
import { RESERVED_SITE_SLUG_SET } from "./site-slug";
import { siteAddressUrl, siteUrlPrefix, usePageOrigin } from "./site-address";
import { useSitesContext } from "./sites-scope";

export interface SiteSettingsDialogProps {
  slug: string;
  /** The section it opens on: General for `settings`, Layout for `layout`. */
  initialSection?: SiteSettingsSectionKey;
}

const THEMES: ReadonlyArray<{ value: SiteThemeChoice; label: string; hint?: string; Icon: LucideIcon }> = [
  { value: "dark", label: "FishLamp · dark", Icon: Moon },
  { value: "light", label: "FishLamp · light", Icon: Sun },
  {
    value: "system",
    label: "Follow the visitor",
    hint: "Dark or light, whichever the visitor's device asks for.",
    Icon: Eye,
  },
];

/** The slug refusals that belong under the slug field rather than above the footer. */
const SLUG_ERRORS: Readonly<Record<string, string>> = {
  slug_taken: "Another site already uses this slug. Choose another.",
  slug_reserved: "This slug is reserved. Choose another.",
};

const SECTION_LINES: Readonly<Record<Exclude<SiteSettingsSectionKey, "lifespan">, string>> = {
  general: "How the site is named and how it looks.",
  access: "Who can open the site.",
  layout: "What the page shows and in what order. Saved with the rest of the settings.",
  danger: "These act at once, after a confirmation. They are not part of Save.",
};

const HELP: HelpEntry = {
  title: "Site settings",
  body:
    "General, Access, Lifespan and Layout are saved together: change any of them, then Save. A dot marks a section with unsaved changes, a red dot one with a problem. The Danger zone acts at once, after a confirmation, and is not part of Save.",
};

/** A site's settings dialog. Draws nothing for a member, or before any copy of the site is known. */
export function SiteSettingsDialog({
  slug,
  initialSection = "general",
}: SiteSettingsDialogProps): ReactElement | null {
  const { ecosystemId, canManage } = useSitesContext();
  // The list's row first, so the dialog opens at once; the Page topic behind it shows a missing
  // site or a failed read.
  const query = useManagedSite(canManage ? ecosystemId : undefined, slug, { frameFromList: true });
  // The last copy of this site drawn. A first read that fails drops the list row's placeholder,
  // and unmounting the editor then would take the draft with it: the editor stays, on this copy,
  // and says the read failed.
  const [known, setKnown] = useState<AdhManagedSite | undefined>(query.data);
  if (query.data !== undefined && query.data !== known) setKnown(query.data);
  const site = query.data ?? (known?.slug === slug ? known : undefined);
  if (!canManage || !site) return null;
  const loaded = query.data !== undefined && !query.isPlaceholderData;
  return (
    <SiteSettingsEditor
      site={site}
      loaded={loaded}
      loadError={!loaded && query.isError ? (query.error?.message ?? "Couldn't read the site.") : undefined}
      initialSection={initialSection}
    />
  );
}

/** One validation fault as a sentence that names the element it lands in, when it lands in one. */
function errorLine(doc: SiteDocument, error: AdhSiteValidationError): string {
  const id = siteElementAtPointer(doc, error.pointer);
  if (id === null) return error.message;
  const type = doc.elements[id]?.type ?? "";
  return `${elementName(type) ?? type} (${id}): ${error.message}`;
}

/** The Lifespan section's line on what the sweep does next. */
function lifespanSentence(site: AdhManagedSite, now: number): string {
  const step = nextSweepStep(site);
  if (!step) return "It is set never to go inactive.";
  const until = untilText(step.at, now);
  switch (step.act) {
    case "delete":
      return `It will be deleted in ${until}.`;
    case "archive":
      return `It is inactive now and is archived in ${until}.`;
    case "inactivate":
      return `It now goes inactive in ${until}.`;
  }
}

type Faults = { errors: AdhSiteValidationError[]; truncated: boolean };

/**
 * The dialog for a site known at least from its list row. `loaded` once the site's own read
 * lands; `loadError` while that read has failed and the dialog draws from the row.
 */
function SiteSettingsEditor({
  site,
  loaded,
  loadError,
  initialSection,
}: {
  site: AdhManagedSite;
  loaded: boolean;
  loadError: string | undefined;
  initialSection: SiteSettingsSectionKey;
}): ReactElement {
  const { ecosystemId, siteHandle, navigate, now } = useSitesContext();
  const origin = usePageOrigin();
  // The address the site answers now (the saved slug, not the draft), as a live link.
  const siteUrl = siteAddressUrl(origin, site, siteHandle);
  const settings = useSitesSettings(ecosystemId);
  const { update, setState, remove } = useAdhSiteMutations(ecosystemId);
  const ids = useId();

  // The site the draft was seeded from. The patch is diffed against it, not the latest read, so a
  // background refetch that brings someone else's change can't turn an untouched field into an
  // edit that would revert it.
  const [seed, setSeed] = useState<AdhManagedSite>(site);
  const [form, setForm] = useState<SiteSettingsForm>(() => formFromSite(site));
  const [section, setSection] = useState<SiteSettingsSectionKey>(initialSection);
  const [checking, setChecking] = useState(false);
  const [faults, setFaults] = useState<Faults | null>(null);
  const [checkError, setCheckError] = useState<string | undefined>(undefined);
  const [confirm, setConfirm] = useState<"archive" | "delete" | null>(null);

  // Seeded from the list row, the draft has no layout yet: take the document, once, while
  // rendering the read that lands (never in an effect after it). Every other field keeps the
  // row's seed. `draftFromSite` always answers a document, so this runs once.
  if (loaded && form.document === null) {
    setSeed((prev) => ({ ...prev, document: site.document }));
    setForm((prev) => ({ ...prev, document: draftFromSite(site) }));
  }

  const patch = patchFromForm(seed, form);
  const dirty = patch !== undefined;
  const changed = changedSections(patch);
  useRailExitGuard(dirty ? { isDirty: () => true } : null);

  const busy = checking || update.isPending;
  const name = site.title || site.slug;
  const days = settings.data?.archivedDeleteAfterDays;
  const daysText = days === undefined ? "…" : `${days} ${days === 1 ? "day" : "days"}`;

  // A reserved slug is refused here, against the same list as the new site wizard: the backend's
  // whole `RESERVED_SITE_SLUGS` (./site-slug.ts), so a rename to `catalog` is not sent to a 422.
  const reservedSlug = patch?.slug !== undefined && RESERVED_SITE_SLUG_SET.has(patch.slug);
  const savedSlugError = SLUG_ERRORS[siteRefusalCode(update.error) ?? ""];
  const slugError = reservedSlug ? SLUG_ERRORS.slug_reserved : savedSlugError;
  const readError = loadError === undefined ? undefined : `Couldn't read the site: ${loadError}`;
  const footerError =
    checkError ?? (update.error && !savedSlugError ? update.error.message : undefined) ?? readError;

  const sections: RecordSettingsSection[] = [
    { key: "general", label: "General", dirty: changed.has("general"), error: Boolean(slugError) },
    { key: "access", label: "Access", dirty: changed.has("access") },
    { key: "lifespan", label: "Lifespan", dirty: changed.has("lifespan") },
    { key: "layout", label: "Layout", dirty: changed.has("layout"), error: faults !== null },
    { key: "danger", label: "Danger zone", danger: true },
  ];

  const set = (next: Partial<SiteSettingsForm>) => setForm((prev) => ({ ...prev, ...next }));

  function changeDocument(next: SiteDocument) {
    // The arranger is read-only while busy; this is the second guard, so the checked draft is
    // always the one saved.
    if (busy) return;
    set({ document: next });
    setFaults(null);
  }

  const close = () => navigate({ kind: "site", slug: seed.slug });

  async function save() {
    if (!patch || busy) return;
    // A required field left empty in the layout is saved as its starter, and shown that way, so a
    // save never stops on a missing prop.
    let toSave = patch;
    // The patch carries a document only when the form's draft changed, and then it is that draft.
    if (patch.document !== undefined && form.document !== null) {
      const filled = withSiteStarters(form.document);
      if (filled !== form.document) {
        toSave = { ...patch, document: filled };
        set({ document: filled });
      }
    }
    update.reset();
    setCheckError(undefined);
    if (reservedSlug) {
      setSection("general");
      return;
    }
    if (toSave.document !== undefined) {
      setFaults(null);
      setChecking(true);
      let valid = false;
      try {
        const result = await validateManagedSiteDocument(ecosystemId, toSave.document);
        valid = result.valid;
        if (!valid) setFaults({ errors: result.errors ?? [], truncated: result.truncated === true });
      } catch (error) {
        setCheckError(error instanceof Error ? error.message : "Couldn't check the layout.");
      } finally {
        setChecking(false);
      }
      if (!valid) {
        setSection("layout");
        return;
      }
    }
    update.mutate(
      { slug: seed.slug, patch: toSave },
      {
        onSuccess: (saved) => navigate({ kind: "site", slug: saved.slug }),
        onError: (error) => {
          if (SLUG_ERRORS[siteRefusalCode(error) ?? ""]) setSection("general");
        },
      },
    );
  }

  const sampleData = siteTemplates.find((t) => t.key === site.templateKey)?.sampleData;

  let body: ReactNode;
  switch (section) {
    case "general":
      body = (
        <SectionBody title="General" line={SECTION_LINES.general}>
          <Field label="Title" htmlFor={`${ids}-title`}>
            <Input id={`${ids}-title`} value={form.title} onChange={(e) => set({ title: e.target.value })} />
          </Field>
          <Field label="Address">
            {siteUrl !== null ? (
              <CopyableLink url={siteUrl} className="self-start" />
            ) : (
              <span className="font-mono text-xs text-apt-text-dim">{`…/sites/${site.slug}`}</span>
            )}
          </Field>
          <Field label="URL" htmlFor={`${ids}-slug`}>
            <div
              className={cn(
                fieldShellClass,
                "flex h-9 items-center overflow-hidden focus-within:border-apt-gold",
                slugError && "border-apt-red",
              )}
            >
              <span className="shrink-0 pl-3 font-mono text-xs whitespace-nowrap text-apt-text-dim">
                {siteUrlPrefix(origin, site.address?.ecosystem ?? siteHandle)}
              </span>
              <Input
                id={`${ids}-slug`}
                value={form.slug}
                aria-invalid={slugError ? true : undefined}
                aria-describedby={`${ids}-slug-hint`}
                onChange={(e) => set({ slug: e.target.value })}
                className="h-full min-w-0 rounded-none border-0 bg-transparent pl-0.5 font-mono focus-visible:ring-0 aria-invalid:ring-0"
              />
            </div>
            <p id={`${ids}-slug-hint`} className="text-xs text-apt-text-dim">
              Changing the URL changes the address. The old one stops working.
            </p>
            <ErrorText error={slugError} className="text-xs" />
          </Field>
          <Field label="Description" htmlFor={`${ids}-description`}>
            <Textarea
              id={`${ids}-description`}
              rows={2}
              value={form.description}
              onChange={(e) => set({ description: e.target.value })}
            />
          </Field>
          <Field label="Theme">
            <RadioGroup
              aria-label="Theme"
              value={form.theme}
              onValueChange={(value) => set({ theme: value as SiteThemeChoice })}
              className="grid gap-2 sm:grid-cols-3"
            >
              {THEMES.map(({ value, label, hint, Icon }) => (
                <label
                  key={value}
                  className="flex cursor-pointer items-start gap-2 rounded-lg border border-apt-border p-2.5 text-xs text-apt-text has-[[data-checked]]:border-apt-gold has-[[data-checked]]:bg-apt-surface-2"
                >
                  <RadioGroupItem value={value} className="mt-0.5" />
                  <Icon className="mt-0.5 size-3.5 shrink-0 text-apt-text-muted" aria-hidden />
                  <span className="flex min-w-0 flex-col gap-0.5">
                    <span>{label}</span>
                    {hint && <span className="text-apt-text-muted">{hint}</span>}
                  </span>
                </label>
              ))}
            </RadioGroup>
          </Field>
        </SectionBody>
      );
      break;
    case "access":
      body = (
        <SectionBody title="Access" line={SECTION_LINES.access}>
          <SiteVisibilityField value={form.visibility} onChange={(visibility) => set({ visibility })} />
        </SectionBody>
      );
      break;
    case "lifespan":
      body = (
        <SectionBody
          title="Lifespan"
          line={`When the site goes inactive and when it is archived. ${lifespanSentence(site, now)}`}
        >
          <SiteLifespanFields
            value={lifespanFromForm(form)}
            onChange={(next) => setForm((prev) => formWithLifespan(prev, next))}
          />
        </SectionBody>
      );
      break;
    case "layout":
      body = (
        <SectionBody title="Layout" line={SECTION_LINES.layout}>
          {faults && form.document && (
            <div role="alert" className="flex flex-col gap-1 rounded-lg border border-apt-red/40 bg-apt-red/5 p-3">
              <p className="text-sm font-medium text-apt-red">The layout can&apos;t be saved yet:</p>
              <ul className="list-disc pl-5 text-xs text-apt-text">
                {faults.errors.map((error, i) => (
                  <li key={`${error.pointer}-${i}`}>{errorLine(form.document!, error)}</li>
                ))}
              </ul>
              {faults.truncated && <p className="text-xs text-apt-text-muted">There are more problems than these.</p>}
            </div>
          )}
          {form.document ? (
            <SiteArranger document={form.document} onChange={changeDocument} sampleData={sampleData} disabled={busy} />
          ) : readError ? (
            <p className="text-xs text-apt-text-muted">The layout shows once the site can be read.</p>
          ) : (
            <TableSkeleton label="Loading the layout" />
          )}
        </SectionBody>
      );
      break;
    case "danger":
      body = (
        <SectionBody title="Danger zone" line={SECTION_LINES.danger}>
          <div className="flex flex-col gap-4 rounded-xl border border-apt-red/40 p-4">
            <DangerRow
              title="Archive this site"
              description={`It stops serving and refuses data. You can activate it again for ${daysText}.`}
            >
              <Button
                variant="destructive"
                size="sm"
                disabled={site.state === "archived" || setState.isPending}
                onClick={() => {
                  setState.reset();
                  setConfirm("archive");
                }}
              >
                Archive…
              </Button>
            </DangerRow>
            <DangerRow
              title="Delete this site"
              description="Removes the page, its data, its logs and its files now. This cannot be undone."
            >
              <Button variant="destructive" size="sm" onClick={() => setConfirm("delete")}>
                Delete…
              </Button>
            </DangerRow>
          </div>
        </SectionBody>
      );
      break;
  }

  return (
    <>
      <RecordSettingsDialog
        title="Site settings"
        description={name}
        help={HELP}
        sections={sections}
        section={section}
        onSectionChange={(key) => setSection(key as SiteSettingsSectionKey)}
        dirty={dirty}
        busy={busy}
        busyLabel={checking ? "Checking…" : "Saving…"}
        error={footerError}
        onSave={() => void save()}
        onClose={close}
        discardDescription="Your changes to this site's settings have not been saved."
      >
        {body}
      </RecordSettingsDialog>

      <AlertModal
        open={confirm === "archive"}
        destructive
        title={`Archive “${name}”?`}
        description={
          <>
            It stops serving and refuses data. You can activate it again for {daysText}, after which it is deleted.
            <DialogErrorText error={setState.error?.message} />
          </>
        }
        confirmLabel="Archive"
        cancelLabel="Cancel"
        busy={setState.isPending}
        onConfirm={() => {
          setState.mutate(
            { slug: seed.slug, state: "archived" },
            {
              onSuccess: () => {
                setConfirm(null);
                // Unsaved edits keep the dialog open on the archived site, so leaving still
                // passes the guard; with none, the site has left the live list, so go there.
                if (!dirty) navigate({ kind: "list" });
              },
            },
          );
        }}
        onCancel={() => setConfirm(null)}
      />
      <TypedConfirmDialog
        open={confirm === "delete"}
        title={`Permanently delete “${name}”?`}
        description="Deleting a site deletes its page, data, logs and files. This cannot be undone."
        confirmValue={seed.slug}
        inputLabel={`Type ${seed.slug} to confirm`}
        showLabel
        confirmLabel="Permanently delete"
        busyLabel="Deleting…"
        failureMessage="Failed to delete the site."
        onConfirm={async () => {
          await remove.mutateAsync({ slug: seed.slug });
          navigate({ kind: "list" });
        }}
        onClose={() => setConfirm(null)}
      />
    </>
  );
}

/** A section's heading, its line, and its fields. */
function SectionBody({ title, line, children }: { title: string; line: string; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-4">
      <div>
        <h3 className="text-sm font-semibold text-apt-text">{title}</h3>
        <p className="text-xs text-apt-text-muted">{line}</p>
      </div>
      {children}
    </section>
  );
}

/** A labelled field. Without `htmlFor`, the label names a group (the theme picker). */
function Field({ label, htmlFor, children }: { label: string; htmlFor?: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-1.5">
      {htmlFor ? (
        <Label htmlFor={htmlFor} className="text-xs text-apt-text-muted">
          {label}
        </Label>
      ) : (
        <span className="text-xs font-medium text-apt-text-muted">{label}</span>
      )}
      {children}
    </div>
  );
}

/** A Danger zone row: what the act does, and its button. */
function DangerRow({ title, description, children }: { title: string; description: string; children: ReactNode }) {
  return (
    <div className="flex items-center gap-3">
      <div className="min-w-0 flex-1">
        <p className="text-sm font-medium text-apt-text">{title}</p>
        <p className="text-xs text-apt-text-muted">{description}</p>
      </div>
      {children}
    </div>
  );
}
