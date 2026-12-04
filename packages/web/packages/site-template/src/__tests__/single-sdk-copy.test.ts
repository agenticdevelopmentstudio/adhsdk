// @vitest-environment node
import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { createServer, mergeConfig } from 'vite'
import type { InlineConfig, ViteDevServer } from 'vite'
import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { frameLinkedAliases } from '../frame-next'
import { frameVitestShared } from '../frame-vitest'

let root: string
let app: string
let sibling: string
let copyA: string
let server: ViteDevServer | undefined

function write(file: string, text: string): void {
  mkdirSync(path.dirname(file), { recursive: true })
  writeFileSync(file, text)
}

/** One copy of `@adh-sdk/data`, tagged `label`, at `dir`. */
function writeData(dir: string, label: string): void {
  write(
    path.join(dir, 'package.json'),
    JSON.stringify({
      name: '@adh-sdk/data',
      type: 'module',
      exports: { '.': './index.js', './query': './query.js' },
    }),
  )
  write(path.join(dir, 'index.js'), `export const copy = '${label}'\nexport const identity = {}\n`)
  write(path.join(dir, 'query.js'), "export { copy } from './index.js'\n")
}

beforeEach(() => {
  root = realpathSync(mkdtempSync(path.join(tmpdir(), 'single-sdk-copy-')))
  app = path.join(root, 'app')
  sibling = path.join(root, 'sibling')
  copyA = path.join(app, 'node_modules', '@adh-sdk', 'data')
  writeData(copyA, 'A')
  const pane = path.join(sibling, 'pane')
  write(
    path.join(pane, 'package.json'),
    JSON.stringify({
      name: '@adh-integrations/pane',
      type: 'module',
      exports: './index.js',
      peerDependencies: { '@adh-sdk/data': '*' },
    }),
  )
  write(
    path.join(pane, 'index.js'),
    "export { copy, identity } from '@adh-sdk/data'\nexport { copy as queryCopy } from '@adh-sdk/data/query'\n",
  )
  writeData(path.join(pane, 'node_modules', '@adh-sdk', 'data'), 'B')
  mkdirSync(path.join(app, 'node_modules', '@adh-integrations'), { recursive: true })
  symlinkSync(pane, path.join(app, 'node_modules', '@adh-integrations', 'pane'), 'dir')
  write(path.join(app, 'package.json'), JSON.stringify({ name: 'app', type: 'module' }))
  write(
    path.join(app, 'entry.js'),
    "import * as data from '@adh-sdk/data'\nimport * as pane from '@adh-integrations/pane'\nexport { data as app, pane }\n",
  )
})

afterEach(async () => {
  await server?.close()
  server = undefined
  rmSync(root, { recursive: true, force: true })
})

const base = (): InlineConfig => ({
  root: app,
  configFile: false,
  logLevel: 'silent',
  server: { middlewareMode: true },
})

interface Entry {
  app: { copy: string; identity: object }
  pane: { copy: string; identity: object; queryCopy: string }
}

async function load(config: InlineConfig): Promise<Entry> {
  server = await createServer(config)
  return (await server.ssrLoadModule('/entry.js')) as unknown as Entry
}

describe('one copy of a family package behind a sibling link', () => {
  it('loads the sibling checkout’s own copy without the fragment (control)', async () => {
    const entry = await load(base())
    expect(entry.app.copy).toBe('A')
    expect(entry.pane.copy).toBe('B')
  })

  it('loads the app’s copy everywhere with frameVitestShared merged', async () => {
    const { test: _test, ...shared } = frameVitestShared(['@adh-sdk/data', '@adh-integrations/pane'])
    const entry = await load(mergeConfig(base(), shared) as InlineConfig)
    expect(entry.app.copy).toBe('A')
    expect(entry.pane.copy).toBe('A')
    expect(entry.pane.queryCopy).toBe('A')
    expect(entry.pane.identity).toBe(entry.app.identity)
  })

  it('aliases every export to the app’s copy for both bundlers', () => {
    const aliases = frameLinkedAliases(app, ['@adh-sdk/data'], { production: true })
    const turbopack = Object.values(aliases.turbopack).flatMap((value) =>
      typeof value === 'string' ? [value] : [value.browser, value.default],
    )
    const files = [
      ...turbopack.map((value) => path.resolve(app, value)),
      ...Object.values(aliases.webpack(true)),
      ...Object.values(aliases.webpack(false)),
    ]
    expect(files.length).toBeGreaterThan(0)
    for (const file of files) {
      expect(file.startsWith(copyA + path.sep)).toBe(true)
      expect(file.startsWith(sibling + path.sep)).toBe(false)
    }
  })
})
