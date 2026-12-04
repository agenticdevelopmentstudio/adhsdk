/** Every frontend feature-flag key, in one place. A key MISSING from the delivered set means
 *  DISABLED — flags are opt-in, so a backend that is down or a flag nobody has created yet both
 *  read as "off" rather than accidentally exposing an ungated feature.
 *
 *  These are the `key` column of `system.feature_flags`; the admin console writes them and
 *  GET /v1/feature_flags (public, unauthenticated) delivers the enabled ones. */
export const FLAG = {
  newUserSignups: 'users-signups',
  newUserInvitations: 'users-invitations',
  emailAuth: 'auth-email',
  githubOauth: 'auth-github',
  googleOauth: 'auth-google',
  appleOauth: 'auth-apple',
  gitlabOauth: 'auth-gitlab',
  bitbucketOauth: 'auth-bitbucket',
  microsoftOauth: 'auth-microsoft',
  /** Shows the "Sign in with a passkey" option on the hub login card
   *  (LoginPage → LoginCard `onPasskeyLogin`). Off ⇒ the passkey button is hidden. */
  enablePasskeySignin: 'auth-passkey',
  /** Shows the "Continue with a token" option on the hub login card (LoginPage →
   *  LoginCard `showToken`), and gates POST /oauth/signin/login/token on the AS.
   *  Off (or no row) ⇒ the button is hidden and the route answers 403. */
  enableTokenSignin: 'auth-token',
  /** Shows the interactive concept-graph explorer on the logged-out landings
   *  (MarketingLanding → LandingHeroGate). Off ⇒ every site renders the static
   *  hero; the diagram is parked pending further design. */
  landingSiteExplorerDiagram: 'ui-landing-site-explorer-diagram',
  /** Picks which hierarchical view every topic/detail stack on the platform renders: on ⇒ the
   *  cascading Hierarchical Menu Details View (HMDV), off ⇒ the classic Hierarchical Topic Detail
   *  (HTDV). One switch for every stack — the hub's workspace home and shell, the debug console,
   *  the builds/status boards, and the toolkit's own explorers (see HierarchicalDetailView).
   *  Off is the shipped view; the menu cascade is the experiment. */
  useHierarchicalMenuDetailsView: 'ui-hierarchical-menu-details-view',
} as const

export type FlagKey = (typeof FLAG)[keyof typeof FLAG]
