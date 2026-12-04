import { describe, expect, it } from 'vitest';
import {
  agoText,
  LIFESPAN_TONE_CLASS,
  lifespanText,
  nextSweepStep,
  spanLabel,
  summaryLifespanText,
  untilText,
} from '../site-time';

const NOW = Date.parse('2026-12-01T12:00:00.000Z');
const SECOND = 1000;
const MINUTE = 60 * SECOND;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

const at = (offsetMs: number) => new Date(NOW + offsetMs).toISOString();
const noSchedule = { inactivatesAt: null, archivesAt: null, deletesAt: null };

describe('untilText', () => {
  it('never reads below 1 min for a future time', () => {
    expect(untilText(at(12 * SECOND), NOW)).toBe('1 min');
    expect(untilText(at(59 * SECOND), NOW)).toBe('1 min');
  });

  it('reads an overdue timer as 1 min', () => {
    expect(untilText(at(-5 * MINUTE), NOW)).toBe('1 min');
  });

  it('uses the largest whole unit, rounded down, at each boundary', () => {
    expect(untilText(at(MINUTE), NOW)).toBe('1 min');
    expect(untilText(at(21 * MINUTE + 59 * SECOND), NOW)).toBe('21 min');
    expect(untilText(at(HOUR - SECOND), NOW)).toBe('59 min');
    expect(untilText(at(HOUR), NOW)).toBe('1 h');
    expect(untilText(at(21 * HOUR + 30 * MINUTE), NOW)).toBe('21 h');
    expect(untilText(at(DAY - SECOND), NOW)).toBe('23 h');
    expect(untilText(at(DAY), NOW)).toBe('1 day');
    expect(untilText(at(5 * DAY + 23 * HOUR), NOW)).toBe('5 days');
  });
});

describe('agoText', () => {
  it('reads each unit at its boundaries', () => {
    expect(agoText(at(0), NOW)).toBe('0 s ago');
    expect(agoText(at(-12 * SECOND), NOW)).toBe('12 s ago');
    expect(agoText(at(-59 * SECOND), NOW)).toBe('59 s ago');
    expect(agoText(at(-MINUTE), NOW)).toBe('1 min ago');
    expect(agoText(at(-4 * MINUTE - 30 * SECOND), NOW)).toBe('4 min ago');
    expect(agoText(at(-HOUR), NOW)).toBe('1 h ago');
    expect(agoText(at(-2 * HOUR - 59 * MINUTE), NOW)).toBe('2 h ago');
    expect(agoText(at(-DAY), NOW)).toBe('1 day ago');
    expect(agoText(at(-2 * DAY - 5 * HOUR), NOW)).toBe('2 days ago');
  });

  it('reads a time a little in the future (clock skew) as 0 s ago', () => {
    expect(agoText(at(3 * SECOND), NOW)).toBe('0 s ago');
  });

  it('reads null as a dash', () => {
    expect(agoText(null, NOW)).toBe('—');
  });
});

describe('lifespanText', () => {
  it('is muted for the next inactivity', () => {
    expect(lifespanText({ schedule: { ...noSchedule, inactivatesAt: at(21 * HOUR) } }, NOW)).toEqual({
      text: 'inactive in 21 h',
      tone: 'muted',
    });
  });

  it('warns for archiving', () => {
    expect(lifespanText({ schedule: { ...noSchedule, archivesAt: at(23 * HOUR) } }, NOW)).toEqual({
      text: 'archived in 23 h',
      tone: 'warn',
    });
  });

  it('is danger for deletion', () => {
    expect(lifespanText({ schedule: { ...noSchedule, deletesAt: at(5 * DAY) } }, NOW)).toEqual({
      text: 'deletes in 5 days',
      tone: 'danger',
    });
  });

  it('is dim with no timer', () => {
    expect(lifespanText({ schedule: noSchedule }, NOW)).toEqual({ text: 'no timer', tone: 'dim' });
  });
});

