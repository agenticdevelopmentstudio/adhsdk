// The build-time half of `site.json`: its `rewrites`, `headers`, `redirects`, `publicEnv` and `envDefaults`,
// resolved against the environment `next build` runs in, and what the build does besides Next's
// config (the theme's font files, the build's identity). Published as `@adh-sdk/site-template/next`
// and imported by the skeleton's `next.config.ts` — never by a page, so nothing here reaches a
// bundle. The assembler has already checked every `${…}` is well formed; what it cannot know is
// the environment, so an unset variable with no default fails the build here, by name.

import { existsSync, readFileSync, readdirSync, realpathSync } from 'node:fs'
import path from 'node:path'
import { TYPEGEN_ONLY_ORIGIN, commitSha, isTypegenOnly, readSiteVersion } from '@adh-sdk/next-env'
import { materializeThemeFonts } from '@adh-sdk/themes/materialize-fonts'

/** One `site.json` rewrite: Next's `{ source, destination }`, the destination substituted. */
export interface FrameRewrite {
  source: string
  destination: string
}

/** One `site.json` header rule: Next's `{ source, headers }`, passed through as written. */
export interface FrameHeader {
  source: string
  headers: readonly { key: string; value: string }[]
}

/** One `site.json` redirect: Next's `{ source, destination, permanent }`, passed through as written. */
export interface FrameRedirect {
  source: string
  destination: string
  permanent: boolean
}

/**
 * A value chosen by a variable: `values[env[by]]`, with `local` for a build off Vercel whose
 * selector names no value. On Vercel a selector naming no value fails the build, so a misspelt
 * tier is never quietly served `local`'s backend.
 */
export interface FrameEnvChoice<Local> {
  by: string
  values: Readonly<Record<string, string>>
  local?: Local
}

/**
 * A variable's fallback when the environment leaves it unset or empty: a string (itself
 * substituted), or a value chosen by another variable (`FrameEnvChoice`). That choice's `local`
 * may itself be chosen by a second variable, one level deep: a site whose deploys pick a backend
 * by tier (`DEPLOYMENT_ENV`) and whose local builds pick one by build mode (`NODE_ENV`) says both
 * in one entry, rather than through a variable that exists only to be switched on.
 */
export type FrameEnvDefault = string | FrameEnvChoice<string | FrameEnvChoice<string>>

/** What the assembler writes to `src/site/next.ts` from `site.json`. */
export interface FrameNextSite {
  rewrites: readonly FrameRewrite[]
  /** Literal response headers; absent from a `next.ts` assembled before the key existed. */
  headers?: readonly FrameHeader[]
  /** Literal redirects, in Next's matching order; absent when the site has none. */
  redirects?: readonly FrameRedirect[]
  /** `NAME`, which must resolve, or `${NAME:-}`, which is left out when it does not. */
  publicEnv: readonly string[]
  envDefaults: Readonly<Record<string, FrameEnvDefault>>
  /** Copy the theme's font files into the app's `public/` (`frameThemeFonts`). */
  themeFonts?: boolean
  /** Name the build in the client env by its VERSION file and commit (`frameBuildIdentity`). */
  buildIdentity?: boolean
  /** Next's client router cache lifetimes, in seconds: `experimental.staleTimes`. */
  staleTimes?: { dynamic?: number; static?: number }
  /**
   * The largest request body Next's proxy buffers whole, `experimental.proxyClientMaxBodySize`:
   * bytes, or a size such as `'100mb'`. Next's default is 10 MB, and a larger body reaches the
   * route cut short.
   */
  proxyClientMaxBodySize?: FrameSizeLimit
}

/** A size as Next takes one: bytes, or a number with a unit such as `'100mb'` (Next's `SizeLimit`). */
export type FrameSizeLimit = number | `${number}${'k' | 'K' | 'm' | 'M' | 'g' | 'G' | 't' | 'T' | 'p' | 'P'}${'b' | 'B'}`

/**
 * A header rule as Next takes it: the same shape as `FrameHeader`, but with a mutable list, since
 * Next's `Header` type will not accept a readonly one.
 */
export interface FrameNextHeader {
  source: string
  headers: { key: string; value: string }[]
}

