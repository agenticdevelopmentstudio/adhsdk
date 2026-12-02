"use client";

// A site's settings, in the detail panel at `[<slug>, "settings"]`: General, Access and Lifespan
// on the left; the Data card and the Danger zone on the right. Save sends one PATCH with only the
// changed fields (./site-settings-form.ts). Managers only: a member is told so. The Files card is
// phase 9's and is not drawn.

import { useId, useState, type ReactNode } from "react";
import { Archive, Eye, Moon, Sun, Trash2, X, type LucideIcon } from "lucide-react";
import { httpStatus } from "@adh-sdk/data";
import {
  useAdhSiteMutations,
  useManagedSite,
  useSitesSettings,
  type AdhManagedSite,
  type AdhSiteVisibility,
} from "@adh-sdk/data/adh-sites";
import { ToolbarPortal, useRailExitGuard } from "@adh-sdk/resource";
import { useDetailTitle } from "@adh-sdk/ui/blocks/detail-title";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { fieldShellClass, Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Select } from "@adh-sdk/ui/components/select";
import { Switch } from "@adh-sdk/ui/components/switch";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { UnsavedChangesAlert } from "@adh-sdk/ui/components/unsaved-changes-alert";
import { cn } from "@adh-sdk/ui/lib/utils";
import {
  formFromSite,
  patchFromForm,
  spanOptionsFor,
  type SiteSettingsForm,
  type SiteThemeChoice,
} from "./site-settings-form";
import { nextSweepStep, spanLabel, untilText } from "./site-time";
import { SiteDataSection } from "./SiteDataSection";
import { isReservedSiteSlug } from "./sites-path";
import { useSitesContext } from "./sites-scope";

export interface SiteSettingsPaneProps {
  slug: string;
}

const THEMES: ReadonlyArray<{ value: SiteThemeChoice; label: string; Icon: LucideIcon }> = [
  { value: "dark", label: "FishLamp · dark", Icon: Moon },
  { value: "light", label: "FishLamp · light", Icon: Sun },
  { value: "system", label: "Follow the visitor", Icon: Eye },
];

const ACCESS: ReadonlyArray<{ value: AdhSiteVisibility; label: string; hint: string }> = [
  { value: "ecosystem", label: "Ecosystem", hint: "Only members of this ecosystem can open it." },
  { value: "hub", label: "Hub", hint: "Anyone signed in to the hub can open it." },
  { value: "public", label: "Public", hint: "Anyone on the internet can open it. No sign-in." },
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
  const { ecosystemId, navigate } = useSitesContext();
  const site = useManagedSite(ecosystemId, slug);

  // The site first: a refetch that fails (the old slug, just after a rename) keeps the form.
  if (site.data) return <SiteSettingsEditor site={site.data} />;
  if (site.isPending) return <p className="p-6 text-sm text-apt-text-dim">Loading…</p>;
  if (httpStatus(site.error) === 404) {
    return (
      <div className="flex flex-col items-start gap-2 p-6">
        <p className="text-sm text-apt-text">This site doesn&apos;t exist.</p>
        <Button variant="link" size="sm" className="px-0" onClick={() => navigate({ kind: "list" })}>
          Back to Sites
        </Button>
      </div>
    );
  }
  return <ErrorText error={site.error?.message ?? "Couldn't load this site."} className="p-6" />;
}

