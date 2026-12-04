// The Sites pages' time wording: how long until a timer fires, how long ago something happened, a
// site's lifespan line, and a timer span's name. Plain functions over an ISO time and `now` (epoch
// ms), so every caller passes the same clock — the feature's one ticking `now`, from the scope.

import type { AdhManagedSite } from '@adh-sdk/data/adh-sites';

const SECOND = 1000;
const MINUTE = 60 * SECOND;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

/** A duration as its largest whole unit, rounded down: `12 s`, `21 min`, `21 h`, `5 days`. */
function durationText(ms: number): string {
  const span = Math.max(0, ms);
  if (span < MINUTE) return `${Math.floor(span / SECOND)} s`;
  if (span < HOUR) return `${Math.floor(span / MINUTE)} min`;
  if (span < DAY) return `${Math.floor(span / HOUR)} h`;
  const days = Math.floor(span / DAY);
  return `${days} ${days === 1 ? 'day' : 'days'}`;
}

/**
 * How long until `iso`: `21 min`, `21 h`, `5 days`. Never below `1 min`: a timer due within the
 * minute (or already overdue, waiting on the sweep) reads `1 min`, since the clock that redraws it
 * ticks every 30 seconds and a seconds count would be stale before it was read.
 */
export function untilText(iso: string, now: number): string {
  const ms = Date.parse(iso) - now;
  return durationText(Math.max(ms, MINUTE));
}

/** How long ago `iso` was: `12 s ago`, `4 min ago`, `2 h ago`, `2 days ago`; `—` for null. */
export function agoText(iso: string | null, now: number): string {
  if (iso === null) return '—';
  return `${durationText(now - Date.parse(iso))} ago`;
}

/** How a lifespan line is drawn: muted for the next inactivity, warn for archiving, danger for deletion. */
export type SiteLifespanTone = 'muted' | 'warn' | 'danger' | 'dim';

/** A site's lifespan line and its tone. */
export interface SiteLifespanText {
  text: string;
  tone: SiteLifespanTone;
}

/** The text colour each lifespan tone is drawn in. */
export const LIFESPAN_TONE_CLASS: Readonly<Record<SiteLifespanTone, string>> = {
  muted: 'text-apt-text-muted',
  warn: 'text-apt-orange',
  danger: 'text-apt-red',
  dim: 'text-apt-text-dim',
};

/** What the sweep will do to a site next, and when. */
export type SiteSweepStep = { act: 'delete' | 'archive' | 'inactivate'; at: string };

/**
 * The next thing the sweep will do to a site, from its server-computed `schedule` (at most one is
 * set, and deletion outranks archiving outranks inactivity), or `null` when no timer runs.
 */
export function nextSweepStep(site: Pick<AdhManagedSite, 'schedule'>): SiteSweepStep | null {
  const { inactivatesAt, archivesAt, deletesAt } = site.schedule;
  if (deletesAt) return { act: 'delete', at: deletesAt };
  if (archivesAt) return { act: 'archive', at: archivesAt };
  if (inactivatesAt) return { act: 'inactivate', at: inactivatesAt };
  return null;
}

/**
 * {@link nextSweepStep} as a line: `inactive in 21 h`, `archived in 23 h`, `deletes in 5 days`, or
 * `no timer`.
 */
export function lifespanText(site: Pick<AdhManagedSite, 'schedule'>, now: number): SiteLifespanText {
  const step = nextSweepStep(site);
  if (!step) return { text: 'no timer', tone: 'dim' };
  const until = untilText(step.at, now);
  switch (step.act) {
    case 'delete':
      return { text: `deletes in ${until}`, tone: 'danger' };
    case 'archive':
      return { text: `archived in ${until}`, tone: 'warn' };
    case 'inactivate':
      return { text: `inactive in ${until}`, tone: 'muted' };
  }
}

/** What the summary line says when no timer runs, by the step the site's state would take next. */
const NO_TIMER_TEXT: Readonly<Record<AdhManagedSite['state'], string>> = {
  active: 'Never goes inactive',
  inactive: 'Never archived',
  archived: 'Never deleted',
};

/**
 * {@link nextSweepStep} as the summary line words it: `Deleted in 5 days`, `Archived in 9 h`,
 * `Goes inactive in 24 h`; with no timer, the step the site's state would take next never comes:
 * `Never goes inactive` (active), `Never archived` (inactive), `Never deleted` (archived).
 */
export function summaryLifespanText(
  site: Pick<AdhManagedSite, 'schedule' | 'state'>,
  now: number,
): SiteLifespanText {
  const step = nextSweepStep(site);
  if (!step) return { text: NO_TIMER_TEXT[site.state], tone: 'dim' };
  const until = untilText(step.at, now);
  switch (step.act) {
    case 'delete':
      return { text: `Deleted in ${until}`, tone: 'danger' };
    case 'archive':
      return { text: `Archived in ${until}`, tone: 'warn' };
    case 'inactivate':
      return { text: `Goes inactive in ${until}`, tone: 'muted' };
  }
}

/**
 * A timer span's name: `1 hour`, `6 hours`, `24 hours`, `3 days`, `7 days`, `90 minutes`. Whole
 * days past one day read in days, whole hours in hours (so a day is `24 hours`), anything else in
 * minutes. `singular` drops the plural for use as an adjective: "Restart the 24 hour timer".
 */
export function spanLabel(minutes: number, opts: { singular?: boolean } = {}): string {
  const [count, unit] =
    minutes > 24 * 60 && minutes % (24 * 60) === 0
      ? [minutes / (24 * 60), 'day']
      : minutes % 60 === 0
        ? [minutes / 60, 'hour']
        : [minutes, 'minute'];
  return `${count} ${count === 1 || opts.singular ? unit : `${unit}s`}`;
}
