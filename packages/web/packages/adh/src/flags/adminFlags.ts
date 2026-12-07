import { publicJson } from '@adh-sdk/auth/client'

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
 * The admin site's own flags: the Operators ecosystem's flag table, which holds the admin
 * console's sign-in methods. The hub's flags (and every other site's) are read by
 * {@link FeatureFlagsProvider} from `/api/v1/feature_flags`; these are a different table, read
 * from a different place, because the page that needs them is the admin console's signed-out
 * login, which has no session and no same-origin proxy to the backend.
 *
 * `GET <apiBase>/system/feature-flags?scope=admin` is public: it answers the Operators
 * ecosystem's rows and nothing else, with or without a credential (adhbackend
 * `routes/systemConfig.ts`, the `scope === 'admin'` branch). It is read through `publicJson`, so
 * no caller's token is sent. `apiBase` is the backend origin the caller names (the public auth
 * host for the admin login); a trailing slash on it is dropped so the path is joined once.
 *
 * Throws on a failed read (`AuthHttpError` on a non-ok response): the caller decides what a
 * failure means. {@link FeatureFlagsProvider} reads it as "no flags on".
 */
export async function readAdminFlags(apiBase: string): Promise<AdminFlag[]> {
  // `no-store`: the sign-in methods are a live switchboard, so a cached answer is a stale gate.
  const rows = await publicJson<AdminFlag[]>(adminFlagsUrl(apiBase), { cache: 'no-store' })
  return Array.isArray(rows) ? rows : []
}
