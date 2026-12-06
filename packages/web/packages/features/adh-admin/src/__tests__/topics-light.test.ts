import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

// The admin site's server build reads adh-admin's topic table, so the table must stay light: an
// import of the client (its hooks, react-query) would drag the whole client into that build.
// adminTopics.ts may import lucide-react and nothing else. The console's client slug, which once
// lived beside the topics, has its one home in adh-admin-api's client-slug.ts, which imports
// nothing at all, so a caller that needs only the slug takes nothing else with it.

const TOPICS = join(__dirname, "..", "adminTopics.ts");
const CLIENT_SLUG = join(__dirname, "..", "..", "..", "..", "adh-admin-api", "src", "client-slug.ts");

/** Every module specifier a file imports or re-exports from. */
function importsOf(source: string): string[] {
  const specifiers: string[] = [];
  const pattern = /(?:^|\n)\s*(?:import|export)\b[^'"]*?\bfrom\s*["']([^"']+)["']|(?:^|\n)\s*import\s*["']([^"']+)["']/g;
  for (const m of source.matchAll(pattern)) specifiers.push(m[1] ?? m[2]);
  return specifiers;
}

describe("the topic table stays light", () => {
  it("adminTopics.ts imports lucide-react only", () => {
    const imports = importsOf(readFileSync(TOPICS, "utf8"));
    expect(imports.length).toBeGreaterThan(0);
    expect(imports.filter((s) => s !== "lucide-react")).toEqual([]);
  });

  it("adh-admin-api's client-slug.ts imports nothing", () => {
    expect(importsOf(readFileSync(CLIENT_SLUG, "utf8"))).toEqual([]);
  });

  it("the import scan sees a planted import", () => {
    expect(importsOf('import { Users } from "lucide-react";\nimport x from "@adh-sdk/adh-admin-api/admin";\n')).toEqual([
      "lucide-react",
      "@adh-sdk/adh-admin-api/admin",
    ]);
  });
});
