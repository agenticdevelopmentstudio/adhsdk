import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { describe, expect, it } from "vitest";

// Sync table enrolment lives in the hub, under the ecosystem. The console's Sync pane and the
// page it had at /sync are gone, and this scan keeps them gone: no source file of the package may
// bring back the pane or point at the old address.
//
// The scan matches the exact name `SyncPane` and the `/sync` route, never the word "sync": the
// AI providers' key sync (`llm-providers/SyncPanel.tsx`, `llm-providers/sync-format.ts`, the
// `llm-sync-*` query keys) is a different thing and stays.

const SRC = join(__dirname, "..");

function sourceFiles(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name === "__tests__" ? [] : sourceFiles(path);
    return /\.tsx?$/.test(name) && !/\.test\.tsx?$/.test(name) ? [path] : [];
  });
}

/** The name as a whole word: `SyncPane`, not `SyncPanel`. */
const SYNC_PANE = /\bSyncPane\b/;

/** The `/sync` route as a path of its own: `/sync`, `/sync/x`, `"/sync"`, `` `/sync` ``. Not a
 *  segment further down another path (`/ecosystems/sync`), not a relative import
 *  (`./sync-format`), and not a longer segment (`/sync-tables`, `/sync_tables`, `/syncing`). */
const SYNC_ROUTE = /(?<![\w.-])\/sync(?![\w-])/;

function offenders(pattern: RegExp): string[] {
  const hits: string[] = [];
  for (const file of sourceFiles(SRC)) {
    readFileSync(file, "utf8")
      .split("\n")
      .forEach((line, i) => {
        if (pattern.test(line)) hits.push(`${relative(SRC, file)}:${i + 1}: ${line.trim()}`);
      });
  }
  return hits;
}

describe("the console has no sync pane", () => {
  it("scans the package's sources, and only its sources", () => {
    // A scan that finds no files would pass on anything, so it must see the package.
    const files = sourceFiles(SRC).map((f) => relative(SRC, f));
    expect(files.length).toBeGreaterThan(20);
    expect(files).toContain("index.ts");
    expect(files).toContain("adminTopics.ts");
    expect(files.some((f) => f.includes("__tests__") || /\.test\.tsx?$/.test(f))).toBe(false);
  });

  it("the patterns match what they are meant to, and not the AI providers' sync", () => {
    expect(SYNC_PANE.test("export { SyncPane } from './panes/SyncPane';")).toBe(true);
    expect(SYNC_PANE.test("<SyncPanel />")).toBe(false);
    expect(SYNC_ROUTE.test('router.push("/sync")')).toBe(true);
    expect(SYNC_ROUTE.test("<Link href='/sync/tables'>")).toBe(true);
    expect(SYNC_ROUTE.test("a path under none (`/sync`)")).toBe(true);
    expect(SYNC_ROUTE.test('import { parse } from "./sync-format";')).toBe(false);
    expect(SYNC_ROUTE.test('"/api/v1/ecosystems/eco-1/sync_tables"')).toBe(false);
    expect(SYNC_ROUTE.test('"/ecosystem/sync-tables"')).toBe(false);
    expect(SYNC_ROUTE.test('["llm-sync-status"]')).toBe(false);
  });

  // 4.1.4
  it("no source file of @adh-sdk/adh-admin defines, imports or names SyncPane", () => {
    expect(offenders(SYNC_PANE)).toEqual([]);
    expect(sourceFiles(SRC).map((f) => relative(SRC, f))).not.toContain(join("panes", "SyncPane.tsx"));
  });

  // 4.1.8 (the SDK's half)
  it("no source file of @adh-sdk/adh-admin points at /sync", () => {
    expect(offenders(SYNC_ROUTE)).toEqual([]);
  });
});
