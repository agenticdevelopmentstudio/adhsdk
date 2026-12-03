"use client";

// The new site wizard: one dialog over the sites list, in five steps. Starting point (the template
// gallery), Name, Arrange (Custom only; a template skips it), Access and lifespan, and Done.
// Create sends `templateKey` for a template and `document` for Custom, never both; the backend
// fills a template's document itself. The slug is checked here first (`siteSlugProblem`, against
// the ecosystem's sites), then by the server: a 409 `slug_taken` (a site in another of the
// workspace's ecosystems) returns to Name with the error on the slug.
//
// The site's address is built from the page's own origin, so staging shows staging's address.

import { useId, useState, useSyncExternalStore, type ReactElement, type ReactNode } from "react";
import { Bot, Clock, ExternalLink, Settings } from "lucide-react";
import {
  siteRefusalCode,
  useAdhSiteMutations,
  validateManagedSiteDocument,
  type AdhManagedSite,
  type AdhManagedSiteCreate,
  type AdhSiteLifespan,
  type AdhSiteValidationError,
  type AdhSiteVisibility,
} from "@adh-sdk/data/adh-sites";
import { useRailExitGuard } from "@adh-sdk/resource";
import { elementName, siteTemplates, type SiteDocument, type SiteTemplate } from "@adh-sdk/site-renderer";
import { StepTrack } from "@adh-sdk/ui/blocks/step-track";
import { Button } from "@adh-sdk/ui/components/button";
import { CodeSnippet } from "@adh-sdk/ui/components/code-snippet";
import {
  Dialog,
  DialogBody,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@adh-sdk/ui/components/dialog";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { fieldShellClass, Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { UnsavedChangesAlert } from "@adh-sdk/ui/components/unsaved-changes-alert";
import { cn } from "@adh-sdk/ui/lib/utils";

import { emptySiteDocument, siteElementAtPointer } from "./site-document-edit";
import { sitePushCommands } from "./site-push-commands";
import { SITE_DEFAULT_SPAN_MINUTES } from "./site-settings-form";
import { siteSlugFromTitle, siteSlugProblem } from "./site-slug";
import { spanLabel } from "./site-time";
import { SiteArranger } from "./SiteArranger";
import { SiteLifespanFields, SiteVisibilityField } from "./SiteAccessFields";
import { CUSTOM_SITE_TEMPLATE_KEY, SiteTemplateGallery } from "./SiteTemplateGallery";
import { useSitesContext } from "./sites-scope";

export interface NewSiteWizardProps {
  /** A template to start with: the wizard opens on Name with it chosen. Unknown keys are ignored. */
  initialTemplateKey?: string;
  /** The slugs of the ecosystem's sites, active, inactive and archived: the slug field refuses them. */
  takenSlugs: ReadonlySet<string>;
  /** Close before Create (Cancel, ×, Escape): back to the list. Asked first when anything was entered. */
  onClose: () => void;
  /** The site was created and the wizard is leaving for it (Settings, Open site, or closing Done). */
  onCreated: (site: AdhManagedSite) => void;
}

type Step = "start" | "name" | "arrange" | "access" | "done";

// Short labels, so the track fits on one line at the dialog's width. That Arrange is for Custom
// only is said where it matters: under the Starting point heading and the Arrange one.
const STEP_LABELS = ["Starting point", "Name", "Arrange", "Access and lifespan", "Done"] as const;
const STEP_INDEX: Record<Step, number> = { start: 0, name: 1, arrange: 2, access: 3, done: 4 };

/** Each step's heading and the line under it. */
const STEP_TEXT: Record<Exclude<Step, "done">, { title: string; description: string }> = {
  start: {
    title: "Choose a starting point",
    description:
      "Pick a template, or choose Custom to arrange the page yourself (a template skips Arrange). You can change the layout later.",
  },
  name: { title: "Name", description: "The title is shown on the page. The slug is its address." },
  arrange: {
    title: "Arrange",
    description:
      "For a Custom page: add elements from the left, order them in the middle, and set the selected one on the right.",
  },
  access: { title: "Access and lifespan", description: "Who can open the site, and how long it stays live." },
};

// One size from the first step to Done, so the dialog never resizes while it is used: wide
// enough for Arrange's three columns, and as tall as the screen allows up to 46rem. A step with
// more than fits scrolls up and down inside DialogBody; the header, track and buttons stay put.
const WIZARD_SIZE = "flex flex-col sm:h-[min(46rem,90dvh)] sm:w-[min(60rem,calc(100vw-2rem))] sm:max-w-none";

const DEFAULT_LIFESPAN: AdhSiteLifespan = {
  inactiveAfterMinutes: SITE_DEFAULT_SPAN_MINUTES,
  restartOnPush: true,
  archiveAfterMinutes: SITE_DEFAULT_SPAN_MINUTES,
};

const SLUG_TAKEN = "A site already uses that address.";

function templateOf(key: string | null | undefined): SiteTemplate | undefined {
  return key ? siteTemplates.find((template) => template.key === key) : undefined;
}

/** The page's origin, read on the client only (the server renders no address). */
function usePageOrigin(): string {
  return useSyncExternalStore(
    noSubscribe,
    () => window.location.origin,
    () => "",
  );
}
function noSubscribe(): () => void {
  return () => {};
}

/** The line on the Done step that says when the new site goes inactive. */
function lifespanNote(lifespan: AdhSiteLifespan): string {
  const { inactiveAfterMinutes, restartOnPush } = lifespan;
  if (inactiveAfterMinutes === null) return "This site stays active until you make it inactive.";
  const span = spanLabel(inactiveAfterMinutes);
  return restartOnPush
    ? `This site goes inactive ${span} after its last data push.`
    : `This site goes inactive ${span} after it was created.`;
}

export function NewSiteWizard({ initialTemplateKey, takenSlugs, onClose, onCreated }: NewSiteWizardProps): ReactElement {
  const { ecosystemId, siteHandle, navigate } = useSitesContext();
  const { create } = useAdhSiteMutations(ecosystemId);
  const origin = usePageOrigin();
  const ids = useId();

  const initialTemplate = templateOf(initialTemplateKey);
  const [step, setStep] = useState<Step>(initialTemplate ? "name" : "start");
  const [templateKey, setTemplateKey] = useState<string | null>(initialTemplate?.key ?? null);
  const [title, setTitle] = useState("");
  const [slugInput, setSlugInput] = useState<string | null>(null);
  const [description, setDescription] = useState("");
  const [document, setDocument] = useState<SiteDocument>(() => emptySiteDocument());
  const [checking, setChecking] = useState(false);
  const [faults, setFaults] = useState<{ errors: AdhSiteValidationError[]; truncated: boolean } | null>(null);
  const [checkError, setCheckError] = useState<string | null>(null);
  const [visibility, setVisibility] = useState<AdhSiteVisibility>("ecosystem");
  const [lifespan, setLifespan] = useState<AdhSiteLifespan>(DEFAULT_LIFESPAN);
  // Slugs the server said are taken in this ecosystem, which the lists did not hold yet.
  const [serverTaken, setServerTaken] = useState<ReadonlySet<string>>(() => new Set());
  const [createError, setCreateError] = useState<string | null>(null);
  const [created, setCreated] = useState<AdhManagedSite | null>(null);
  const [leaving, setLeaving] = useState(false);

  const template = templateOf(templateKey);
  const isCustom = templateKey === CUSTOM_SITE_TEMPLATE_KEY;
  const slug = slugInput ?? siteSlugFromTitle(title);
  const slugProblem =
    siteSlugProblem(slug, takenSlugs) ?? (serverTaken.has(slug) ? SLUG_TAKEN : null);
  // The address names the site's ECOSYSTEM. None is shown until the ecosystem's handle is known.
  const siteUrl = siteHandle ? `${origin}/${siteHandle}/sites/${slug}` : null;
  const host = origin.replace(/^[a-z]+:\/\//, "");

  const entered =
    title.trim() !== "" ||
    description.trim() !== "" ||
    slugInput !== null ||
    document.root.length > 0;
  // Leaving by the host's Back or breadcrumb (which unmounts the wizard) asks first, as the
  // settings and layout panes do; Cancel, × and Escape ask through `requestClose`.
  useRailExitGuard(entered && !created ? { isDirty: () => true } : null);

  function leaveFor(site: AdhManagedSite, where: "site" | "settings") {
    onCreated(site);
    navigate({ kind: where, slug: site.slug });
  }

  function requestClose() {
    if (created) leaveFor(created, "site");
    else if (entered) setLeaving(true);
    else onClose();
  }

  function next() {
    if (step === "start") setStep("name");
    else if (step === "name") setStep(isCustom ? "arrange" : "access");
    else if (step === "arrange") void checkLayout();
  }

  function back() {
    if (step === "name") setStep("start");
    else if (step === "arrange") setStep("name");
    else if (step === "access") setStep(isCustom ? "arrange" : "name");
  }

  async function checkLayout() {
    setChecking(true);
    setCheckError(null);
    try {
      const result = await validateManagedSiteDocument(ecosystemId, document);
      if (result.valid) {
        setFaults(null);
        setStep("access");
      } else {
        setFaults({ errors: result.errors ?? [], truncated: result.truncated === true });
      }
    } catch (err) {
      setCheckError(err instanceof Error ? err.message : "Couldn't check the layout.");
    } finally {
      setChecking(false);
    }
  }

  function submit() {
    const body: AdhManagedSiteCreate = { title: title.trim(), slug, visibility, lifespan };
    if (description.trim() !== "") body.description = description.trim();
    if (isCustom) body.document = document;
    else if (templateKey) body.templateKey = templateKey;
    setCreateError(null);
    create.mutate(body, {
      onSuccess: (site) => {
        setCreated(site);
        setStep("done");
      },
      onError: (err) => {
        if (siteRefusalCode(err) === "slug_taken") {
          setServerTaken((prev) => new Set(prev).add(slug));
          setStep("name");
        } else {
          setCreateError(err.message);
        }
      },
    });
  }

  const nextDisabled =
    step === "start"
      ? template === undefined
      : step === "name"
        ? title.trim() === "" || slugProblem !== null
        : step === "arrange"
          ? document.root.length === 0 || checking
          : false;

  const heading = step === "done" ? { title: "Done", description: "" } : STEP_TEXT[step];

  return (
    <>
      <Dialog
        open
        onOpenChange={(open) => {
          if (!open) requestClose();
        }}
      >
        <DialogContent sheetOnPhone className={WIZARD_SIZE}>
          <StepTrack steps={STEP_LABELS} current={STEP_INDEX[step]} className="shrink-0 pr-8" />
          <DialogHeader className="shrink-0">
            <DialogTitle>{heading.title}</DialogTitle>
            <DialogDescription>
              {step === "done" && created
                ? `${created.title} is live. Push data to it and the page updates.`
                : heading.description}
              {step === "access" && <DialogErrorText error={createError} />}
            </DialogDescription>
          </DialogHeader>

          <DialogBody>
            {step === "start" && <SiteTemplateGallery selected={templateKey} onSelect={setTemplateKey} />}

            {step === "name" && (
              <div className="flex flex-col gap-4">
                <Field label="Title" htmlFor={`${ids}-title`}>
                  <Input
                    id={`${ids}-title`}
                    value={title}
                    autoFocus
                    onChange={(e) => setTitle(e.target.value)}
                  />
                </Field>
                <Field label="Slug" htmlFor={`${ids}-slug`}>
                  <div
                    className={cn(
                      fieldShellClass,
                      "flex h-9 items-center overflow-hidden focus-within:border-apt-gold",
                      slugProblem && "border-apt-red",
                    )}
                  >
                    <span className="shrink-0 pl-3 font-mono text-xs whitespace-nowrap text-apt-text-dim">
                      {host}/{siteHandle ?? "…"}/sites/
                    </span>
                    <Input
                      id={`${ids}-slug`}
                      value={slug}
                      aria-invalid={slugProblem ? true : undefined}
                      aria-describedby={`${ids}-slug-hint`}
                      onChange={(e) => setSlugInput(e.target.value)}
                      className="h-full min-w-0 rounded-none border-0 bg-transparent pl-0.5 font-mono focus-visible:ring-0 aria-invalid:ring-0"
                    />
                  </div>
                  <div id={`${ids}-slug-hint`}>
                    {slugProblem ? (
                      <ErrorText error={slugProblem} className="text-xs" />
                    ) : (
                      <p className="text-xs text-apt-text-dim">
                        {siteUrl && (
                          <>
                            Your site will be at{" "}
                            <code className="font-mono text-apt-text-muted">{siteUrl}</code> ·{" "}
                          </>
                        )}
                        <span className="text-apt-green">✓ available</span>
                      </p>
                    )}
                  </div>
                </Field>
                <Field
                  label={
                    <>
                      Description <span className="text-apt-text-dim">(optional)</span>
                    </>
                  }
                  htmlFor={`${ids}-description`}
                >
                  <Textarea
                    id={`${ids}-description`}
                    rows={2}
                    value={description}
                    onChange={(e) => setDescription(e.target.value)}
                  />
                </Field>
              </div>
            )}

            {step === "arrange" && (
              <div className="flex flex-col gap-3">
                <SiteArranger
                  document={document}
                  disabled={checking}
                  onChange={(next) => {
                    // Read-only while the check runs, so the checked document is the one created.
                    if (checking) return;
                    setDocument(next);
                    setFaults(null);
                  }}
                />
                <ErrorText error={checkError} />
                {faults && <LayoutFaults document={document} {...faults} />}
              </div>
            )}

            {step === "access" && (
              <div className="flex flex-col gap-4">
                <div className="flex flex-col gap-1.5">
                  <span className="text-xs font-medium text-apt-text-muted">Visibility</span>
                  <SiteVisibilityField value={visibility} onChange={setVisibility} />
                </div>
                <div className="flex flex-col gap-2.5">
                  <span className="text-xs font-medium text-apt-text-muted">Lifespan</span>
                  <SiteLifespanFields value={lifespan} onChange={setLifespan} />
                </div>
              </div>
            )}

            {step === "done" && created && (
              <DoneStep
                site={created}
                // The created site's own address, as the backend answers it; null when neither it
                // nor the ecosystem's handle is known, so no half-built address is offered to copy.
                siteUrl={createdSiteUrl(origin, created, siteHandle)}
                ecosystemId={ecosystemId}
                document={isCustom ? document : (template?.document ?? emptySiteDocument())}
              />
            )}
          </DialogBody>

          <DialogFooter className="shrink-0">
            {step === "start" && (
              <>
                <Button variant="ghost" size="sm" onClick={requestClose}>
                  Cancel
                </Button>
                <Button size="sm" disabled={nextDisabled} onClick={next}>
                  Next
                </Button>
              </>
            )}
            {(step === "name" || step === "arrange") && (
              <>
                <Button variant="ghost" size="sm" onClick={back}>
                  Back
                </Button>
                <span className="grow" />
                <Button size="sm" disabled={nextDisabled} onClick={next}>
                  {checking ? "Checking…" : "Next"}
                </Button>
              </>
            )}
            {step === "access" && (
              <>
                <Button variant="ghost" size="sm" disabled={create.isPending} onClick={back}>
                  Back
                </Button>
                <span className="grow" />
                <Button size="sm" disabled={create.isPending} onClick={submit}>
                  {create.isPending ? "Creating…" : "Create site"}
                </Button>
              </>
            )}
            {step === "done" && created && (
              <>
                <Button variant="outline" size="sm" onClick={() => leaveFor(created, "settings")}>
                  <Settings aria-hidden />
                  Settings
                </Button>
                <span className="grow" />
                <Button size="sm" onClick={() => leaveFor(created, "site")}>
                  <ExternalLink aria-hidden />
                  Open site
                </Button>
              </>
            )}
          </DialogFooter>
        </DialogContent>
      </Dialog>
      <UnsavedChangesAlert open={leaving} onDiscard={onClose} onStay={() => setLeaving(false)} />
    </>
  );
}

/** The validator's faults, each named by the element its pointer lands in. */
function LayoutFaults({
  document,
  errors,
  truncated,
}: {
  document: SiteDocument;
  errors: AdhSiteValidationError[];
  truncated: boolean;
}) {
  return (
    <div role="alert" className="rounded-lg border border-apt-red/40 bg-apt-surface-2 p-3 text-sm">
      <p className="font-medium text-apt-red">The page can't be saved yet:</p>
      <ul className="mt-1.5 flex list-disc flex-col gap-1 pl-5 text-apt-text">
        {errors.map((fault, i) => {
          const id = siteElementAtPointer(document, fault.pointer);
          const type = id === null ? undefined : document.elements[id]?.type;
          const where = id === null ? "Page" : `${(type && elementName(type)) ?? type ?? id} (${id})`;
          return (
            <li key={`${i}-${fault.pointer}`}>
              <span className="font-medium">{where}:</span> {fault.message}
            </li>
          );
        })}
      </ul>
      {truncated && <p className="mt-1.5 text-xs text-apt-text-muted">More problems were found than are listed.</p>}
    </div>
  );
}

/**
 * The address of the site just created: the one the backend answered, else the one its ecosystem's
 * handle makes, else null (the backend named none and the handle is not read yet, or its read
 * failed).
 */
export function createdSiteUrl(origin: string, site: AdhManagedSite, siteHandle: string | undefined): string | null {
  if (site.address?.path) return `${origin}${site.address.path}`;
  return siteHandle ? `${origin}/${siteHandle}/sites/${site.slug}` : null;
}

/** The Done step: the site's address (when it is known), the commands that push it data, and two notes. */
function DoneStep({
  site,
  siteUrl,
  ecosystemId,
  document,
}: {
  site: AdhManagedSite;
  siteUrl: string | null;
  ecosystemId: string;
  document: SiteDocument;
}) {
  // Built from the new site alone (its ecosystem, slug and document), never a template's sample data.
  const { dataPut, logAppend } = sitePushCommands({ ecosystemId, slug: site.slug, document });
  return (
    <div className="flex flex-col gap-4">
      {siteUrl !== null && <Snippet label="Site address" code={siteUrl} />}
      <Snippet label="Set a value" code={dataPut} />
      {logAppend !== null && <Snippet label="Append a log line" code={logAppend} />}
      <div className="flex flex-col gap-1.5 text-xs text-apt-text-muted">
        <p className="flex items-start gap-1.5">
          <Bot className="mt-px size-3.5 shrink-0" aria-hidden />
          Models can do the same through MCP: the hub's MCP server has the same set-data and append-log tools.
        </p>
        <p className="flex items-start gap-1.5">
          <Clock className="mt-px size-3.5 shrink-0" aria-hidden />
          {lifespanNote(site.lifespan)}
        </p>
      </div>
    </div>
  );
}

function Snippet({ label, code }: { label: string; code: string }) {
  return (
    <div className="flex flex-col gap-1.5">
      <span className="text-xs font-medium text-apt-text-muted">{label}</span>
      <CodeSnippet code={code} wrap />
    </div>
  );
}

/** A labelled field. */
function Field({ label, htmlFor, children }: { label: ReactNode; htmlFor: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-1.5">
      <Label htmlFor={htmlFor} className="text-xs text-apt-text-muted">
        {label}
      </Label>
      {children}
    </div>
  );
}