/** The settings form for a loaded site. */
function SiteSettingsEditor({ site }: { site: AdhManagedSite }) {
  const { ecosystemId, owner, navigate, now } = useSitesContext();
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
  // A slug the Sites paths keep for themselves is refused here, before the save: the backend
  // refuses it too, but a site slugged `archived` could not be opened from these paths.
  const reservedSlug = patch?.slug !== undefined && isReservedSiteSlug(patch.slug);
  useRailExitGuard(dirty ? { isDirty: () => true } : null);

  const name = site.title || site.slug;
  const days = settings.data?.archivedDeleteAfterDays;
  const daysText = days === undefined ? "…" : `${days} ${days === 1 ? "day" : "days"}`;

  const errorCode = (update.error as { code?: unknown } | null)?.code;
  const savedSlugError = typeof errorCode === "string" ? SLUG_ERRORS[errorCode] : undefined;
  const slugError = reservedSlug ? SLUG_ERRORS.slug_reserved : savedSlugError;
  const formError = update.error && !savedSlugError ? update.error.message : undefined;

  const set = (next: Partial<SiteSettingsForm>) => setForm((prev) => ({ ...prev, ...next }));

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
                  agenticdeveloperhub.com/{owner}/sites/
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
            <RadioGroup
              aria-label="Access"
              value={form.visibility}
              onValueChange={(value) => set({ visibility: value as AdhSiteVisibility })}
            >
              {ACCESS.map(({ value, label, hint }) => (
                <label key={value} className="flex cursor-pointer items-start gap-2.5 text-sm">
                  <RadioGroupItem value={value} className="mt-0.5" />
                  <span className="flex flex-col">
                    <span className="font-medium text-apt-text">{label}</span>
                    <span className="text-xs text-apt-text-muted">{hint}</span>
                  </span>
                </label>
              ))}
            </RadioGroup>
          </SettingsCard>

          <SettingsCard
            title="Lifespan"
            description={`When the site goes inactive and is archived. ${lifespanSentence(site, now)}`}
          >
            <div className="flex flex-col gap-2.5 text-sm text-apt-text">
              <div className="flex flex-wrap items-center gap-2.5">
                <Switch
                  aria-label="Make inactive after a time"
                  checked={form.inactiveOn}
                  onCheckedChange={(checked) => set({ inactiveOn: checked })}
                />
                <span>Make inactive after</span>
                <SpanSelect
                  label="Make inactive after"
                  value={form.inactiveAfterMinutes}
                  current={site.lifespan.inactiveAfterMinutes}
                  disabled={!form.inactiveOn}
                  onChange={(minutes) => set({ inactiveAfterMinutes: minutes })}
                />
              </div>
              <div className="flex items-center gap-2.5 pl-12">
                <Switch
                  aria-label="Restart the timer whenever data is pushed"
                  checked={form.restartOnPush}
                  disabled={!form.inactiveOn}
                  onCheckedChange={(checked) => set({ restartOnPush: checked })}
                />
                <span>Restart the timer whenever data is pushed</span>
              </div>
              <div className="flex flex-wrap items-center gap-2.5">
                <Switch
                  aria-label="Archive after a time inactive"
                  checked={form.archiveOn}
                  onCheckedChange={(checked) => set({ archiveOn: checked })}
                />
                <span>Archive after</span>
                <SpanSelect
                  label="Archive after"
                  value={form.archiveAfterMinutes}
                  current={site.lifespan.archiveAfterMinutes}
                  disabled={!form.archiveOn}
                  onChange={(minutes) => set({ archiveAfterMinutes: minutes })}
                />
                <span>inactive</span>
              </div>
            </div>
            <p className="text-xs text-apt-text-muted">Archived sites are deleted after {daysText}.</p>
          </SettingsCard>
        </div>

        <div className="flex flex-col gap-4">
          <SiteDataSection site={site} />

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

/** A timer span select: the standard spans, plus the site's own when it is none of them. */
function SpanSelect({
  label,
  value,
  current,
  disabled,
  onChange,
}: {
  label: string;
  value: number;
  current: number | null;
  disabled: boolean;
  onChange: (minutes: number) => void;
}) {
  const options = spanOptionsFor(current);
  if (!options.includes(value)) options.push(value);
  return (
    <div className="w-32">
      <Select
        aria-label={label}
        value={String(value)}
        disabled={disabled}
        onChange={(e) => onChange(Number(e.target.value))}
        className="h-8"
      >
        {options.map((minutes) => (
          <option key={minutes} value={minutes}>
            {spanLabel(minutes)}
          </option>
        ))}
      </Select>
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