/** The resolved pieces `next.config.ts` merges into its config. */
export interface FrameNextResult {
  env: Record<string, string>
  rewrites: FrameRewrite[]
  headers: FrameNextHeader[]
  redirects: FrameRedirect[]
}

type Env = Readonly<Record<string, string | undefined>>

// The assembler validates the same grammar: `${NAME}` or `${NAME:-default}`.
const REFERENCE = /\$\{([A-Z_][A-Z0-9_]*)(?::-([^}]*))?\}/g

// A `publicEnv` entry the site may go without: `${NAME:-}`, the empty-default reference.
const OPTIONAL = /^\$\{([A-Z_][A-Z0-9_]*):-\}$/

/**
 * Resolve a site's rewrites and public env against `env` (`process.env` in `next.config.ts`).
 * A variable is the environment's value when it is set and non-empty, else its `envDefaults`
 * entry, else the reference's inline `:-default`; with none of them, it throws, naming the
 * variable and where it was used. A `publicEnv` name with no value anywhere throws the same
 * way — a client bundle inlining `undefined` is the failure it would otherwise be — unless the
 * site wrote it `${NAME:-}`, which is how it says the variable is optional; that one is left out.
 *
 * One exemption, and only for a rewrite's destination: under `next typegen` (`TYPEGEN_ONLY=1`,
 * read by `isTypegenOnly`) an unset variable there resolves to `TYPEGEN_ONLY_ORIGIN`, which
 * cannot resolve. Typegen types each rewrite's source and never serves a destination, and it
 * loads the config under the same phase as `next build`, so the explicit flag is what tells the
 * two apart. `next build` and `next dev` never set it, and still throw. Public env is not exempt.
 */
export function frameNext(site: FrameNextSite, env: Env): FrameNextResult {
  const resolving: string[] = []
  const typegenOnly = isTypegenOnly(env)
  // True while a rewrite's destination is being resolved, including any envDefaults it reaches.
  let inRewrite = false

  function lookup(name: string): string | undefined {
    const own = env[name]
    if (own !== undefined && own !== '') return own
    const fallback = site.envDefaults[name]
    if (fallback === undefined) return undefined
    if (resolving.includes(name)) {
      throw new Error(`site.json: envDefaults has a cycle: ${[...resolving, name].join(' -> ')}`)
    }
    resolving.push(name)
    try {
      return fromDefault(name, fallback)
    } finally {
      resolving.pop()
    }
  }

  function fromDefault(name: string, fallback: FrameEnvDefault): string | undefined {
    const where = `envDefaults.${name}`
    if (typeof fallback === 'string') return substitute(fallback, where)
    return choose(fallback, where)
  }

  function choose(fallback: FrameEnvChoice<string | FrameEnvChoice<string>>, where: string): string {
    const selector = lookup(fallback.by)
    const chosen = selector === undefined ? undefined : fallback.values[selector]
    if (chosen !== undefined) return substitute(chosen, where)
    if (fallback.local !== undefined && !env.VERCEL) {
      return typeof fallback.local === 'string'
        ? substitute(fallback.local, where)
        : choose(fallback.local, `${where}.local`)
    }
    const known = Object.keys(fallback.values).join(', ')
    const found = selector === undefined ? 'is unset' : `is '${selector}'`
    throw new Error(
      `site.json: ${where}: ${fallback.by} ${found}, which names none of its values (${known})` +
        (fallback.local === undefined ? '' : '; `local` applies only off Vercel'),
    )
  }

  // A value joined to a path (`${API}/auth`) loses its trailing slashes, so `API=https://x/`
  // gives `https://x/auth`, not `https://x//auth`. A value with no path after it is left whole.
  function substitute(text: string, where: string): string {
    return text.replace(REFERENCE, (whole, name: string, inline: string | undefined, at: number) => {
      const joined = text.charAt(at + whole.length) === '/'
      const trim = (value: string): string => (joined ? value.replace(/\/+$/, '') : value)
      const value = lookup(name)
      if (value !== undefined) return trim(value)
      if (inline !== undefined) return trim(inline)
      if (typegenOnly && inRewrite) return TYPEGEN_ONLY_ORIGIN
      throw new Error(
        `site.json: \${${name}} in ${where} is unset, with no envDefaults entry and no inline default (\${${name}:-…})`,
      )
    })
  }

  const rewrites = site.rewrites.map((rewrite, i) => {
    inRewrite = true
    try {
      return { source: rewrite.source, destination: substitute(rewrite.destination, `rewrites[${i}].destination`) }
    } finally {
      inRewrite = false
    }
  })
  const publicEnv: Record<string, string> = {}
  site.publicEnv.forEach((entry, i) => {
    const optional = OPTIONAL.exec(entry)
    const name = optional?.[1] ?? entry
    const value = lookup(name)
    if (value !== undefined) {
      publicEnv[name] = value
    } else if (optional === null) {
      throw new Error(
        `site.json: ${name} in publicEnv[${i}] is unset, with no envDefaults entry; ` +
          `write it \${${name}:-} if the site can go without it`,
      )
    }
  })
  // Copied rule by rule: the site's lists are readonly and Next's are not.
  const headers = (site.headers ?? []).map((rule) => ({
    source: rule.source,
    headers: rule.headers.map((header) => ({ key: header.key, value: header.value })),
  }))
  const redirects = (site.redirects ?? []).map((rule) => ({ ...rule }))
  return { env: publicEnv, rewrites, headers, redirects }
}

