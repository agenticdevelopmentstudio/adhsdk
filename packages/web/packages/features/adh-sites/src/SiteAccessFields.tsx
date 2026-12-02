"use client";

// The access and lifespan controls a site's settings and the new site wizard share: the
// visibility radios, and the lifespan switches with their spans. Each is controlled: it takes the
// wire value and hands back a new one. The card around them is the caller's.

import { useState, type ReactElement } from "react";
import { useSitesSettings, type AdhSiteLifespan, type AdhSiteVisibility } from "@adh-sdk/data/adh-sites";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Select } from "@adh-sdk/ui/components/select";
import { Switch } from "@adh-sdk/ui/components/switch";
import { SITE_DEFAULT_SPAN_MINUTES, spanOptionsFor } from "./site-settings-form";
import { spanLabel } from "./site-time";
import { useSitesContext } from "./sites-scope";

const ACCESS: ReadonlyArray<{ value: AdhSiteVisibility; label: string; hint: string }> = [
  { value: "ecosystem", label: "Ecosystem", hint: "Only members of this ecosystem can open it." },
  { value: "hub", label: "Hub", hint: "Anyone signed in to the hub can open it." },
  { value: "public", label: "Public", hint: "Anyone on the internet can open it. No sign-in." },
];

export interface SiteVisibilityFieldProps {
  value: AdhSiteVisibility;
  onChange: (value: AdhSiteVisibility) => void;
}

/** Who can open the site: Ecosystem, Hub or Public, each with a line on what it means. */
export function SiteVisibilityField({ value, onChange }: SiteVisibilityFieldProps): ReactElement {
  return (
    <RadioGroup aria-label="Access" value={value} onValueChange={(next) => onChange(next as AdhSiteVisibility)}>
      {ACCESS.map(({ value: choice, label, hint }) => (
        <label key={choice} className="flex cursor-pointer items-start gap-2.5 text-sm">
          <RadioGroupItem value={choice} className="mt-0.5" />
          <span className="flex flex-col">
            <span className="font-medium text-apt-text">{label}</span>
            <span className="text-xs text-apt-text-muted">{hint}</span>
          </span>
        </label>
      ))}
    </RadioGroup>
  );
}

export interface SiteLifespanFieldsProps {
  /** The timers; a `null` span is a timer that is off. */
  value: AdhSiteLifespan;
  onChange: (value: AdhSiteLifespan) => void;
}

/**
 * When the site goes inactive and is archived: "Make inactive after", the nested "Restart the
 * timer whenever data is pushed", "Archive after … inactive", and the line on when archived sites
 * are deleted. A timer turned off keeps its span on screen, and turning it on again restores it.
 * The selects also offer the span each timer opened with when it is none of the standard ones.
 */
export function SiteLifespanFields({ value, onChange }: SiteLifespanFieldsProps): ReactElement {
  const { ecosystemId } = useSitesContext();
  const settings = useSitesSettings(ecosystemId);
  const days = settings.data?.archivedDeleteAfterDays;
  const daysText = days === undefined ? "…" : `${days} ${days === 1 ? "day" : "days"}`;

  // The spans the timers opened with, so a non-standard one stays offered after a change.
  const [opened] = useState(() => value);
  // The span a timer shows while off, and goes back to when turned on.
  const [kept, setKept] = useState(() => ({
    inactive: value.inactiveAfterMinutes ?? SITE_DEFAULT_SPAN_MINUTES,
    archive: value.archiveAfterMinutes ?? SITE_DEFAULT_SPAN_MINUTES,
  }));

  const inactiveOn = value.inactiveAfterMinutes !== null;
  const archiveOn = value.archiveAfterMinutes !== null;
  const set = (next: Partial<AdhSiteLifespan>) => onChange({ ...value, ...next });

  return (
    <>
      <div className="flex flex-col gap-2.5 text-sm text-apt-text">
        <div className="flex flex-wrap items-center gap-2.5">
          <Switch
            aria-label="Make inactive after a time"
            checked={inactiveOn}
            onCheckedChange={(checked) => {
              if (!checked && value.inactiveAfterMinutes !== null) {
                setKept((prev) => ({ ...prev, inactive: value.inactiveAfterMinutes ?? prev.inactive }));
              }
              set({ inactiveAfterMinutes: checked ? kept.inactive : null });
            }}
          />
          <span>Make inactive after</span>
          <SpanSelect
            label="Make inactive after"
            value={value.inactiveAfterMinutes ?? kept.inactive}
            current={opened.inactiveAfterMinutes}
            disabled={!inactiveOn}
            onChange={(minutes) => set({ inactiveAfterMinutes: minutes })}
          />
        </div>
        <div className="flex items-center gap-2.5 pl-12">
          <Switch
            aria-label="Restart the timer whenever data is pushed"
            checked={value.restartOnPush}
            disabled={!inactiveOn}
            onCheckedChange={(checked) => set({ restartOnPush: checked })}
          />
          <span>Restart the timer whenever data is pushed</span>
        </div>
        <div className="flex flex-wrap items-center gap-2.5">
          <Switch
            aria-label="Archive after a time inactive"
            checked={archiveOn}
            onCheckedChange={(checked) => {
              if (!checked && value.archiveAfterMinutes !== null) {
                setKept((prev) => ({ ...prev, archive: value.archiveAfterMinutes ?? prev.archive }));
              }
              set({ archiveAfterMinutes: checked ? kept.archive : null });
            }}
          />
          <span>Archive after</span>
          <SpanSelect
            label="Archive after"
            value={value.archiveAfterMinutes ?? kept.archive}
            current={opened.archiveAfterMinutes}
            disabled={!archiveOn}
            onChange={(minutes) => set({ archiveAfterMinutes: minutes })}
          />
          <span>inactive</span>
        </div>
      </div>
      <p className="text-xs text-apt-text-muted">Archived sites are deleted after {daysText}.</p>
    </>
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
