/**
 * Quantities as a person reads them: counts, bytes and durations. Plain functions so every
 * surface that shows a meter, a table cell or a chart axis reads the same figure the same way.
 */

/** Calls / tokens — a plain grouped integer. */
export function formatCount(n: number): string {
  return n.toLocaleString("en-US");
}

const BYTE_UNITS = ["B", "KB", "MB", "GB", "TB"] as const;

/** Bytes, binary-scaled. Whole bytes stay whole; anything larger gets one decimal. */
export function formatBytes(n: number): string {
  let value = n;
  let unit = 0;
  while (value >= 1024 && unit < BYTE_UNITS.length - 1) {
    value /= 1024;
    unit += 1;
  }
  const rendered = unit === 0 ? String(Math.round(value)) : value.toFixed(1);
  return [rendered, BYTE_UNITS[unit]].join(" ");
}

const COMPACT = new Intl.NumberFormat("en-US", { notation: "compact", maximumFractionDigits: 1 });

/** A count shortened for a chart axis or a dense cell: `340`, `1.2K`, `3.4M`. */
export function formatCompact(n: number): string {
  return COMPACT.format(n);
}

const DURATION_UNITS: readonly (readonly [unit: string, ms: number])[] = [
  ["h", 3_600_000],
  ["min", 60_000],
  ["s", 1_000],
];

/**
 * Milliseconds of work, in the largest unit it reaches: `850 ms`, `1.2 s`, `4.5 min`, `2.0 h`.
 * Time summed over a range runs to hours, and a bare ms count that long is unreadable.
 *
 * The unit is chosen AFTER rounding to the one decimal shown, so a value just under a unit
 * boundary reads as the larger unit (`59 999 ms` is `1.0 min`, never `60.0 s`).
 * A non-finite input (no duration to show) reads `—`, the placeholder `formatMicros` uses.
 */
export function formatDuration(ms: number): string {
  if (!Number.isFinite(ms)) return "—";
  for (const [unit, size] of DURATION_UNITS) {
    const shown = Math.round((Math.abs(ms) / size) * 10) / 10;
    if (shown >= 1) return `${(Math.sign(ms) * shown).toFixed(1)} ${unit}`;
  }
  return `${Math.round(ms)} ms`;
}

/** The units a setting's interval is edited in, ascending. */
export const INTERVAL_UNITS = [
  { unit: "seconds", ms: 1_000 },
  { unit: "minutes", ms: 60_000 },
  { unit: "hours", ms: 3_600_000 },
  { unit: "days", ms: 86_400_000 },
] as const;

export type IntervalUnit = (typeof INTERVAL_UNITS)[number]["unit"];

/**
 * An interval as the amount-plus-unit pair the settings dialog edits.
 *
 * Picks the LARGEST unit that divides `ms` exactly, so `90 000` stays `90 seconds` (1.5 minutes
 * is not a whole amount) and `120 000` is `2 minutes`. A value that is not a whole number of
 * seconds (or is 0) stays in seconds with a fractional amount (`1500` is `1.5 seconds`).
 * Negative values follow the same rules as-is.
 */
export function splitInterval(ms: number): { amount: number; unit: IntervalUnit } {
  if (Number.isInteger(ms) && ms % 1_000 === 0 && ms !== 0) {
    for (const { unit, ms: size } of [...INTERVAL_UNITS].reverse()) {
      if (ms % size === 0) return { amount: ms / size, unit };
    }
  }
  return { amount: ms / 1_000, unit: "seconds" };
}

/**
 * An interval as words, the way a setting reads (`every 15 seconds`, `1 minute`).
 *
 * This differs from `formatDuration`, which is a measurement for meters (`1.0 min`, one decimal
 * always). A setting is read as words, and the dialog edits an amount plus a unit, so the label
 * and the editor must agree on the unit: this is built on `splitInterval` so they cannot
 * disagree. Singular when the amount is exactly 1. A value that is not a whole number of seconds
 * reads as raw milliseconds (`1500 ms`). A non-finite input reads `—`, as `formatDuration` does.
 * Negative values follow the same rules as-is.
 */
export function formatInterval(ms: number): string {
  if (!Number.isFinite(ms)) return "—";
  if (!Number.isInteger(ms) || ms % 1_000 !== 0) return `${ms} ms`;
  const { amount, unit } = splitInterval(ms);
  return `${amount} ${amount === 1 ? unit.slice(0, -1) : unit}`;
}