/**
 * Put the theme's self-hosted faces under `<appDir>/public/fonts/`, when the site asks
 * (`themeFonts`). A site that inlines the theme's css itself — `AdhThemeStyle` does — names those
 * faces by absolute path, so the bytes must be on disk before Next collects `public/`, in every
 * mode; the config load is the one hook `next dev` and `next build` share. Fails the build when it
 * cannot copy them, as the themes package's copier does.
 */
export function frameThemeFonts(site: FrameNextSite, appDir: string): void {
  if (site.themeFonts === true) materializeThemeFonts(appDir)
}

/**
 * The build's identity for the client, when the site asks (`buildIdentity`): the app's `VERSION`
 * file as `NEXT_PUBLIC_ADH_SITE_VERSION` and the commit (Vercel's, Railway's, else `git rev-parse
 * HEAD`) as `NEXT_PUBLIC_ADH_RELEASE` — what the fleet footer shows and error reports carry. Either
 * may be `''`: a missing VERSION file, or no commit to be had.
 */
export function frameBuildIdentity(site: FrameNextSite, appDir: string): Record<string, string> {
  if (site.buildIdentity !== true) return {}
  return { NEXT_PUBLIC_ADH_SITE_VERSION: readSiteVersion(appDir), NEXT_PUBLIC_ADH_RELEASE: commitSha() }
}

/**
 * The site's pnpm workspace root: the nearest directory above the app that holds a
 * `pnpm-workspace.yaml`. Usually the app's parent (`websites/` for `websites/main`), but `output`
 * may place the app deeper (`websites/sites/<id>`), and the root is what Turbopack compiles
 * within: pinned one level too shallow, every `link:` into `websites/external` lies outside it and
 * `next` itself cannot be resolved. Fails by name when there is none, rather than letting Next
 * pick a root on its own.
 *
 * The walk is bounded by the site repo. It stops after the directory named `websites` or after
 * the repo root (the directory that holds `.git`, a directory in a clone and a file in a
 * worktree or submodule), whichever comes first. Unbounded, a site missing its own workspace
 * file would quietly adopt a stray `pnpm-workspace.yaml` in some enclosing checkout or in the
 * home directory, and compile against the wrong tree.
 */
export function frameWorkspaceRoot(appDir: string): string {
  const app = path.resolve(appDir)
  for (let dir = path.dirname(app); ; dir = path.dirname(dir)) {
    if (existsSync(path.join(dir, 'pnpm-workspace.yaml'))) return dir
    if (path.basename(dir) === 'websites' || existsSync(path.join(dir, '.git'))) break
    if (path.dirname(dir) === dir) break
  }
  throw new Error(`no pnpm-workspace.yaml above ${app}: the site's websites/ workspace root is missing`)
}

