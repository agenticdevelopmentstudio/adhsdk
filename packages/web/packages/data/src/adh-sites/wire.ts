// The ADH Sites wire shapes a site's reader sees: the site, its data, its logs, its files and its
// stream's events. Hand-written, as every client in this package (see ../sets/wire.ts), from
// adhbackend `lib/sites/wire.ts` (data, logs, files: shared by the manager's and the visitor's
// routes), `lib/sites/visitorModel.ts` (the visitor's `Site`) and `lib/sites/siteStreamWatch.ts`
// (the stream's events).

/** Who is reading which site: a visitor by the owner's handle, or a manager by ecosystem. */
export type AdhSiteTarget =
  | { kind: 'visitor'; owner: string; slug: string }
  | { kind: 'manager'; ecosystemId: string; slug: string }

export type AdhSiteState = 'active' | 'inactive' | 'archived'
export type AdhSiteVisibility = 'ecosystem' | 'hub' | 'public'
export type AdhSiteColorMode = 'system' | 'light' | 'dark'

/**
 * Where a site is served on the hub: `/<ecosystem>/sites/<site>` (adhbackend `SiteAddress`,
 * migration 0341). `ecosystem` is the site's ECOSYSTEM's handle, not the workspace's; for a
 * workspace's own ecosystem the two are the same word. Build a site's URL from `path`, never from
 * the workspace slug.
 */
export interface AdhSiteAddress {
  ecosystem: string
  site: string
  path: string
}

/**
 * How an ecosystem is named in its sites' addresses (adhbackend `SiteEcosystemAddress`,
 * `GET/PUT /api/ecosystem/sites/<eco>/address`). `fromWorkspace` is true for a workspace's own
 * ecosystem: its handle is the workspace's name, and the backend refuses a change to it.
 */
export interface AdhSiteEcosystemAddress {
  handle: string
  fromWorkspace: boolean
  /** The ecosystem's sites list: `/<handle>/sites`. */
  path: string
}

/**
 * A site as either reader gets it, with its `document` (the single read). The manager's `Site`
 * carries more (the lifespan, the schedule, the clocks); only what a renderer needs is typed here.
 * `owner` and `canManage` come only on the visitor's read.
 */
export interface AdhSiteRecord {
  id: string
  slug: string
  title: string
  /** Null on the visitor's read of a site with none; the manager's read sends a string. */
  description: string | null
  templateKey: string | null
  themeKey: string | null
  colorMode: AdhSiteColorMode
  visibility: AdhSiteVisibility
  state: AdhSiteState
  revision: number
  updatedAt: string | null
  /** The site document. Unknown here: the renderer validates it against the catalog. */
  document?: unknown
  /**
   * Where the site is served now. A read by an older address (the workspace's, or a handle the
   * ecosystem gave up) answers the site with this, and the page redirects to `path`. Null only on
   * the manager's read of a workspace ecosystem whose owner has no slug.
   */
  address?: AdhSiteAddress | null
  /** The visitor's read only: the workspace the site belongs to. */
  owner?: { kind: 'customer' | 'organization'; handle: string } | { kind: string; id: string }
  /** The visitor's read only: whether the caller manages the site's ecosystem. */
  canManage?: boolean
}

/** `GET .../{site}`: `{ site }`. */
export interface AdhSiteResponse {
  site: AdhSiteRecord
}

/** Each data document's metadata, without its value. */
export interface AdhSiteDataDocument {
  key: string
  format: string
  revision: number
  bytes: number
  updatedAt: string | null
}

/** `GET .../data`: the values by key, and each document's metadata. */
export interface AdhSiteDataResponse {
  data: Record<string, unknown>
  documents: AdhSiteDataDocument[]
}

export type AdhSiteLogKind = 'info' | 'start' | 'ok' | 'warn' | 'error'

/** One log line. `seq` rises within a stream, and is the cursor for `?after=`. */
export interface AdhSiteLogLine {
  seq: number
  kind: AdhSiteLogKind
  text: string
  at: string | null
}

/** One log stream and its cursor. */
export interface AdhSiteLogStream {
  stream: string
  lastSeq: number
  updatedAt: string | null
}

/** `GET .../logs`. */
export interface AdhSiteLogStreamsResponse {
  streams: AdhSiteLogStream[]
}

/** `GET .../logs/:stream?after=&limit=`: oldest first. */
export interface AdhSiteLogLinesResponse {
  stream: string
  lines: AdhSiteLogLine[]
}

/**
 * One site file. Its bytes are read by `id` from the hub's content route,
 * `…/<site>/files/<id>/content` (the owner's, the signed-in visitor's or the public one); a file
 * replaced at the same path gets a new `id`. The backend still sends a presigned `url` until
 * adh-sites-storage phase 8 removes it; nothing reads it, so it is not typed.
 */
export interface AdhSiteFile {
  id: string
  path: string
  contentType: string
  sizeBytes: number
  status: string
  updatedAt: string | null
}

/** `GET .../files`. */
export interface AdhSiteFilesResponse {
  files: AdhSiteFile[]
}

// ── The manager's site (ADH Sites phase 8) ───────────────────────────────────
// From adhbackend `lib/sites/model.ts` (`SiteJson`, `siteUpdateSchema`, `siteSettingsSchema`) and
// `lib/sites/schedule.ts` (`SiteSchedule`).

/** A site's timers, in minutes (5 to 525600). `null` turns that timer off. */
export interface AdhSiteLifespan {
  inactiveAfterMinutes: number | null
  restartOnPush: boolean
  archiveAfterMinutes: number | null
}

