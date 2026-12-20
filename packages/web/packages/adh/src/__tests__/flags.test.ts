import { describe, expect, it } from 'vitest'
import { FLAG, type FlagKey } from '../flags'

describe('@adh-sdk/adh/flags', () => {
  it('pins every flag key to the name the backend gives it (migration 0346)', () => {
    expect(FLAG).toEqual({
      // The sign-in keys (each method, signups and invitations) are deliberately absent:
      // sign-in reads the location's sign-in settings (tenant isolation phase 7).
      // `show_bitbag` is deliberately absent: bitbag stopped being flag-gated when he
      // became a permanent footer fixture (BitbagDock), so the key was retired rather
      // than left as a switch that no longer switches anything. See footerBitbag.test.tsx,
      // which proves the footer ignores a stale disabled row still sitting in the table.
      landingSiteExplorerDiagram: 'ui-landing-site-explorer-diagram',
      useHierarchicalMenuDetailsView: 'ui-hierarchical-menu-details-view',
    })
  })

  it('types FlagKey as the value union', () => {
    const key: FlagKey = FLAG.landingSiteExplorerDiagram
    expect(key).toBe('ui-landing-site-explorer-diagram')
  })
})