/** A Turbopack alias value: one file, or a `browser` file for the client and a `default` for the rest. */
export type FrameTurbopackAlias = string | { browser: string; default: string }

/** `frameLinkedAliases`' two maps, one per bundler, built once. */
export interface FrameLinkedAliases {
  /** `turbopack.resolveAlias`: each exact specifier to a `./`-relative file from the app. */
  turbopack: Record<string, FrameTurbopackAlias>
  /** `resolve.alias` for one webpack compilation: each `specifier$` (exact) to an absolute file. */
  webpack(isServer: boolean): Record<string, string>
}

interface LinkedEntry {
  specifier: string
  file: string
  browser?: string
}

interface ExportTarget {
  /** The target for server code outside the RSC layer (the `node` set); else the client's. */
  file?: string
  /** The client's target (the `browser` set), when it differs from `file`. */
  browser?: string
  /** The RSC layer's target (`react-server` active), when it differs from `file`. */
  reactServer?: string
}

type ExportValue = string | null | readonly ExportValue[] | { readonly [condition: string]: ExportValue }

interface ActiveConditions {
  server: ReadonlySet<string>
  rsc: ReadonlySet<string>
  client: ReadonlySet<string>
}

/**
 * The conditions each kind of code resolves with, as the bundlers do for an `import`: the build
 * mode (`development`, or `production` for a production build), `import`, `module` and `default`,
 * plus `node` for server code, `react-server` beside it for the RSC layer, and `browser` for the
 * client. `types` and `require` are never active.
 */
function activeConditions(production: boolean): ActiveConditions {
  const base = [production ? 'production' : 'development', 'import', 'module', 'default']
  return {
    server: new Set([...base, 'node']),
    rsc: new Set([...base, 'node', 'react-server']),
    client: new Set([...base, 'browser']),
  }
}

/**
 * Node's target resolution for one export value under `active`: a condition object's keys are
 * walked in the order the package wrote them, and the first active key whose value resolves wins;
 * an array is its first item that resolves. `null` is the package excluding the subpath, which
 * ends the walk; `undefined` is no match.
 */
function resolveTarget(value: ExportValue, active: ReadonlySet<string>): string | null | undefined {
  if (typeof value === 'string' || value === null) return value
  if (Array.isArray(value)) {
    for (const item of value as readonly ExportValue[]) {
      const found = resolveTarget(item, active)
      if (found !== undefined) return found
    }
    return undefined
  }
  const conditions = value as { readonly [condition: string]: ExportValue }
  for (const [condition, next] of Object.entries(conditions)) {
    if (!active.has(condition)) continue
    const found = resolveTarget(next, active)
    if (found !== undefined) return found
  }
  return undefined
}

/**
 * One export value's targets for server, client and RSC code (`activeConditions`), each found the
 * way Node finds it (`resolveTarget`). A subpath only the client can resolve keeps the client's
 * file for the server too, so the alias still exists.
 */
function exportTarget(value: ExportValue, production: boolean): ExportTarget {
  const active = activeConditions(production)
  const server = resolveTarget(value, active.server) ?? undefined
  const client = resolveTarget(value, active.client) ?? undefined
  const rsc = resolveTarget(value, active.rsc) ?? undefined
  const file = server ?? client
  return {
    ...(file === undefined ? {} : { file }),
    ...(client === undefined || client === file ? {} : { browser: client }),
    ...(rsc === undefined || rsc === file ? {} : { reactServer: rsc }),
  }
}

/** Every file under `dir`, recursively, relative to it with `/` separators; `node_modules` skipped. */
function filesUnder(dir: string): string[] {
  if (!existsSync(dir)) return []
  const found: string[] = []
  const walk = (at: string, rel: string): void => {
    for (const entry of readdirSync(at, { withFileTypes: true })) {
      if (entry.name === 'node_modules') continue
      const next = rel === '' ? entry.name : `${rel}/${entry.name}`
      if (entry.isDirectory()) walk(path.join(at, entry.name), next)
      else if (entry.isFile()) found.push(next)
    }
  }
  walk(dir, '')
  return found.sort()
}