describe('spanLabel', () => {
  it('names each offered span', () => {
    expect(spanLabel(60)).toBe('1 hour');
    expect(spanLabel(360)).toBe('6 hours');
    expect(spanLabel(1440)).toBe('24 hours');
    expect(spanLabel(4320)).toBe('3 days');
    expect(spanLabel(10080)).toBe('7 days');
    expect(spanLabel(43200)).toBe('30 days');
  });

  it('names an off-list span in minutes', () => {
    expect(spanLabel(90)).toBe('90 minutes');
    expect(spanLabel(1)).toBe('1 minute');
  });

  it('drops the plural when singular', () => {
    expect(spanLabel(1440, { singular: true })).toBe('24 hour');
    expect(spanLabel(10080, { singular: true })).toBe('7 day');
    expect(spanLabel(60, { singular: true })).toBe('1 hour');
  });
});

// adh-sites-030: the one branch lifespanText and the settings pane's Lifespan sentence share.
describe('nextSweepStep', () => {
  it('puts deletion before archiving', () => {
    const deletesAt = at(5 * DAY);
    expect(nextSweepStep({ schedule: { ...noSchedule, deletesAt, archivesAt: at(HOUR) } })).toEqual({
      act: 'delete',
      at: deletesAt,
    });
  });

  it('puts archiving before inactivity', () => {
    const archivesAt = at(23 * HOUR);
    expect(
      nextSweepStep({ schedule: { ...noSchedule, archivesAt, inactivatesAt: at(HOUR) } }),
    ).toEqual({ act: 'archive', at: archivesAt });
  });

  it('reads inactivity when only that timer runs', () => {
    const inactivatesAt = at(21 * HOUR);
    expect(nextSweepStep({ schedule: { ...noSchedule, inactivatesAt } })).toEqual({
      act: 'inactivate',
      at: inactivatesAt,
    });
  });

  it('is null with no timer', () => {
    expect(nextSweepStep({ schedule: noSchedule })).toBeNull();
  });

  it('drives lifespanText: deletion outranks archiving in the line too', () => {
    expect(
      lifespanText({ schedule: { ...noSchedule, deletesAt: at(5 * DAY), archivesAt: at(HOUR) } }, NOW),
    ).toEqual({ text: 'deletes in 5 days', tone: 'danger' });
  });
});

describe('summaryLifespanText', () => {
  it('words each timer for the summary line', () => {
    expect(summaryLifespanText({ state: 'active', schedule: { ...noSchedule, inactivatesAt: at(21 * HOUR) } }, NOW)).toEqual({
      text: 'Goes inactive in 21 h',
      tone: 'muted',
    });
    expect(summaryLifespanText({ state: 'inactive', schedule: { ...noSchedule, archivesAt: at(9 * HOUR) } }, NOW)).toEqual({
      text: 'Archived in 9 h',
      tone: 'warn',
    });
    expect(summaryLifespanText({ state: 'archived', schedule: { ...noSchedule, deletesAt: at(5 * DAY) } }, NOW)).toEqual({
      text: 'Deleted in 5 days',
      tone: 'danger',
    });
  });

  it('with no timer, names the step the site state would take next', () => {
    expect(summaryLifespanText({ state: 'active', schedule: noSchedule }, NOW)).toEqual({
      text: 'Never goes inactive',
      tone: 'dim',
    });
    expect(summaryLifespanText({ state: 'inactive', schedule: noSchedule }, NOW)).toEqual({
      text: 'Never archived',
      tone: 'dim',
    });
    expect(summaryLifespanText({ state: 'archived', schedule: noSchedule }, NOW)).toEqual({
      text: 'Never deleted',
      tone: 'dim',
    });
  });
});

describe('LIFESPAN_TONE_CLASS', () => {
  it('gives each tone its text colour', () => {
    expect(LIFESPAN_TONE_CLASS).toEqual({
      muted: 'text-apt-text-muted',
      warn: 'text-apt-orange',
      danger: 'text-apt-red',
      dim: 'text-apt-text-dim',
    });
  });

  it('has a class for every tone lifespanText returns', () => {
    const schedules = [
      noSchedule,
      { ...noSchedule, inactivatesAt: at(HOUR) },
      { ...noSchedule, archivesAt: at(HOUR) },
      { ...noSchedule, deletesAt: at(HOUR) },
    ];
    for (const schedule of schedules) {
      expect(LIFESPAN_TONE_CLASS[lifespanText({ schedule }, NOW).tone]).toMatch(/^text-apt-/);
    }
  });
});
