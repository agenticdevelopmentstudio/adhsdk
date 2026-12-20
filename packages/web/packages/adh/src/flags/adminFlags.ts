import { authedJson, publicJson, withSiteToken } from '@adh-sdk/auth/client'

/** One row of the admin site's flag table, as the public read answers it. */
export interface AdminFlag {
  key: string
  description: string
  enabled: boolean
}

/** The public read's address at `apiBase`, a trailing slash on the base dropped. */
export function adminFlagsUrl(apiBase: string): string {
  return `${apiBase.replace(/\/+$/, '')}/system/feature-flags?scope=admin`
}

/**
 * Who a flag read is made as. A signed-in read carries the user's bearer (`{ user: true }`) and
 * nothing else; a signed-out read carries the site's token (`{ siteToken }`) and no bearer. One
 * or the other, never both: the site token is not sent in place of the user's token.
 */
export type FlagReadAs = { user: true } | { siteToken: string }

/**
 * The admin site's own flags: the Operators ecosystem's flag table. The hub's flags (and every
 * other site's) are read by {@link FeatureFlagsProvider} from `/api/v1/feature_flags`; these are
 * a different table, read from a different place, because the admin console's signed-out login
 * has no same-origin proxy to the backend.
 *
 * `GET <apiBase>/system/feature-flags?scope=admin` is token-gated (adhbackend
 * `requireReadToken`): signed out, it answers the admin site's public-facing rows to a request
 * carrying the admin site's token in `X-ADH-Site-Token`, and 401 to one with no token; signed in,
 * the operator's bearer reads every row it may read. `as` says which (see {@link FlagReadAs}).
 * `apiBase` is the backend origin the caller names (the public auth host for the admin login); a
 * trailing slash on it is dropped so the path is joined once.
 *
 * The answer is a bare JSON array of rows, `{ id, key, description, enabled, createdAt,
 * updatedAt }`, every one of `key`, `description` and `enabled` non-null. Any other body is
 * rejected with {@link AdminFlagsShapeError} rather than read as an empty table: an empty table
 * is a real answer, and a body of the wrong shape must not be mistaken for it.
 *
 * Throws on a failed read (`AuthHttpError` on a non-ok response, `AdminFlagsShapeError` on a
 * body that is not that array): the caller decides what a failure means.
 * {@link FeatureFlagsProvider} reads it as "no flags on".
 */
export async function readAdminFlags(apiBase: string, as: FlagReadAs): Promise<AdminFlag[]> {
  const url = adminFlagsUrl(apiBase)
  // `no-store`: the flags are a live switchboard, so a cached answer is a stale gate.
  const init: RequestInit = { cache: 'no-store' }
  const body =
    'user' in as
      ? await authedJson<unknown>(url, init)
      : await publicJson<unknown>(url, withSiteToken(init, as.siteToken))
  return parseAdminFlags(body, url)
}

/** A body from the admin flag read that is not the array of rows the backend answers. */
export class AdminFlagsShapeError extends Error {
  constructor(url: string, detail: string) {
    super(`Admin feature flags from ${url}: ${detail}`)
    this.name = 'AdminFlagsShapeError'
  }
}

/** `body` as the admin flag rows, or an {@link AdminFlagsShapeError} naming what is wrong. */
function parseAdminFlags(body: unknown, url: string): AdminFlag[] {
  if (!Array.isArray(body)) {
    const kind = body === null ? 'null' : typeof body
    throw new AdminFlagsShapeError(url, `expected an array of flag rows, got ${kind}`)
  }
  return body.map((row: unknown, i): AdminFlag => {
    if (typeof row !== 'object' || row === null) {
      throw new AdminFlagsShapeError(url, `row ${i} is not an object`)
    }
    const { key, description, enabled } = row as Record<string, unknown>
    if (typeof key !== 'string') throw new AdminFlagsShapeError(url, `row ${i} has no string \`key\``)
    if (typeof description !== 'string') {
      throw new AdminFlagsShapeError(url, `row ${i} (${key}) has no string \`description\``)
    }
    if (typeof enabled !== 'boolean') {
      throw new AdminFlagsShapeError(url, `row ${i} (${key}) has no boolean \`enabled\``)
    }
    return { key, description, enabled }
  })
}
