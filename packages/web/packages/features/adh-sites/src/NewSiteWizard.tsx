"use client";

// The new site wizard: one MultiStepDialog over the sites list. Starting point (the template
// gallery), Name, Arrange (listed only while Custom is chosen), Access and lifespan, and Done.
// Create sends `templateKey` for a template and `document` for Custom, never both; the backend
// fills a template's document itself. The slug is checked here first (`siteSlugProblem`, against
// the ecosystem's sites), then by the server: a 409 `slug_taken` (a site the lists did not hold
// yet, or one the same account uses in its other personal or workspace ecosystem) takes the wizard
// back to Name with the URL field marked as an address that is taken.
//
// Arrange's elements start with starter values, and a required field the user emptied is filled
// with its starter before the layout is checked and sent (`withSiteStarters`), so there is no
// "needs the prop" list. A fault the check still finds is one line above the footer. The dialog
// takes the large size, so at 1440 by 900 or more no step scrolls its body; Arrange's columns
// scroll inside themselves instead.
//
// The site's address is built from the page's own origin, so staging shows staging's address. The
// URL field shows that origin, scheme kept, before its editable last part; Done shows the address
// as a live link with a copy button, and its Open Site action opens it in a new tab.

import { useId, useState, type ReactElement, type ReactNode } from "react";
import { Bot, Clock, ExternalLink } from "lucide-react";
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
import { MultiStepDialog } from "@adh-sdk/ui/blocks/multi-step-dialog";
import { CodeSnippet } from "@adh-sdk/ui/components/code-snippet";
import { CopyableLink } from "@adh-sdk/ui/components/copyable-link";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import type { HelpEntry } from "@adh-sdk/ui/components/help-content";
import { fieldShellClass, Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { cn } from "@adh-sdk/ui/lib/utils";

import { siteAddressUrl, siteUrlPrefix, usePageOrigin } from "./site-address";
import { openSite } from "./OpenSiteButton";
import { emptySiteDocument, siteElementAtPointer, withSiteStarters } from "./site-document-edit";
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
  /** Close before Create (Cancel, ×, Escape, or Discard): back to the list. Asked first when anything was entered. */
  onClose: () => void;
  /** The site was created and the wizard is leaving for it (Open site, Close, or any close on Done). */
  onCreated: (site: AdhManagedSite) => void;
}

type Step = "start" | "name" | "arrange" | "access" | "done";

const STEP_LABEL: Record<Step, string> = {
  start: "Starting point",
  name: "Name",
  arrange: "Arrange",
  access: "Access and lifespan",
  done: "Done",
};

/** The line under the track on each step. Access and lifespan's sections speak for themselves. */
const STEP_LINE: Partial<Record<Step, string>> = {
  start: "Pick what the page starts as. You can change the layout later in Settings.",
  name: "What the site is called and where it lives.",
  arrange: "Drag elements into the page and set what each one reads.",
};

const HELP: HelpEntry = {
  title: "New site",
  body:
    "Pick a template or Custom, name the site, arrange its page (Custom only), and choose who can open it and how long it stays live. Nothing is created until Create site; the layout, access and lifespan can all be changed later in the site's settings.",
};

const DEFAULT_LIFESPAN: AdhSiteLifespan = {
  inactiveAfterMinutes: SITE_DEFAULT_SPAN_MINUTES,
  restartOnPush: true,
  archiveAfterMinutes: SITE_DEFAULT_SPAN_MINUTES,
};

/** The URL field's line for an address the lists or the server say is taken. */
const SLUG_TAKEN = "That address is taken. Choose another.";
const SLUG_HINT = "Lower-case letters, numbers and dashes. This is the address, and the name you push data to.";

