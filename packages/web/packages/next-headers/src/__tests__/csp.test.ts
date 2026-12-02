import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import { scriptHashSources, strictScriptCsp } from "../index.js";

const sha256 = (s: string) => `'sha256-${createHash("sha256").update(s, "utf8").digest("base64")}'`;

describe("scriptHashSources", () => {
  it("answers a known script's sha256 source", async () => {
    const script = "(function(){document.documentElement.dataset.x='é';})();";
    expect(await scriptHashSources([script])).toEqual([sha256(script)]);
  });

  it("deduplicates and keeps input order", async () => {
    const a = "console.log('a')";
    const b = "console.log('b')";
    expect(await scriptHashSources([b, a, b, a])).toEqual([sha256(b), sha256(a)]);
  });

  it("answers nothing for no scripts", async () => {
    expect(await scriptHashSources([])).toEqual([]);
  });
});

describe("strictScriptCsp", () => {
  const hashes = ["'sha256-AAA='", "'sha256-BBB='"];

  it("builds the policy without dev", () => {
    expect(strictScriptCsp({ nonce: "n0nce", hashes, dev: false })).toBe(
      "script-src 'self' 'nonce-n0nce' 'strict-dynamic' 'sha256-AAA=' 'sha256-BBB='; " +
        "object-src 'none'; base-uri 'self'; frame-ancestors 'self'",
    );
  });

  it("adds 'unsafe-eval' in dev", () => {
    expect(strictScriptCsp({ nonce: "n0nce", hashes, dev: true })).toBe(
      "script-src 'self' 'nonce-n0nce' 'strict-dynamic' 'sha256-AAA=' 'sha256-BBB=' 'unsafe-eval'; " +
        "object-src 'none'; base-uri 'self'; frame-ancestors 'self'",
    );
  });

  it("never allows 'unsafe-inline'", () => {
    for (const dev of [false, true]) {
      for (const h of [[], hashes]) {
        expect(strictScriptCsp({ nonce: "x", hashes: h, dev })).not.toContain("'unsafe-inline'");
      }
    }
  });
});