/** When the sweep next acts on a site. At most one is set; computed by the backend, never stored. */
export interface AdhSiteSchedule {
  inactivatesAt: string | null
  archivesAt: string | null
  deletesAt: string | null
}

/** The manager's `Site`. `document` comes only on the single read. */
export interface AdhManagedSite {
  id: string
  ecosystemId: string
  owner: { kind: string; id: string }
  /** Where the site is served. Null only when a workspace ecosystem's owner has no slug. */
  address: AdhSiteAddress | null
  slug: string
  title: string
  description: string
  templateKey: string | null
  themeKey: string | null
  colorMode: AdhSiteColorMode
  visibility: AdhSiteVisibility
  state: AdhSiteState
  revision: number
  lifespan: AdhSiteLifespan
  lastActivityAt: string | null
  stateChangedAt: string | null
  schedule: AdhSiteSchedule
  createdBy: string
  createdAt: string | null
  updatedAt: string | null
  document?: unknown
}

/** `GET /api/ecosystem/sites/<eco>`: one page of sites. */
export interface AdhManagedSitesPage {
  sites: AdhManagedSite[]
  nextCursor: string | null
}

/** An ecosystem's Sites settings: days an archived site waits before it is deleted (1 to 365). */
export interface AdhSitesSettings {
  archivedDeleteAfterDays: number
}

/**
 * The body of `PATCH …/<slug>`: every field optional, at least one present (the backend refuses an
 * empty body). No `state`: that is `POST …/state`. `document: null` is refused.
 */
export interface AdhManagedSiteUpdate {
  title?: string
  slug?: string
  description?: string
  themeKey?: string | null
  colorMode?: AdhSiteColorMode
  visibility?: AdhSiteVisibility
  lifespan?: Partial<AdhSiteLifespan>
  templateKey?: string | null
  document?: unknown
}

// ── Creating a site, checking a layout, and uploading files (ADH Sites phase 9) ──────────────
// From adhbackend `lib/sites/model.ts` (`siteCreateSchema`), `lib/sites/document/validate.ts`
// (`SiteDocumentFault`) and `routes/sites.ts` (the validate and files routes).

/**
 * The body of `POST /api/ecosystem/sites/<eco>`: `title` required, the rest optional. Without a
 * `slug` the backend derives one from the title; a reserved slug is a 422.
 */
export interface AdhManagedSiteCreate {
  title: string
  slug?: string
  description?: string
  themeKey?: string | null
  colorMode?: AdhSiteColorMode
  visibility?: AdhSiteVisibility
  lifespan?: Partial<AdhSiteLifespan>
  templateKey?: string | null
  document?: unknown
}

/**
 * One fault the backend's document validator found (`SiteDocumentFault`): `pointer` is an RFC 6901
 * JSON Pointer into the document (`/elements/hero/props/title`, or `` for the whole), `code` one of
 * its fault codes (`unknown_element`, `missing_prop`, `invalid_prop`, `too_large`, …).
 */
export interface AdhSiteValidationError {
  pointer: string
  code: string
  message: string
}

/**
 * `POST …/<eco>/validate`: `{ valid: true }`, or `{ valid: false, errors, truncated? }` (at most
 * 100 faults; `truncated` when there were more).
 */
export interface AdhSiteValidation {
  valid: boolean
  errors?: AdhSiteValidationError[]
  truncated?: boolean
}

/** A row of the visitor's list, `GET /api/sites/<owner>` (adhbackend `VisitorSiteJson`). */
export interface AdhOwnerSite {
  id: string
  owner: { kind: 'customer' | 'organization'; handle: string }
  /**
   * Where the site is served now: link to `address.path`. Absent from a backend older than
   * migration 0341, whose sites are all at `/<owner.handle>/sites/<slug>`, and null when the
   * backend cannot name the address.
   */
  address?: AdhSiteAddress | null
  slug: string
  title: string
  description: string | null
  templateKey: string | null
  themeKey: string | null
  colorMode: AdhSiteColorMode
  visibility: AdhSiteVisibility
  state: AdhSiteState
  revision: number
  updatedAt: string | null
  canManage: boolean
}

/** `GET /api/sites/<owner>`: one page of the sites the caller may see. */
export interface AdhOwnerSitesPage {
  sites: AdhOwnerSite[]
  nextCursor: string | null
}

// ── The stream's events ──────────────────────────────────────────────────────

/** The `site` event, and the site part of `ready`. */
export interface AdhSiteStreamSite {
  state: AdhSiteState
  revision: number
}

/** `ready`: the site's head and each log stream's cursor. */
export interface AdhSiteStreamReady {
  site: AdhSiteStreamSite
  streams: { stream: string; lastSeq: number }[]
}

/** `data`: a key's new value, or that it was deleted. */
export type AdhSiteStreamData =
  | { key: string; format: string; value: unknown; revision: number; deleted?: undefined }
  | { key: string; deleted: true }

/** `log`: new lines for one stream, at most 500 an event, in order. */
export interface AdhSiteStreamLog {
  stream: string
  lines: AdhSiteLogLine[]
}

/** `file`: a path changed, or was deleted. */
export interface AdhSiteStreamFile {
  path: string
  deleted?: true
}

/** Every event name a site stream sends. */
export const ADH_SITE_STREAM_EVENTS = [
  'ready',
  'data',
  'log',
  'file',
  'site',
  'resync',
  'deleted',
  'unavailable',
] as const

/** The closing events: `deleted` on the manager stream, `unavailable` on the visitor's. */
export const ADH_SITE_STREAM_CLOSING_EVENTS = ['deleted', 'unavailable'] as const