function templateOf(key: string | null | undefined): SiteTemplate | undefined {
  return key ? siteTemplates.find((template) => template.key === key) : undefined;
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

  const template = templateOf(templateKey);
  const isCustom = templateKey === CUSTOM_SITE_TEMPLATE_KEY;
  const slug = slugInput ?? siteSlugFromTitle(title);
  const slugProblem =
    siteSlugProblem(slug, takenSlugs) ?? (serverTaken.has(slug) ? SLUG_TAKEN : null);
  const createdUrl = created ? createdSiteUrl(origin, created, siteHandle) : null;

  // Arrange is listed only while Custom is chosen: a template removes it from the track and its
  // numbering, and choosing Custom again restores it.
  const steps: Step[] = ["start", "name", ...(isCustom ? (["arrange"] as const) : []), "access", "done"];

  // A template the user picked counts; one handed in by `initialTemplateKey` does not.
  const entered =
    templateKey !== (initialTemplate?.key ?? null) ||
    title.trim() !== "" ||
    description.trim() !== "" ||
    slugInput !== null ||
    document.root.length > 0;
  // Leaving by the host's Back, a rail selection or a breadcrumb (which unmount the wizard) asks
  // first; Cancel, × and Escape ask through MultiStepDialog's own guard.
  useRailExitGuard(entered && !created ? { isDirty: () => true } : null);

  function openCreated(site: AdhManagedSite) {
    onCreated(site);
    navigate({ kind: "site", slug: site.slug });
  }

  function back() {
    const i = steps.indexOf(step);
    if (i > 0) setStep(steps[i - 1]!);
    // A failed create belongs to the attempt on Access: leaving it drops the message, so a slug
    // changed on Name never returns to an error about the old one.
    setCreateError(null);
  }

  async function checkLayout() {
    setChecking(true);
    setCheckError(null);
    try {
      // A required field left empty is sent as its starter, and shown that way.
      const filled = withSiteStarters(document);
      if (filled !== document) setDocument(filled);
      const result = await validateManagedSiteDocument(ecosystemId, filled);
      if (result.valid) {
        setFaults(null);
        setStep("access");
      } else {
        setFaults({ errors: result.errors ?? [], truncated: result.truncated === true });
      }
    } catch (err) {
      setCheckError(err instanceof Error && err.message ? err.message : "Couldn't check the layout.");
    } finally {
      setChecking(false);
    }
  }

  function submit() {
    const body: AdhManagedSiteCreate = { title: title.trim(), slug, visibility, lifespan };
    if (description.trim() !== "") body.description = description.trim();
    if (isCustom) body.document = withSiteStarters(document);
    else if (templateKey) body.templateKey = templateKey;
    setCreateError(null);
    create.mutate(body, {
      onSuccess: (site) => {
        setCreated(site);
        setStep("done");
      },
      onError: (err) => {
        if (siteRefusalCode(err) === "slug_taken") {
          // Back to Name, where the URL field says the address is taken: the refusal belongs on
          // the field that fixes it, not above Access's footer.
          setServerTaken((prev) => new Set(prev).add(slug));
          setStep("name");
        } else {
          setCreateError(err.message);
        }
      },
    });
  }

  const action =
    step === "start"
      ? { label: "Next", disabled: template === undefined, onClick: () => setStep("name") }
      : step === "name"
        ? {
            label: "Next",
            disabled: title.trim() === "" || slugProblem !== null,
            onClick: () => setStep(isCustom ? "arrange" : "access"),
          }
        : step === "arrange"
          ? {
              label: checking ? "Checking…" : "Next",
              disabled: document.root.length === 0 || checking,
              onClick: () => void checkLayout(),
            }
          : step === "access"
            ? {
                label: create.isPending ? "Creating…" : "Create site",
                // A slug the server already refused is not sent again.
                disabled: slugProblem !== null,
                onClick: submit,
              }
            : {
                // Opens the public address in a new tab; the wizard stays on Done, and Close takes
                // the hub to the new site.
                label: (
                  <>
                    <ExternalLink aria-hidden />
                    Open Site
                  </>
                ),
                disabled: createdUrl === null,
                onClick: () => {
                  if (createdUrl) openSite(createdUrl);
                },
              };

  // Each step's failure, above the footer.
  const error =
    step === "arrange" ? (
      faults ? (
        layoutFaultLine(document, faults.errors, faults.truncated)
      ) : (
        checkError
      )
    ) : step === "access" ? (
      createError
    ) : null;

  return (
    <MultiStepDialog
      title={step === "done" ? "Site created" : "New site"}
      help={HELP}
      steps={steps.map((s) => STEP_LABEL[s])}
      current={steps.indexOf(step)}
      description={
        step === "done" && created ? `${created.title} is live.` : STEP_LINE[step]
      }
      error={error}
      onBack={step === "start" || step === "done" ? undefined : back}
      action={action}
      done={step === "done"}
      // The layout check counts as busy too: Back during it would let its result jump the wizard
      // forward from whatever step is showing.
      busy={create.isPending || checking}
      dirty={entered}
      discardDescription="The new site has not been created."
      size="large"
      onClose={() => {
        if (created) openCreated(created);
        else onClose();
      }}
    >
      {step === "start" && <SiteTemplateGallery selected={templateKey} onSelect={setTemplateKey} />}

      {step === "name" && (
        <div className="flex flex-col gap-4">
          <Field label="Title" htmlFor={`${ids}-title`}>
            <Input id={`${ids}-title`} value={title} autoFocus onChange={(e) => setTitle(e.target.value)} />
          </Field>
          <Field label="URL" htmlFor={`${ids}-slug`}>
            <div
              className={cn(
                fieldShellClass,
                "flex h-9 items-center overflow-hidden focus-within:border-apt-gold",
                slugProblem && "border-apt-red",
              )}
            >
              <span className="shrink-0 pl-3 font-mono text-xs whitespace-nowrap text-apt-text-dim">
                {siteUrlPrefix(origin, siteHandle)}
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
                <p className="text-xs text-apt-text-dim">{SLUG_HINT}</p>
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
        <SiteArranger
          document={document}
          disabled={checking}
          fill
          onChange={(next) => {
            // Read-only while the check runs, so the checked document is the one created.
            if (checking) return;
            setDocument(next);
            setFaults(null);
            setCheckError(null);
          }}
        />
      )}

      {step === "access" && (
        <div className="flex flex-col gap-4">
          <div className="flex flex-col gap-1.5">
            <span className="text-xs font-medium text-apt-text-muted">Access</span>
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
          // The created site's own address, as the backend answers it; null when neither it nor
          // the ecosystem's handle is known, so no half-built address is offered to copy.
          siteUrl={createdUrl}
          ecosystemId={ecosystemId}
          document={isCustom ? document : (template?.document ?? emptySiteDocument())}
        />
      )}
    </MultiStepDialog>
  );
}

