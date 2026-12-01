import { describe, expect, it } from "vitest";
import {
  formatBytes,
  formatCompact,
  formatCount,
  formatDuration,
  formatInterval,
  INTERVAL_UNITS,
  splitInterval,
} from "../lib/quantities";

describe("formatBytes / formatCount", () => {
  it("scales bytes binary and keeps whole bytes whole", () => {
    expect(formatBytes(0)).toBe("0 B");
    expect(formatBytes(512)).toBe("512 B");
    expect(formatBytes(2048)).toBe("2.0 KB");
    expect(formatBytes(5 * 1024 * 1024)).toBe("5.0 MB");
  });

  it("groups counts", () => {
    expect(formatCount(1234567)).toBe("1,234,567");
  });
});

describe("formatCompact", () => {
  it("shortens large counts and leaves small ones", () => {
    expect(formatCompact(340)).toBe("340");
    expect(formatCompact(1_200_000)).toBe("1.2M");
  });
});

describe("formatDuration", () => {
  it("reads milliseconds in the largest unit reached", () => {
    expect(formatDuration(0)).toBe("0 ms");
    expect(formatDuration(850)).toBe("850 ms");
    expect(formatDuration(1_200)).toBe("1.2 s");
    expect(formatDuration(270_000)).toBe("4.5 min");
    expect(formatDuration(7_200_000)).toBe("2.0 h");
  });

  // The unit is picked after rounding: a value that rounds up to a whole next unit reads in it.
  it("never shows a unit's boundary in the smaller unit", () => {
    expect(formatDuration(59_999)).toBe("1.0 min");
    expect(formatDuration(3_599_999)).toBe("1.0 h");
    expect(formatDuration(999.7)).toBe("1.0 s");
  });

  it("reads a missing duration as a dash, never `NaN ms`", () => {
    expect(formatDuration(Number.NaN)).toBe("—");
    expect(formatDuration(Number.POSITIVE_INFINITY)).toBe("—");
  });
});

describe("splitInterval / formatInterval", () => {
  it("lists the units ascending", () => {
    expect(INTERVAL_UNITS.map((u) => u.ms)).toEqual([1_000, 60_000, 3_600_000, 86_400_000]);
  });

  it("picks the largest unit that divides exactly", () => {
    expect(splitInterval(15_000)).toEqual({ amount: 15, unit: "seconds" });
    expect(splitInterval(90_000)).toEqual({ amount: 90, unit: "seconds" });
    expect(splitInterval(300_000)).toEqual({ amount: 5, unit: "minutes" });
    expect(splitInterval(3_600_000)).toEqual({ amount: 1, unit: "hours" });
    expect(splitInterval(86_400_000)).toEqual({ amount: 1, unit: "days" });
  });

  it("keeps a sub-second or zero value in seconds", () => {
    expect(splitInterval(1500)).toEqual({ amount: 1.5, unit: "seconds" });
    expect(splitInterval(0)).toEqual({ amount: 0, unit: "seconds" });
  });

  it("reads as words, singular only for exactly one", () => {
    expect(formatInterval(15_000)).toBe("15 seconds");
    expect(formatInterval(1_000)).toBe("1 second");
    expect(formatInterval(60_000)).toBe("1 minute");
    expect(formatInterval(300_000)).toBe("5 minutes");
    expect(formatInterval(3_600_000)).toBe("1 hour");
    expect(formatInterval(7_200_000)).toBe("2 hours");
    expect(formatInterval(86_400_000)).toBe("1 day");
    expect(formatInterval(172_800_000)).toBe("2 days");
    expect(formatInterval(90_000)).toBe("90 seconds");
  });

  it("falls back to ms when not a whole number of seconds", () => {
    expect(formatInterval(1500)).toBe("1500 ms");
  });

  it("reads a non-finite value as a dash", () => {
    expect(formatInterval(Number.NaN)).toBe("—");
    expect(formatInterval(Number.POSITIVE_INFINITY)).toBe("—");
  });

  it("agrees with splitInterval on the unit", () => {
    for (const ms of [1_000, 15_000, 90_000, 120_000, 3_600_000, 5_400_000, 86_400_000]) {
      const { amount, unit } = splitInterval(ms);
      const word = amount === 1 ? unit.slice(0, -1) : unit;
      expect(formatInterval(ms)).toBe(`${amount} ${word}`);
    }
  });
});
