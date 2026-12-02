// The executable scripts the skeleton's root layout renders inline, as text, so a site's
// `proxy.ts` can allow them by hash in a strict script CSP (`scriptHashSources` in
// `@adh-sdk/next-headers`) while the layout renders from the very same values.
//
// Its own entry, `@adh-sdk/site-template/frame-inline-scripts`, rather than a member of the server
// barrel: that barrel carries LandingFrame and the landing kit's components, none of which a Node
// proxy has any use for. This module is one string, built by the landing kit's React-free
// `deck-script` entry. (`@adh-sdk/adh/themes/inline-scripts` is the same shape for the theme's.)

import { deckScript } from '@adh-sdk/landing/deck-script'

/**
 * The one script `FrameZoomGuard` renders inline: the landing kit's deck script with every deck
 * behaviour off, leaving its pinch-zoom half alone. One constant, so the guard and
 * {@link frameInlineScripts} cannot differ.
 */
export const FRAME_ZOOM_SCRIPT = deckScript({ openAtTop: false, armSnapping: false, armSmooth: false })

/**
 * Every executable script the skeleton's root layout renders inline, byte for byte, for a site's
 * `proxy.ts` to allow by hash in a strict script CSP (`scriptHashSources` in
 * `@adh-sdk/next-headers`). Today that is `FrameZoomGuard`'s alone: `JsonLd` is an
 * `application/ld+json` data block, which CSP does not govern. A new inline script in the root
 * layout belongs in this list, or a strict CSP blocks it.
 */
export function frameInlineScripts(): string[] {
  return [FRAME_ZOOM_SCRIPT]
}