/** The package's `exports` as a subpath map: a bare string or a condition object is `"."`'s. */
function subpathExports(exportsField: ExportValue | undefined): Record<string, ExportValue> {
  if (exportsField === undefined || exportsField === null) return {}
  if (typeof exportsField === 'string' || Array.isArray(exportsField)) return { '.': exportsField as ExportValue }
  const map = exportsField as { readonly [key: string]: ExportValue }
  return Object.keys(map).some((key) => key.startsWith('.')) ? { ...map } : { '.': exportsField }
}

/**
 * The export key Node matches `subpath` (`./x/y`) against: the key itself when it is one, else the
 * most specific wildcard key that matches it — the longest part before the `*`, then the longest
 * key (Node's PATTERN_KEY_COMPARE). Undefined when none matches.
 */
function matchingExportKey(subpath: string, keys: readonly string[]): string | undefined {
  if (!subpath.includes('*') && keys.includes(subpath)) return subpath
  let best: string | undefined
  for (const key of keys) {
    const star = key.indexOf('*')
    if (star === -1) continue
    const head = key.slice(0, star)
    const tail = key.slice(star + 1)
    if (subpath.length < key.length || !subpath.startsWith(head) || !subpath.endsWith(tail)) continue
    const bestStar = best === undefined ? -1 : best.indexOf('*')
    if (best === undefined || star > bestStar || (star === bestStar && key.length > best.length)) best = key
  }
  return best
}

/** One linked package's exports, each as a concrete specifier and the file(s) it resolves to. */
function linkedEntries(appDir: string, name: string, production: boolean): LinkedEntry[] {
  let dir: string
  try {
    dir = realpathSync(path.join(appDir, 'node_modules', name))
  } catch {
    throw new Error(`frameLinkedAliases: ${name} is not installed in ${appDir}/node_modules`)
  }
  const manifest = JSON.parse(readFileSync(path.join(dir, 'package.json'), 'utf8')) as { exports?: ExportValue }
  const entries: LinkedEntry[] = []
  const exportsMap = subpathExports(manifest.exports)
  const keys = Object.keys(exportsMap)
  for (const [key, value] of Object.entries(exportsMap)) {
    const target = exportTarget(value, production)
    if (target.file === undefined) continue
    if (target.reactServer !== undefined) {
      // Neither alias map has a slot for the RSC layer: webpack's server map serves SSR and RSC
      // alike, and Turbopack's conditional alias only splits browser from the rest. Aliasing the
      // subpath would send Server Components to the wrong file, so refuse it by name.
      throw new Error(
        `frameLinkedAliases: ${name} exports ${key} with a react-server target (${target.reactServer}) ` +
          `that differs from its server target (${target.file}); an alias cannot represent that`,
      )
    }
    const base = name + key.slice(1)
    if (!key.includes('*')) {
      entries.push({
        specifier: base,
        file: path.resolve(dir, target.file),
        ...(target.browser === undefined ? {} : { browser: path.resolve(dir, target.browser) }),
      })
      continue
    }
    // A wildcard key: one concrete specifier per file on disk that its target's pattern matches.
    // Node's `*` matches across `/`, so the files are listed recursively. A specifier Node would
    // match against another key (an exact one, or a more specific pattern such as a
    // `"./internal/*": null` exclusion) is that key's to resolve, or to hide, and is skipped here.
    const pattern = path.posix.normalize(target.file)
    const star = pattern.indexOf('*')
    if (star === -1) continue
    const head = pattern.slice(0, star)
    const tail = pattern.slice(star + 1)
    // The directory the `*` sits in, as a `/`-ended prefix of every candidate. A top-level file
    // pattern (`./icon-*.js`, whose dirname is `.`) lists the package root, with no prefix: a `./`
    // prefix would fail every `startsWith(head)` below and expand to nothing.
    const parent = head === '' || head.endsWith('/') ? head : path.posix.dirname(head)
    const root = parent === '' || parent === '.' ? '' : parent.endsWith('/') ? parent : parent + '/'
    const rootDir = path.resolve(dir, root || '.')
    // A wildcard that finds no files is a missing alias, and a missing alias is the duplicate copy
    // these maps exist to prevent, so it fails here, by name. The usual cause is an unbuilt dist in
    // a production build (`dist/components` before `build:shared`).
    const unbuilt = (why: string): Error =>
      new Error(
        `frameLinkedAliases: ${name} exports ${key} as ${target.file}, but ${why}; ` +
          `build the linked packages first (run build:shared)`,
      )
    if (!existsSync(rootDir)) throw unbuilt(`${rootDir} does not exist`)
    let matched = 0
    for (const rel of filesUnder(rootDir)) {
      const candidate = root + rel
      if (!candidate.startsWith(head) || !candidate.endsWith(tail)) continue
      const stem = candidate.slice(head.length, candidate.length - tail.length)
      if (stem === '') continue
      matched++
      if (matchingExportKey(key.replace('*', stem), keys) !== key) continue
      const browserFile = target.browser === undefined ? undefined : path.resolve(dir, target.browser.replace('*', stem))
      entries.push({
        specifier: base.replace('*', stem),
        file: path.resolve(dir, candidate),
        ...(browserFile === undefined || !existsSync(browserFile) ? {} : { browser: browserFile }),
      })
    }
    if (matched === 0) throw unbuilt(`no file under ${rootDir} matches it`)
  }
  return entries
}

