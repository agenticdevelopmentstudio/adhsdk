/**
 * A strict script Content-Security-Policy for a route a site's `proxy.ts` (Next 16's middleware,
 * running on Node) sends per request: every script needs the response's nonce, or is one of the
 * page's own static inline bootstrap scripts allowed by hash, or was loaded by one of those
 * (`'strict-dynamic'`). Never `'unsafe-inline'`.
 *
 * Framework-free: Web Crypto and `btoa`, both globals in Node and every edge runtime, so the
 * proxy computes the hashes once at load from the same exported strings the components render
 * (a changed script changes its hash with it), and builds the header text per request.
 *
 * Styles are not restricted here: the theme blocks are inline `<style>`s.
 */

/** Each script's CSP hash source, `'sha256-<base64>'`, deduplicated, in input order. */
export async function scriptHashSources(scripts: readonly string[]): Promise<string[]> {
  const encoder = new TextEncoder();
  const sources = await Promise.all(
    scripts.map(async (script) => {
      const digest = await crypto.subtle.digest("SHA-256", encoder.encode(script));
      let binary = "";
      for (const byte of new Uint8Array(digest)) binary += String.fromCharCode(byte);
      return `'sha256-${btoa(binary)}'`;
    }),
  );
  return [...new Set(sources)];
}

export interface StrictScriptCspOptions {
  /** This response's nonce. Next stamps it on its own scripts when the request carries the header. */
  nonce: string;
  /** Hash sources from {@link scriptHashSources}. */
  hashes: readonly string[];
  /** Development adds `'unsafe-eval'`, which React's dev runtime needs. */
  dev: boolean;
}

/**
 * The policy text:
 * `script-src 'self' 'nonce-<nonce>' 'strict-dynamic' <hashes…>[ 'unsafe-eval']; object-src 'none'; base-uri 'self'; frame-ancestors 'self'`.
 * `frame-ancestors 'self'` repeats the baseline header's (SECURITY_HEADERS), because a route that
 * sends this header replaces that one.
 */
export function strictScriptCsp({ nonce, hashes, dev }: StrictScriptCspOptions): string {
  const scriptSrc = ["'self'", `'nonce-${nonce}'`, "'strict-dynamic'", ...hashes];
  if (dev) scriptSrc.push("'unsafe-eval'");
  return [
    `script-src ${scriptSrc.join(" ")}`,
    "object-src 'none'",
    "base-uri 'self'",
    "frame-ancestors 'self'",
  ].join("; ");
}
