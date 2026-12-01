/**
 * Site tones onto the family's: the one table every adapter reads, so a `badge`, a `callout` and a
 * `status-pill` paint the same tone the same way.
 */
import type { Tone } from '@adh-sdk/ui/lib/tone';
import { siteCatalog, type SiteTone } from './catalog';

/** Each site tone's family tone. */
export const SITE_TONE_TO_FAMILY: Readonly<Record<SiteTone, Tone>> = Object.freeze({
  neutral: 'neutral',
  info: 'blue',
  success: 'success',
  warning: 'orange',
  danger: 'error',
});

/**
 * A status word's site tone: looked up lower-cased in `extra` (a status pill's own `tones`), then
 * in the catalog's `rules.statusPillTones`, and `neutral` when neither knows it.
 */
export function siteStatusTone(
  status: string,
  extra?: Readonly<Record<string, SiteTone>> | null,
): SiteTone {
  const key = status.toLowerCase();
  if (extra) {
    for (const [word, tone] of Object.entries(extra)) {
      if (word.toLowerCase() === key) return tone;
    }
  }
  const tones = siteCatalog.rules.statusPillTones;
  return Object.hasOwn(tones, key) ? tones[key]! : 'neutral';
}
