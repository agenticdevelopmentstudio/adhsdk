import { describe, expect, it } from 'vitest'
import { FLAG, type FlagKey } from '../flags'

describe('@adh-sdk/adh/flags', () => {
  it('keeps every shipped flag key byte-identical to the pre-split vocabulary', () => {
    expect(FLAG).toEqual({
      newUserSignups: 'users-signups',
      newUserInvitations: 'users-invitations',
      emailAuth: 'auth-email',
      githubOauth: 'auth-github',
      googleOauth: 'auth-google',
      appleOauth: 'auth-apple',
      gitlabOauth: 'auth-gitlab',
      bitbucketOauth: 'auth-bitbucket',
      microsoftOauth: 'auth-microsoft',
      enablePasskeySignin: 'auth-passkey',
      enableTokenSignin: 'auth-token',
      // `show_bitbag` is deliberately absent: bitbag stopped being flag-gated when he
      // became a permanent footer fixture (BitbagDock), so the key was retired rather
      // than left as a switch that no longer switches anything. See footerBitbag.test.tsx,
      // which proves the footer ignores a stale disabled row still sitting in the table.
      landingSiteExplorerDiagram: 'ui-landing-site-explorer-diagram',
      useHierarchicalMenuDetailsView: 'ui-hierarchical-menu-details-view',
    })
  })

  it('types FlagKey as the value union', () => {
    const key: FlagKey = FLAG.enablePasskeySignin
    expect(key).toBe('auth-passkey')
  })
})
