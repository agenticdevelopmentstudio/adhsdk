'use client'

import { useEffect, useState } from 'react'
import { apiUrl } from '@adh-sdk/auth/client'
import { principalFromOrgCard, principalFromUserCard, type OrgCardBody, type UserCardBody } from './normalize'
import type { ProfilePrincipal } from './types'

/** What {@link usePublicPrincipal} answers: the principal once `found`, else null. */
export type PublicPrincipalResult =
  | { status: 'loading'; principal: null }
  | { status: 'found'; principal: ProfilePrincipal }
  | { status: 'missing'; principal: null }
  | { status: 'error'; principal: null }

const LOADING: PublicPrincipalResult = { status: 'loading', principal: null }

/**
 * A slug's principal as the ANONYMOUS public sees it, looked up in the browser: the user with that
 * handle (`/api/v1/users?handle=`), else the organization with that slug
 * (`/api/v1/organizations?slug=`), the same order and the same one-slug-namespace assumption
 * `fetchPublicPrincipal` makes on the server.
 *
 * Four outcomes, deliberately not three:
 *   - `found`: either lookup answered.
 *   - `missing`: both answered 404. "No such principal" and "not visible to you" are the same
 *     answer on purpose; telling an anonymous caller that a slug exists but is hidden is itself
 *     the disclosure the visibility switch exists to prevent.
 *   - `error`: anything else (a 5xx, a network failure). It is not `missing`: a caller that drew
 *     "not found" for it would read as "you typed it wrong" when the truth is "we are down".
 *
 * Plain `fetch` with no credential, so it needs no AuthProvider and answers the same for a
 * signed-in viewer. The signed-in widening (a `hub` profile, hub-audience fields) is
 * `useViewerPrincipal`'s job; a caller that wants it runs both, as `ProfileFallback` does.
 *
 * A change of `slug` answers `loading` on that same render and abandons the previous lookup, so the
 * old slug's principal is never shown under the new one. The answer is kept with the slug it is for
 * and derived from it, rather than reset by an effect a render too late.
 */
export function usePublicPrincipal(slug: string): PublicPrincipalResult {
  const [answer, setAnswer] = useState<{ slug: string; result: PublicPrincipalResult } | null>(null)

  useEffect(() => {
    let cancelled = false
    const settle = (next: PublicPrincipalResult) => {
      if (!cancelled) setAnswer({ slug, result: next })
    }
    void (async () => {
      try {
        const encoded = encodeURIComponent(slug)
        const users = await fetch(apiUrl(`/api/v1/users?handle=${encoded}`))
        if (cancelled) return
        if (users.ok) {
          const body = (await users.json()) as UserCardBody
          return settle({ status: 'found', principal: principalFromUserCard(body) })
        }
        if (users.status !== 404) return settle({ status: 'error', principal: null })

        const orgs = await fetch(apiUrl(`/api/v1/organizations?slug=${encoded}`))
        if (cancelled) return
        if (orgs.ok) {
          const body = (await orgs.json()) as OrgCardBody
          return settle({ status: 'found', principal: principalFromOrgCard(body) })
        }
        settle({ status: orgs.status === 404 ? 'missing' : 'error', principal: null })
      } catch {
        settle({ status: 'error', principal: null })
      }
    })()
    return () => {
      cancelled = true
    }
  }, [slug])

  return answer?.slug === slug ? answer.result : LOADING
}
