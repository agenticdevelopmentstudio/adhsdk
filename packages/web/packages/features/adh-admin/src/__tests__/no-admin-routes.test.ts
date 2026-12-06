import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { describe, expect, it } from "vitest";

// adh-admin holds panes only: every admin call lives in @adh-sdk/adh-admin-api, so no source file
// of this package may name an `/api/` route. Comments are stripped first, so prose that explains a
// route is allowed; a string, template or regex literal holding `/api/` is not.

const SRC = join(__dirname, "..");

function sourceFiles(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name === "__tests__" ? [] : sourceFiles(path);
    return /\.tsx?$/.test(name) && !/\.test\.tsx?$/.test(name) ? [path] : [];
  });
}

/**
 * The source with its comments blanked out (line breaks kept, so line numbers still match). A
 * small scanner rather than a regex, so a `//` inside a string (`"https://…"`) is not mistaken for
 * a comment and a `/*` inside a string does not swallow the file.
 */
function stripComments(src: string): string {
  let out = "";
  let i = 0;
  let quote: string | null = null;
  while (i < src.length) {
    const c = src[i];
    const next = src[i + 1];
    if (quote) {
      out += c;
      if (c === "\\") {
        out += next ?? "";
        i += 2;
        continue;
      }
      if (c === quote) quote = null;
      i += 1;
      continue;
    }
    if (c === '"' || c === "'" || c === "`") {
      quote = c;
      out += c;
      i += 1;
      continue;
    }
    if (c === "/" && next === "/") {
      while (i < src.length && src[i] !== "\n") i += 1;
      continue;
    }
    if (c === "/" && next === "*") {
      i += 2;
      while (i < src.length && !(src[i] === "*" && src[i + 1] === "/")) {
        if (src[i] === "\n") out += "\n";
        i += 1;
      }
      i += 2;
      continue;
    }
    out += c;
    i += 1;
  }
  return out;
}

/** Each `file:line: text` in `files` whose comment-free source names an `/api/` route. */
function adminRouteOffenders(files: { name: string; source: string }[]): string[] {
  const hits: string[] = [];
  for (const { name, source } of files) {
    stripComments(source)
      .split("\n")
      .forEach((line, i) => {
        if (line.includes("/api/")) hits.push(`${name}:${i + 1}: ${line.trim()}`);
      });
  }
  return hits;
}

describe("adh-admin names no admin route", () => {
  it("no source file outside tests holds an /api/ literal", () => {
    const files = sourceFiles(SRC).map((path) => ({
      name: relative(SRC, path),
      source: readFileSync(path, "utf8"),
    }));
    expect(files.length).toBeGreaterThan(0);
    expect(adminRouteOffenders(files)).toEqual([]);
  });

  it("a planted `/api/` literal in a pane is reported", () => {
    const pane = [
      "// GET /api/oauth/clients is explained here, which is fine.",
      "/* and /api/ in a block comment is fine too */",
      'const url = "https://example.test/x"; // a // inside a string is not a comment',
      "const load = () => authedJson(`/api/oauth/clients/${slug}`);",
    ].join("\n");
    expect(adminRouteOffenders([{ name: "panes/Planted.tsx", source: pane }])).toEqual([
      "panes/Planted.tsx:4: const load = () => authedJson(`/api/oauth/clients/${slug}`);",
    ]);
  });
});
