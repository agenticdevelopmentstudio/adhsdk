import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { frameInlineScripts, FRAME_ZOOM_SCRIPT } from '../frame-inline-scripts'
import * as barrel from '../index'

/**
 * `@adh-sdk/site-template/frame-inline-scripts` (review f6 of ADH Sites phase 10): the root layout's
 * inline script text for a site's proxy, without the server barrel's LandingFrame and the landing
 * kit's components behind it.
 */

const PKG = resolve(__dirname, '../..')

describe('the frame-inline-scripts entry', () => {
  it('is what the server barrel re-exports', () => {
    expect(barrel.frameInlineScripts).toBe(frameInlineScripts)
    expect(frameInlineScripts()).toEqual([FRAME_ZOOM_SCRIPT])
  })

  it("imports only the landing kit's React-free deck-script entry", () => {
    const source = readFileSync(resolve(PKG, 'src/frame-inline-scripts.ts'), 'utf8')
    const imports = [...source.matchAll(/^\s*import\s[^'"]*['"]([^'"]+)['"]/gm)].map((m) => m[1])
    expect(imports).toEqual(['@adh-sdk/landing/deck-script'])
  })

  it('is a declared export with its own build entry', () => {
    const pkg = JSON.parse(readFileSync(resolve(PKG, 'package.json'), 'utf8'))
    expect(pkg.exports['./frame-inline-scripts']).toEqual({
      types: './dist/frame-inline-scripts.d.ts',
      import: './dist/frame-inline-scripts.js',
    })
    const tsup = readFileSync(resolve(PKG, 'tsup.config.ts'), 'utf8')
    expect(tsup).toContain("entry: { 'frame-inline-scripts': 'src/frame-inline-scripts.ts' }")
  })
})
