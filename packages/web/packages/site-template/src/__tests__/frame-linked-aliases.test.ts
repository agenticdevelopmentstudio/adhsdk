// @vitest-environment node
import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { frameLinkedAliases } from '../frame-next'

let root: string
let app: string
let pkg: string

function write(file: string, text: string): void {
  mkdirSync(path.dirname(file), { recursive: true })
  writeFileSync(file, text)
}

beforeEach(() => {
  root = realpathSync(mkdtempSync(path.join(tmpdir(), 'frame-linked-aliases-')))
  app = path.join(root, 'app')
  pkg = path.join(root, 'checkout', 'data')
  write(
    path.join(pkg, 'package.json'),
    JSON.stringify({
      name: '@adh-sdk/data',
      type: 'module',
      exports: {
        '.': { types: './dist/index.d.ts', development: './src/index.ts', import: './dist/index.js' },
        './query': { types: './dist/query.d.ts', development: './src/query.ts', import: './dist/query.js' },
        './components/*': './src/components/*.tsx',
        './live': { browser: { import: './dist/live.browser.js' }, default: './dist/live.js' },
      },
    }),
  )
  for (const file of [
    'src/index.ts',
    'src/query.ts',
    'dist/index.js',
    'dist/query.js',
    'src/components/Button.tsx',
    'src/components/Card.tsx',
    'dist/live.js',
    'dist/live.browser.js',
  ]) {
    write(path.join(pkg, file), 'export {}\n')
  }
  mkdirSync(path.join(app, 'node_modules', '@adh-sdk'), { recursive: true })
  symlinkSync(pkg, path.join(app, 'node_modules', '@adh-sdk', 'data'), 'dir')
})

afterEach(() => {
  rmSync(root, { recursive: true, force: true })
})

