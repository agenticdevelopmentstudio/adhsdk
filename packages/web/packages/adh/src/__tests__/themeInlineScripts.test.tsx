/**
 * `adhThemeInlineScripts` is what a strict-CSP proxy hashes; `AdhThemeStyle` is what the page
 * carries. A script the component renders that is not in the list is blocked by that CSP, so the
 * assertions are on the rendered markup: every inline `<script>` body must be one of the list's
 * strings, byte for byte, on every tier.
 */
import { afterEach, describe, expect, it } from 'vitest'
import { renderToStaticMarkup } from 'react-dom/server'
import { APPEARANCE_PREPAINT_SCRIPT } from '@adh-sdk/themes/appearance'
import { AdhThemeStyle } from '../themes/AdhThemeStyle'
import { adhThemeInlineScripts } from '../themes/inline-scripts'
import { themePrePaintScript } from '../themes/theme-preview'

const ORIGINAL = process.env.DEPLOYMENT_ENV

afterEach(() => {
  // Assigning undefined would store the string "undefined", a defined env for every later test.
  if (ORIGINAL === undefined) delete process.env.DEPLOYMENT_ENV
  else process.env.DEPLOYMENT_ENV = ORIGINAL
})

function scriptsAt(env: string): string[] {
  process.env.DEPLOYMENT_ENV = env
  const html = renderToStaticMarkup(<AdhThemeStyle />)
  return Array.from(html.matchAll(/<script>([\s\S]*?)<\/script>/g), (m) => m[1] ?? '')
}

describe('adhThemeInlineScripts', () => {
  it('lists the appearance pre-paint, then the switcher pre-paint', () => {
    expect(adhThemeInlineScripts()).toEqual([APPEARANCE_PREPAINT_SCRIPT, themePrePaintScript()])
  })

  it('covers every inline script AdhThemeStyle renders in production', () => {
    const scripts = scriptsAt('production')
    expect(scripts).toEqual([APPEARANCE_PREPAINT_SCRIPT])
    for (const s of scripts) expect(adhThemeInlineScripts()).toContain(s)
  })

  it('covers every inline script AdhThemeStyle renders on a switcher tier', () => {
    const scripts = scriptsAt('testing')
    expect(scripts).toEqual([APPEARANCE_PREPAINT_SCRIPT, themePrePaintScript()])
    for (const s of scripts) expect(adhThemeInlineScripts()).toContain(s)
  })
})