/**
 * The alias maps that keep one copy of each family package the app links itself
 * (`src/site/linked.ts`'s `linkedPackages`). A package linked from a sibling checkout resolves its
 * own family imports from its real path, through that checkout's dev links, so without these a
 * second copy of `@adh-sdk/data` (and its React Query context) loads beside the app's.
 *
 * For each name it reads `realpath(<appDir>/node_modules/<name>)/package.json` `exports` and maps
 * every export to a concrete file in the app's copy, walking each condition object in its own key
 * order against the conditions the bundler would have active (`development` or `production`,
 * `import`, `module`, `default`, with `node` on the server); the client's `browser` target is kept
 * beside it when it differs. An export whose `react-server` target differs from its server target
 * throws, by name: neither alias map can give the RSC layer its own file. Wildcard keys are
 * expanded into one specifier per matching file, leaving out any that Node would match against
 * another key (an exact one, or a more specific pattern such as a `null` exclusion), so neither bundler's wildcard alias syntax is
 * relied on. Webpack keys end in `$` (exact: a plain key is a prefix match and would rewrite
 * `@adh-sdk/data/query` into `<file>/query`). A name with no `node_modules` entry throws, by name,
 * and so does a wildcard key whose target directory is missing or holds no matching file (an
 * unbuilt dist): the message says to run `build:shared` first. The wildcards are expanded from the
 * files on disk when the config loads, so a file added during a `next dev` session needs a restart.
 */
export function frameLinkedAliases(
  appDir: string,
  linkedPackages: readonly string[],
  opts: { production: boolean },
): FrameLinkedAliases {
  // The app's REAL path, because every target below is one (`realpathSync` in `linkedEntries`).
  // Relating a logical app path to a physical target — macOS's `/var` against `/private/var`, or a
  // checkout reached through a symlink — climbs out of the project (`./../../private/var/...`),
  // above `turbopack.root`, where Turbopack refuses the alias or loads a second copy.
  let app: string
  try {
    app = realpathSync(path.resolve(appDir))
  } catch {
    throw new Error(`frameLinkedAliases: the app directory ${path.resolve(appDir)} does not exist`)
  }
  const entries = linkedPackages.flatMap((name) => linkedEntries(app, name, opts.production))
  const relative = (file: string): string => './' + path.relative(app, file).split(path.sep).join('/')
  const turbopack: Record<string, FrameTurbopackAlias> = {}
  for (const entry of entries) {
    turbopack[entry.specifier] =
      entry.browser === undefined
        ? relative(entry.file)
        : { browser: relative(entry.browser), default: relative(entry.file) }
  }
  return {
    turbopack,
    webpack(isServer: boolean): Record<string, string> {
      const map: Record<string, string> = {}
      for (const entry of entries) {
        map[`${entry.specifier}$`] = !isServer && entry.browser !== undefined ? entry.browser : entry.file
      }
      return map
    },
  }
}
