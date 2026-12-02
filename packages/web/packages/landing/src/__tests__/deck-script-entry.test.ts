import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { deckScript as fromEntry } from '../deck/deck-script'
import { deckScript as fromBarrel } from '../index'

/**
 * `@adh-sdk/landing/deck-script` (review f6 of ADH Sites phase 10): the deck script's text on its
 * own, for a Node proxy hashing it into a strict script CSP without loading the kit's components.
 */

const PKG = resolve(__dirname, '../..')

describe('the deck-script entry', () => {
  it('is the very function the barrel exports, so the hashed text is the rendered text', () => {
    expect(fromBarrel).toBe(fromEntry)
  })

  it('imports nothing, so loading it pulls in no component and no React', () => {
    const source = readFileSync(resolve(PKG, 'src/deck/deck-script.ts'), 'utf8')
    expect(source).not.toMatch(/^\s*import\s/m)
    expect(source).not.toMatch(/\brequire\(/)
  })

  it('is a declared export with its own build entry', () => {
    const pkg = JSON.parse(readFileSync(resolve(PKG, 'package.json'), 'utf8'))
    expect(pkg.exports['./deck-script']).toEqual({
      types: './dist/deck/deck-script.d.ts',
      import: './dist/deck-script.js',
    })
    const tsup = readFileSync(resolve(PKG, 'tsup.config.ts'), 'utf8')
    expect(tsup).toContain("entry: { 'deck-script': 'src/deck/deck-script.ts' }")
  })
})
