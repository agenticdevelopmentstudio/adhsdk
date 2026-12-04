/**
 * `@adh-sdk/site-template/vitest`: the Vitest fragment that keeps one copy of each family package
 * a site links itself. A site merges it into its own `vitest.config.ts` with `mergeConfig`, passing
 * `linkedPackages` from its assembled `src/site/linked.ts`; the skeleton ships no Vitest config,
 * since a site's own would collide with it.
 *
 * Why both halves are needed:
 * - `resolve.dedupe` resolves each listed bare import, and its subpaths, from the project root (the
 *   app) through the package's `exports`, so an import made from a sibling checkout's real path
 *   lands on the app's copy.
 * - Dedupe only applies to imports Vite resolves. An external package is loaded by Node, which
 *   resolves its imports from the package's real path and so finds the sibling checkout's own copy.
 *   Inlining every family scope (`ssr.noExternal`, `test.server.deps.inline`) puts those imports
 *   through Vite.
 *
 * Type-only imports: Node runs this module when Vitest loads a site's config, and it brings in
 * nothing at runtime.
 */
import type { ViteUserConfig } from 'vitest/config'

/** The three family scopes, as Vite and Vitest dependency patterns. */
export const FAMILY_SCOPE_PATTERNS: readonly RegExp[] = [/^@adh-sdk\//, /^@adh-integrations\//, /^@adh-features\//]

/** The fragment for a site that links `linkedPackages` itself. */
export function frameVitestShared(linkedPackages: readonly string[]): ViteUserConfig {
  return {
    resolve: { dedupe: [...linkedPackages] },
    ssr: { noExternal: [...FAMILY_SCOPE_PATTERNS] },
    test: { server: { deps: { inline: [...FAMILY_SCOPE_PATTERNS] } } },
  }
}