describe('frameLinkedAliases', () => {
  it('maps each export to its development target outside production', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: false })
    expect(aliases.webpack(true)['@adh-sdk/data$']).toBe(path.join(pkg, 'src/index.ts'))
    expect(aliases.webpack(true)['@adh-sdk/data/query$']).toBe(path.join(pkg, 'src/query.ts'))
    expect(aliases.turbopack['@adh-sdk/data']).toBe('./../checkout/data/src/index.ts')
  })

  it('maps each export to its import target in production', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    expect(aliases.webpack(true)['@adh-sdk/data$']).toBe(path.join(pkg, 'dist/index.js'))
    expect(aliases.webpack(true)['@adh-sdk/data/query$']).toBe(path.join(pkg, 'dist/query.js'))
  })

  it('expands a wildcard key into one specifier per file', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    const wildcard = Object.keys(aliases.turbopack)
      .filter((key) => key.startsWith('@adh-sdk/data/components/'))
      .sort()
    expect(wildcard).toEqual(['@adh-sdk/data/components/Button', '@adh-sdk/data/components/Card'])
    expect(aliases.webpack(false)['@adh-sdk/data/components/Card$']).toBe(path.join(pkg, 'src/components/Card.tsx'))
  })

  it('ends every webpack key in $', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    for (const isServer of [true, false]) {
      const keys = Object.keys(aliases.webpack(isServer))
      expect(keys.length).toBeGreaterThan(0)
      for (const key of keys) expect(key.endsWith('$')).toBe(true)
    }
  })

  it('gives Turbopack ./-relative values inside the package real path', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: false })
    const values = Object.values(aliases.turbopack).flatMap((value) =>
      typeof value === 'string' ? [value] : [value.browser, value.default],
    )
    for (const value of values) {
      expect(value.startsWith('./')).toBe(true)
      expect(path.resolve(app, value).startsWith(pkg + path.sep)).toBe(true)
    }
  })

  it('keeps a browser target for the client', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    expect(aliases.turbopack['@adh-sdk/data/live']).toEqual({
      browser: './../checkout/data/dist/live.browser.js',
      default: './../checkout/data/dist/live.js',
    })
    expect(aliases.webpack(false)['@adh-sdk/data/live$']).toBe(path.join(pkg, 'dist/live.browser.js'))
    expect(aliases.webpack(true)['@adh-sdk/data/live$']).toBe(path.join(pkg, 'dist/live.js'))
  })

  it('walks conditions in the order the package wrote them, as Node does', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({
        name: '@adh-sdk/data',
        exports: {
          '.': { import: './dist/index.js', development: './src/index.ts' },
          './query': { node: './dist/query.node.js', browser: './dist/query.js', default: './dist/query.js' },
        },
      }),
    )
    write(path.join(pkg, 'dist/query.node.js'), 'export {}\n')
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: false })
    // `import` comes first and is active, so development builds take dist too.
    expect(aliases.webpack(true)['@adh-sdk/data$']).toBe(path.join(pkg, 'dist/index.js'))
    expect(aliases.webpack(true)['@adh-sdk/data/query$']).toBe(path.join(pkg, 'dist/query.node.js'))
    expect(aliases.webpack(false)['@adh-sdk/data/query$']).toBe(path.join(pkg, 'dist/query.js'))
  })

  it('honours a production condition in a production build', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({
        name: '@adh-sdk/data',
        exports: { '.': { production: './dist/index.prod.js', default: './dist/index.js' } },
      }),
    )
    write(path.join(pkg, 'dist/index.prod.js'), 'export {}\n')
    expect(frameLinkedAliases(app, ['@adh-sdk/data'], { production: true }).webpack(true)['@adh-sdk/data$']).toBe(
      path.join(pkg, 'dist/index.prod.js'),
    )
    expect(frameLinkedAliases(app, ['@adh-sdk/data'], { production: false }).webpack(true)['@adh-sdk/data$']).toBe(
      path.join(pkg, 'dist/index.js'),
    )
  })

  it('throws, by name, for a react-server target it cannot alias', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({
        name: '@adh-sdk/data',
        exports: { '.': { 'react-server': './dist/server.js', default: './dist/client.js' } },
      }),
    )
    expect(() => frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })).toThrow(
      'frameLinkedAliases: @adh-sdk/data exports . with a react-server target (./dist/server.js) ' +
        'that differs from its server target (./dist/client.js); an alias cannot represent that',
    )
  })

  it('leaves out wildcard specifiers a more specific key hides or claims', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({
        name: '@adh-sdk/data',
        exports: {
          './*': './dist/*.js',
          './internal/*': null,
          './query': './src/query.ts',
        },
      }),
    )
    write(path.join(pkg, 'dist/internal/secret.js'), 'export {}\n')
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    expect(aliases.turbopack['@adh-sdk/data/index']).toBe('./../checkout/data/dist/index.js')
    expect(aliases.turbopack['@adh-sdk/data/internal/secret']).toBeUndefined()
    expect(aliases.webpack(true)['@adh-sdk/data/internal/secret$']).toBeUndefined()
    // The exact key wins over the pattern, whatever the order of the keys.
    expect(aliases.webpack(true)['@adh-sdk/data/query$']).toBe(path.join(pkg, 'src/query.ts'))
  })

  it('expands a top-level wildcard file pattern, with no directory of its own', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({ name: '@adh-sdk/data', exports: { './icon-*': './icon-*.js' } }),
    )
    write(path.join(pkg, 'icon-a.js'), 'export {}\n')
    write(path.join(pkg, 'icon-b.js'), 'export {}\n')
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    expect(Object.keys(aliases.turbopack).sort()).toEqual(['@adh-sdk/data/icon-a', '@adh-sdk/data/icon-b'])
    expect(aliases.webpack(true)['@adh-sdk/data/icon-a$']).toBe(path.join(pkg, 'icon-a.js'))
  })

  it('throws, naming build:shared, for a wildcard whose target directory is missing', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({ name: '@adh-sdk/data', exports: { './components/*': './dist/components/*.js' } }),
    )
    expect(() => frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })).toThrow(
      `frameLinkedAliases: @adh-sdk/data exports ./components/* as ./dist/components/*.js, but ` +
        `${path.join(pkg, 'dist/components')} does not exist; build the linked packages first (run build:shared)`,
    )
  })

  it('throws, naming build:shared, for a wildcard that matches no file', () => {
    write(
      path.join(pkg, 'package.json'),
      JSON.stringify({ name: '@adh-sdk/data', exports: { './*': './dist/*.mjs' } }),
    )
    expect(() => frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })).toThrow(
      `no file under ${path.join(pkg, 'dist')} matches it; build the linked packages first (run build:shared)`,
    )
  })

  it('relates Turbopack values from the app real path when the app is reached through a symlink', () => {
    // The app dir as a logical path through a symlink (macOS's /var -> /private/var, a symlinked
    // checkout), while every target is a real path: the values must stay inside the project.
    const via = path.join(root, 'via')
    symlinkSync(root, via, 'dir')
    const aliases = frameLinkedAliases(path.join(via, 'app'), ['@adh-sdk/data'], { production: false })
    expect(aliases.turbopack['@adh-sdk/data']).toBe('./../checkout/data/src/index.ts')
  })

  it('throws, by name, for an app directory that does not exist', () => {
    const missing = path.join(root, 'no-app')
    expect(() => frameLinkedAliases(missing, ['@adh-sdk/data'], { production: true })).toThrow(
      `frameLinkedAliases: the app directory ${missing} does not exist`,
    )
  })

  it('throws, by name, for a package not installed in the app', () => {
    expect(() => frameLinkedAliases(app, ['@adh-sdk/missing'], { production: true })).toThrow(
      `frameLinkedAliases: @adh-sdk/missing is not installed in ${app}/node_modules`,
    )
  })
})