/**
 * The check's faults as one line: the first, named by the element its pointer lands in, and how
 * many more there are. A missing required prop never gets here (starters fill it), so this is for
 * the faults a user can still make, such as a bad link.
 */
function layoutFaultLine(document: SiteDocument, errors: readonly AdhSiteValidationError[], truncated: boolean): string {
  const first = errors[0];
  if (!first) return "The page can't be saved yet.";
  const id = siteElementAtPointer(document, first.pointer);
  const type = id === null ? undefined : document.elements[id]?.type;
  const where = id === null ? "Page" : ((type && elementName(type)) ?? type ?? id);
  const more = errors.length - 1;
  const rest = truncated ? " (and more)" : more > 0 ? ` (and ${more} more)` : "";
  return `The page can't be saved yet: ${where}: ${first.message}${rest}`;
}

/** The address of the site just created (`siteAddressUrl`). */
export const createdSiteUrl = siteAddressUrl;

/** The Done step's line on when the new site goes inactive, and when it is archived after that. */
function LifespanLine({ lifespan }: { lifespan: AdhSiteLifespan }) {
  const { inactiveAfterMinutes, restartOnPush, archiveAfterMinutes } = lifespan;
  if (inactiveAfterMinutes === null) return <>It stays active until you make it inactive.</>;
  const span = (minutes: number) => <span className="text-apt-text">{spanLabel(minutes)}</span>;
  return (
    <>
      It goes inactive {span(inactiveAfterMinutes)} {restartOnPush ? "after the last push" : "after it was created"}
      {archiveAfterMinutes !== null ? <>, and is archived {span(archiveAfterMinutes)} after that.</> : "."}
    </>
  );
}

/** The Done step: the site's address as a live link (when it is known), the commands that push it data, and two notes. */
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
      {siteUrl !== null && (
        <div className="flex flex-col gap-1.5">
          <span className="text-xs font-medium text-apt-text-muted">Site address</span>
          <CopyableLink url={siteUrl} />
        </div>
      )}
      <Snippet label="Set a value" code={dataPut} />
      {logAppend !== null && <Snippet label="Append a log line" code={logAppend} />}
      <div className="flex flex-col gap-1.5 text-xs text-apt-text-muted">
        <p className="flex items-start gap-1.5">
          <Bot className="mt-px size-3.5 shrink-0" aria-hidden />
          A model connected through MCP can do the same with its sites tools.
        </p>
        <p className="flex items-start gap-1.5">
          <Clock className="mt-px size-3.5 shrink-0" aria-hidden />
          <span>
            <LifespanLine lifespan={site.lifespan} />
          </span>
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
