"use client";

// A site's settings, in the detail panel at `[<slug>, "settings"]`: General, Access and Lifespan
// on the left; Layout and the Danger zone on the right. Save sends one PATCH with only the
// changed fields (./site-settings-form.ts). Managers only: a member is told so. The Access and
// Lifespan controls are ./SiteAccessFields.tsx, shared with the new site wizard. A site's data
// and files are its own topics (./SiteDataPane.tsx, ./SiteFilesPane.tsx).

import { useId, useState, type ReactNode } from "react";
import { Archive, Eye, LayoutTemplate, Moon, Sun, Trash2, X, type LucideIcon } from "lucide-react";
import { httpStatus } from "@adh-sdk/data";
import {
  useAdhSiteMutations,
  useManagedSite,
  useSitesSettings,
  type AdhManagedSite,
  type AdhSiteLifespan,
} from "@adh-sdk/data/adh-sites";
import { ToolbarPortal, useRailExitGuard } from "@adh-sdk/resource";
import { TableSkeleton } from "@adh-sdk/ui/blocks";
import { useDetailTitle } from "@adh-sdk/ui/blocks/detail-title";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { fieldShellClass, Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { UnsavedChangesAlert } from "@adh-sdk/ui/components/unsaved-changes-alert";
import { cn } from "@adh-sdk/ui/lib/utils";
import {
  formFromSite,
  patchFromForm,
  type SiteSettingsForm,
  type SiteThemeChoice,
} from "./site-settings-form";
import { nextSweepStep, untilText } from "./site-time";
import { SiteLifespanFields, SiteVisibilityField } from "./SiteAccessFields";
import { RESERVED_SITE_SLUG_SET } from "./site-slug";
import { PaneReadError } from "./site-pane-parts";
import { useSitesContext } from "./sites-scope";
import { MissingSite } from "./SiteViewPane";

export interface SiteSettingsPaneProps {
  slug: string;
}

const THEMES: ReadonlyArray<{ value: SiteThemeChoice; label: string; Icon: LucideIcon }> = [
  { value: "dark", label: "FishLamp · dark", Icon: Moon },
  { value: "light", label: "FishLamp · light", Icon: Sun },
  { value: "system", label: "Follow the visitor", Icon: Eye },
];

/** The slug refusals that belong under the slug field rather than above the form. */
const SLUG_ERRORS: Readonly<Record<string, string>> = {
  slug_taken: "Another site already uses this slug. Choose another.",
  slug_reserved: "This slug is reserved. Choose another.",
};

/** A site's settings. A member sees why they cannot change them. */
export function SiteSettingsPane({ slug }: SiteSettingsPaneProps) {
  const { canManage } = useSitesContext();
  if (!canManage) {
    return (
      <p className="p-6 text-sm text-apt-text-muted">
        Only people who manage this workspace can change a site&apos;s settings.
      </p>
    );
  }
  return <ManagedSiteSettings slug={slug} />;
}

/** Reads the site, then draws its form. */
function ManagedSiteSettings({ slug }: SiteSettingsPaneProps) {
  const { ecosystemId } = useSitesContext();
  const site = useManagedSite(ecosystemId, slug);

  // The site first: a refetch that fails (the old slug, just after a rename) keeps the form.
  if (site.data) return <SiteSettingsEditor site={site.data} />;
  if (site.isPending) return <TableSkeleton label="Loading the settings" className="m-6" />;
  if (httpStatus(site.error) === 404) return <MissingSite />;
  return (
    <PaneReadError title="Couldn't load this site" error={site.error?.message} onRetry={() => void site.refetch()} />
  );
}

/** The settings form for a loaded site. */
function SiteSettingsEditor({ site }: { site: AdhManagedSite }) {
  const { ecosystemId, siteHandle, navigate, now } = useSitesContext();
  const settings = useSitesSettings(ecosystemId);
  const { update, setState, remove } = useAdhSiteMutations(ecosystemId);
  const ids = useId();

  // The site the form was seeded from. The patch is diffed against it, not the latest read, so a
  // background refetch that brings someone else's change can't turn an untouched field into an
  // edit that would revert it.
  const [seed, setSeed] = useState<AdhManagedSite>(site);
  const [form, setForm] = useState<SiteSettingsForm>(() => formFromSite(site));
  const [confirm, setConfirm] = useState<"archive" | "delete" | null>(null);
  const [leaving, setLeaving] = useState(false);

  const reseed = (from: AdhManagedSite) => {
    setSeed(from);
    setForm(formFromSite(from));
  };

  const patch = patchFromForm(seed, form);
  const dirty = patch !== undefined;
  // A reserved slug is refused here, before the save, against the same list as the new site
  // wizard: the backend's whole `RESERVED_SITE_SLUGS` (./site-slug.ts), not only the path
  // grammar's `archived` and `new`, so a rename to `catalog` is not sent to a certain 422.
  const reservedSlug = patch?.slug !== undefined && RESERVED_SITE_SLUG_SET.has(patch.slug);
  useRailExitGuard(dirty ? { isDirty: () => true } : null);

  const name = site.title || site.slug;
  const days = settings.data?.archivedDeleteAfterDays;
  const daysText = days === undefined ? "…" : `${days} ${days === 1 ? "day" : "days"}`;

  const errorCode = (update.error as { code?: unknown } | null)?.code;
  const savedSlugError = typeof errorCode === "string" ? SLUG_ERRORS[errorCode] : undefined;
  const slugError = reservedSlug ? SLUG_ERRORS.slug_reserved : savedSlugError;
  const formError = update.error && !savedSlugError ? update.error.message : undefined;

  const set = (next: Partial<SiteSettingsForm>) => setForm((prev) => ({ ...prev, ...next }));

  // The form keeps a timer's span while it is off; the shared fields speak the wire's `null`.
  const lifespan: AdhSiteLifespan = {
    inactiveAfterMinutes: form.inactiveOn ? form.inactiveAfterMinutes : null,
    restartOnPush: form.restartOnPush,
    archiveAfterMinutes: form.archiveOn ? form.archiveAfterMinutes : null,
  };
  const setLifespan = (next: AdhSiteLifespan) =>
    setForm((prev) => ({
      ...prev,
      inactiveOn: next.inactiveAfterMinutes !== null,
      inactiveAfterMinutes: next.inactiveAfterMinutes ?? prev.inactiveAfterMinutes,
      restartOnPush: next.restartOnPush,
      archiveOn: next.archiveAfterMinutes !== null,
      archiveAfterMinutes: next.archiveAfterMinutes ?? prev.archiveAfterMinutes,
    }));

  function save() {
    if (!patch || reservedSlug) return;
    update.mutate(
      { slug: site.slug, patch },
      {
        onSuccess: (saved) => {
          // Re-seed from what the backend stored, so a value it normalised leaves the form clean.
          reseed(saved);
          if (saved.slug !== site.slug) navigate({ kind: "settings", slug: saved.slug });
        },
      },
    );
  }

  function discard() {
    update.reset();
    reseed(site);
  }

  function close() {
    if (dirty) setLeaving(true);
    else navigate({ kind: "site", slug: site.slug });
  }

  const titleNode = (
    <span className="flex min-w-0 items-center gap-2">
      <span className="truncate">{name} · Settings</span>
      <Button variant="outline" size="xs" onClick={close}>
        <X aria-hidden />
        Close settings
      </Button>
    </span>
  );
  const title = useDetailTitle(titleNode);

  return (
    <div className="flex flex-col gap-4 p-6">
      {title.portal}
      {!title.hoisted && <h2 className="text-lg font-semibold text-apt-text">{titleNode}</h2>}

      <ToolbarPortal>
        <div className="flex items-center justify-end gap-2">
          <Button variant="ghost" size="xs" disabled={!dirty || update.isPending} onClick={discard}>
            Discard
          </Button>
          <Button size="xs" disabled={!dirty || reservedSlug || update.isPending} onClick={save}>
            Save changes
          </Button>
        </div>
      </ToolbarPortal>

      <ErrorText error={formError} />

      <div className="grid gap-4 lg:grid-cols-2">
        <div className="flex flex-col gap-4">
          <SettingsCard title="General" description="How the site is named and how it looks.">
            <Field label="Title" htmlFor={`${ids}-title`}>
              <Input id={`${ids}-title`} value={form.title} onChange={(e) => set({ title: e.target.value })} />
            </Field>
            <Field label="Slug" htmlFor={`${ids}-slug`}>
              <div
                className={cn(
                  fieldShellClass,
                  "flex h-9 items-center overflow-hidden focus-within:border-apt-gold",
                  slugError && "border-apt-red",
                )}
              >
                <span className="shrink-0 pl-3 font-mono text-xs whitespace-nowrap text-apt-text-dim">
                  agenticdeveloperhub.com/{site.address?.ecosystem ?? siteHandle ?? "…"}/sites/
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
                Changing the slug changes the address. The old one stops working.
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
                className="grid grid-cols-3 gap-2"
              >
                {THEMES.map(({ value, label, Icon }) => (
                  <label
                    key={value}
                    className="flex cursor-pointer items-center gap-2 rounded-lg border border-apt-border p-2.5 text-xs text-apt-text has-[[data-checked]]:border-apt-gold has-[[data-checked]]:bg-apt-surface-2"
                  >
                    <RadioGroupItem value={value} />
                    <Icon className="size-3.5 shrink-0 text-apt-text-muted" aria-hidden />
                    <span className="min-w-0">{label}</span>
                  </label>
                ))}
              </RadioGroup>
            </Field>
          </SettingsCard>

          <SettingsCard title="Access" description="Who can open the site.">
            <SiteVisibilityField value={form.visibility} onChange={(visibility) => set({ visibility })} />
          </SettingsCard>

          <SettingsCard
            title="Lifespan"
            description={`When the site goes inactive and is archived. ${lifespanSentence(site, now)}`}
          >
            <SiteLifespanFields value={lifespan} onChange={setLifespan} />
          </SettingsCard>
        </div>

        <div className="flex flex-col gap-4">
          {/* The site's button bar no longer carries Edit layout: until the settings dialog has its
              Layout section, the layout view is opened from here. */}
          <SettingsCard title="Layout" description="The elements the page draws, and their order.">
            <div>
              <Button variant="outline" size="sm" onClick={() => navigate({ kind: "layout", slug: site.slug })}>
                <LayoutTemplate aria-hidden />
                Edit layout
              </Button>
            </div>
          </SettingsCard>

          <section className="flex flex-col gap-3 rounded-xl border border-apt-red/40 bg-apt-bg p-4">
            <h3 className="text-sm font-semibold text-apt-red">Danger zone</h3>
            <ErrorText error={setState.error?.message} className="text-xs" />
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
                <Archive aria-hidden />
                Archive
              </Button>
            </DangerRow>
            <DangerRow
              title="Delete this site"
              description="Removes the page, its data, its logs and its files now. This cannot be undone."
            >
              <Button
                variant="destructive"
                size="sm"
                onClick={() => {
                  remove.reset();
                  setConfirm("delete");
                }}
              >
                <Trash2 aria-hidden />
                Delete
              </Button>
            </DangerRow>
          </section>
        </div>
      </div>

      <AlertModal
        open={confirm === "archive"}
        destructive
        title={`Archive “${name}”?`}
        description={`It stops serving and refuses data. You can activate it again for ${daysText}.`}
        confirmLabel="Archive"
        cancelLabel="Cancel"
        busy={setState.isPending}
        onConfirm={() => {
          setState.mutate({ slug: site.slug, state: "archived" }, { onSettled: () => setConfirm(null) });
        }}
        onCancel={() => setConfirm(null)}
      />
      <AlertModal
        open={confirm === "delete"}
        destructive
        title={`Delete “${name}”?`}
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
          remove.mutate(
            { slug: site.slug },
            {
              onSuccess: () => {
                setConfirm(null);
                navigate({ kind: "list" });
              },
            },
          );
        }}
        onCancel={() => {
          setConfirm(null);
          remove.reset();
        }}
      />
      <UnsavedChangesAlert
        open={leaving}
        onDiscard={() => {
          setLeaving(false);
          navigate({ kind: "site", slug: site.slug });
        }}
        onStay={() => setLeaving(false)}
      />
    </div>
  );
}

/** The Lifespan card's line on what the sweep does next. */
function lifespanSentence(site: AdhManagedSite, now: number): string {
  const step = nextSweepStep(site);
  if (!step) return "No timer is running.";
  const until = untilText(step.at, now);
  switch (step.act) {
    case "delete":
      return `It will be deleted in ${until}.`;
    case "archive":
      return `It will be archived in ${until}.`;
    case "inactivate":
      return `It now goes inactive in ${until}.`;
  }
}

/** One settings card: its heading, a line on what it holds, and its fields. */
function SettingsCard({
  title,
  description,
  children,
}: {
  title: string;
  description: string;
  children: ReactNode;
}) {
  return (
    <section className="flex flex-col gap-3 rounded-xl border border-apt-border bg-apt-bg p-4">
      <div>
        <h3 className="text-sm font-semibold text-apt-text">{title}</h3>
        <p className="text-xs text-apt-text-muted">{description}</p>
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
