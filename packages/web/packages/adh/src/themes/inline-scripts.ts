// The executable scripts `AdhThemeStyle` renders inline, as one list, so a site's `proxy.ts` can
// allow them by hash in a strict script CSP (`scriptHashSources` in `@adh-sdk/next-headers`)
// while the component renders from the very same values.
//
// Its own entry, `@adh-sdk/adh/themes/inline-scripts`, rather than a member of `./server` or
// `./themes`: those carry AdhThemeStyle, whose graph reaches next/dynamic, react-dom and the
// 'use client' DocumentLoadScript, none of which a Node proxy has any use for. This module is
// two strings: the themes package's plain appearance module and the theme-preview string
// builder, neither of which imports React.

import { APPEARANCE_PREPAINT_SCRIPT } from '@adh-sdk/themes/appearance'
import { themePrePaintScript } from './theme-preview'

/**
 * Every executable inline script `AdhThemeStyle` can render, byte for byte, in render order:
 * the appearance pre-paint (always), then the theme switcher's pre-paint (rendered only on a
 * switcher tier: local, testing, staging). `SiteDefaultTheme` and the switcher's alt blocks are
 * `<style>`s, which a script CSP does not govern.
 *
 * The list does not depend on the tier: a production page never carries the switcher script,
 * and allowing the hash of a static, self-authored script that is not on the page grants
 * nothing, whereas a list that read the tier in the proxy could disagree with the render.
 */
export function adhThemeInlineScripts(): [appearancePrePaint: string, switcherPrePaint: string] {
  return [APPEARANCE_PREPAINT_SCRIPT, themePrePaintScript()]
}
