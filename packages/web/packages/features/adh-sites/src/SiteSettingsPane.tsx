"use client";

// A site's Settings topic, at `[<slug>, "settings"]`: "Settings (<name>)" over the topic's button
// bar (Open Site, then Cancel and Save), then one scrolling details pane of cards: General, Access,
// Lifespan and, last, Danger zone. General, Access and Lifespan are one draft that Save sends as
// one PATCH (./site-settings-form.ts); the layout is not part of it (it is the Design topic's). The
// Danger zone acts at once, after a confirmation, and is not part of Save. It draws at once from
// the site's list row. Managers only: a member at this path sees the page.

import { useId, useState, type ReactElement, type ReactNode } from "react";
import { Eye, Moon, Sun, type LucideIcon } from "lucide-react";
import { isNotFound } from "@adh-sdk/data";
import {
  siteRefusalCode,
  useAdhSiteMutations,
  useManagedSite,
  useSitesSettings,
  type AdhManagedSite,
} from "@adh-sdk/data/adh-sites";
import { useRailExitGuard } from "@adh-sdk/resource";
import { ButtonBar, TableSkeleton } from "@adh-sdk/ui/blocks";
import { TypedConfirmDialog } from "@adh-sdk/ui/blocks/typed-confirm-dialog";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@adh-sdk/ui/components/card";
import { CopyableLink } from "@adh-sdk/ui/components/copyable-link";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { fieldShellClass, Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { cn } from "@adh-sdk/ui/lib/utils";
import {
  formFromSite,
  formWithLifespan,
  lifespanFromForm,
  patchFromForm,
  type SiteSettingsForm,
  type SiteThemeChoice,
} from "./site-settings-form";
import { nextSweepStep, untilText } from "./site-time";
import { SiteLifespanFields, SiteVisibilityField } from "./SiteAccessFields";
import { RESERVED_SITE_SLUG_SET } from "./site-slug";
import { siteAddressUrl, siteUrlPrefix, usePageOrigin } from "./site-address";
import { siteDisplayName } from "./site-badges";
import { OpenSiteButton } from "./OpenSiteButton";
import { PaneReadError } from "./site-pane-parts";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { MissingSite } from "./SiteViewPane";
import { useSitesContext } from "./sites-scope";

export interface SiteSettingsPaneProps {
  slug: string;
}

/** The cards of the Settings topic, in the order they are drawn: Danger zone last. */
export const SITE_SETTINGS_CARDS = ["General", "Access", "Lifespan", "Danger zone"] as const;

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

/** The slug refusals that belong under the slug field rather than in the bar. */
const SLUG_ERRORS: Readonly<Record<string, string>> = {
  slug_taken: "Another site already uses this slug. Choose another.",
  slug_reserved: "This slug is reserved. Choose another.",
};

/** The form the pane edits: the site's settings with no layout draft, so Save never sends one. */
function settingsFormOf(site: AdhManagedSite): SiteSettingsForm {
  return { ...formFromSite(site), document: null };
}

/** The Lifespan card's line on what the sweep does next. */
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

/** A site's Settings topic. */
export function SiteSettingsPane({ slug }: SiteSettingsPaneProps): ReactElement {
  const { ecosystemId } = useSitesContext();
  const query = useManagedSite(ecosystemId, slug, { frameFromList: true });
  const site = query.data;
  if (query.isError && isNotFound(query.error)) {
    return (
      <SiteTopicFrame title={siteTopicTitle("Settings", slug)}>
        <MissingSite />
      </SiteTopicFrame>
    );
  }
  if (!site) {
    return (
      <SiteTopicFrame title={siteTopicTitle("Settings", slug)}>
        {query.isError ? (
          <PaneReadError
            title="Couldn't load this site"
            error={query.error.message}
            onRetry={() => void query.refetch()}
          />
        ) : (
          <TableSkeleton label="Loading the settings" />
        )}
      </SiteTopicFrame>
    );
  }
  return <SiteSettingsEditor site={site} />;
}

/** The Settings topic of a site known at least from its list row. */
function SiteSettingsEditor({ site }: { site: AdhManagedSite }): ReactElement {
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
  const [form, setForm] = useState<SiteSettingsForm>(() => settingsFormOf(site));
  const [confirm, setConfirm] = useState<"archive" | "delete" | null>(null);

  const patch = patchFromForm(seed, form);
  const dirty = patch !== undefined;
  useRailExitGuard(dirty ? { isDirty: () => true } : null);

  const name = siteDisplayName(site);
  const days = settings.data?.archivedDeleteAfterDays;
  const daysText = days === undefined ? "…" : `${days} ${days === 1 ? "day" : "days"}`;

  // A reserved slug is refused here, against the same list as the new site wizard: the backend's
  // whole `RESERVED_SITE_SLUGS` (./site-slug.ts), so a rename to `catalog` is not sent to a 422.
  const reservedSlug = patch?.slug !== undefined && RESERVED_SITE_SLUG_SET.has(patch.slug);
  const savedSlugError = SLUG_ERRORS[siteRefusalCode(update.error) ?? ""];
  const slugError = reservedSlug ? SLUG_ERRORS.slug_reserved : savedSlugError;
  const saveError = update.error && !savedSlugError ? update.error.message : undefined;

  const set = (next: Partial<SiteSettingsForm>) => setForm((prev) => ({ ...prev, ...next }));

  function discard() {
    update.reset();
    setForm(settingsFormOf(seed));
  }

  function save() {
    if (!patch || update.isPending || reservedSlug) return;
    update.reset();
    update.mutate(
      { slug: seed.slug, patch },
      {
        onSuccess: (saved) => {
          setSeed(saved);
          setForm(settingsFormOf(saved));
          if (saved.slug !== seed.slug) navigate({ kind: "settings", slug: saved.slug });
        },
      },
    );
  }

  const bar = (
    <ButtonBar
      ariaLabel="Settings actions"
      leading={<OpenSiteButton url={siteUrl} />}
      showCreate={false}
      showDelete={false}
      actions={{
        onCancel: discard,
        canCancel: dirty,
        onSave: save,
        canSave: dirty && !reservedSlug,
        saving: update.isPending,
      }}
    />
  );

  return (
    <SiteTopicFrame title={siteTopicTitle("Settings", name)} bar={bar}>
      <ErrorText error={saveError} className="text-xs" />
      <SettingsCard title="General" line="How the site is named and how it looks.">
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
      </SettingsCard>

      <SettingsCard title="Access" line="Who can open the site.">
        <SiteVisibilityField value={form.visibility} onChange={(visibility) => set({ visibility })} />
      </SettingsCard>

      <SettingsCard
        title="Lifespan"
        line={`When the site goes inactive and when it is archived. ${lifespanSentence(site, now)}`}
      >
        <SiteLifespanFields
          value={lifespanFromForm(form)}
          onChange={(next) => setForm((prev) => formWithLifespan(prev, next))}
        />
      </SettingsCard>

      <SettingsCard
        title="Danger zone"
        line="These act at once, after a confirmation. They are not part of Save."
        danger
      >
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
      </SettingsCard>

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
                // Unsaved edits keep the pane on the archived site, so leaving still passes the
                // guard; with none, the site has left the live list, so go there.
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
    </SiteTopicFrame>
  );
}

/** One card of the pane: its title, its line, and its fields. */
function SettingsCard({
  title,
  line,
  danger,
  children,
}: {
  title: string;
  line: string;
  danger?: boolean;
  children: ReactNode;
}) {
  return (
    <Card
      role="region"
      aria-label={title}
      data-settings-card={title}
      className={cn("gap-4 py-5", danger && "border-apt-red/40")}
    >
      <CardHeader className="px-5">
        <CardTitle className={cn("text-sm", danger && "text-apt-red")}>{title}</CardTitle>
        <CardDescription className="text-xs">{line}</CardDescription>
      </CardHeader>
      <CardContent className="flex flex-col gap-4 px-5">{children}</CardContent>
    </Card>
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
