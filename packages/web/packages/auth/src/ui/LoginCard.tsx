'use client'

import {
  useEffect,
  useRef,
  useState,
  useSyncExternalStore,
  type FormEvent,
  type ReactElement,
  type ReactNode,
} from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { noAutofillProps } from '@adh-sdk/ui/lib/autofill'
import { reportUnexpectedAuthError } from '../report'
import { AuthHttpError } from '../client'
import {
  centralCompleteMfaCode,
  centralCompleteMfaPasskey,
  centralEmailLogin,
  centralLoginTarget,
  centralPasswordlessPasskey,
  centralSendMfaSms,
  centralTokenLogin,
  isCentralClientRefusal,
  providerSigninUrl,
  readCentralParams,
  type CentralLoginTarget,
} from '../sso'
import type { MfaChallenge } from '../mfa'
import { MfaStep, type MfaOperations } from './MfaStep'
import { GithubIcon } from './GithubIcon'
import { EmailIcon, PasskeyIcon, TokenIcon } from './MethodIcons'

/** Which part of the card is showing: the list of every way in, or one credential
 *  method's own form. Providers have no form — their button leaves for the provider. */
type CardView = 'list' | 'email' | 'passkey' | 'token'

// The relayed query never changes while the login page is open, so there is nothing to
// subscribe to. The store exists for its server snapshot: the server render and the
// hydration pass cannot see the query, so they read UNKNOWN (undefined) rather than "not
// relayed", and anything that depends on the relay stays out of the HTML until the browser
// has read the real query. Reading "not relayed" instead put a hub sign-up link in the HTML
// of every relayed login, which then vanished from under the reader on hydration.
const subscribeNever = (): (() => void) => () => {}
const readRelayedClientId = (): string | null => readCentralParams()?.clientId ?? null
const readRelayUnknown = (): string | null | undefined => undefined

/** A login result that is a pending second-factor challenge rather than a session. */
function isMfaChallenge(v: unknown): v is MfaChallenge {
  return typeof v === 'object' && v !== null && 'mfaRequired' in v
}

/**
 * How a credential login COMPLETES.
 *
 * `'central'` (the default, and the only correct value for a site in the fleet)
 * posts the authorization server, which sets the central session cookie on its own
 * host and hands back a one-time exchange code for the callback. That central
 * session is the entire reason a visitor who signs in on one site is recognised on
 * the next one; a login that skips it is signed in exactly once, wherever it
 * happened, and anonymous everywhere else.
 *
 * `'in-site'` calls {@link LoginCardProps.onEmailLogin} instead and mints only the
 * calling app's own session. It exists for an app that IS its own authorization
 * server — the builder, which has its own credentials, its own OAuth client and no
 * relationship to the central session — and is a DECLARED exception, spelled out at
 * the one call site that wants it, never a mode a page falls into by accident.
 */
export type LoginMode = 'central' | 'in-site'

export interface LoginCardProps {
  /** OAuth client id used to build the GitHub start URL. */
  clientId: string
  /**
   * Absolute base URL of the login/OAuth API (e.g.
   * `https://api.agenticdeveloperhub.com`). The GitHub redirect flow's
   * `/start` and `/callback` must share a host (the OAuth state cookie is
   * host-only), so the browser is sent directly here rather than through the
   * same-origin `/api` data proxy. Typically wired from `NEXT_PUBLIC_AUTH_API_URL`.
   *
   * When omitted the resolution is the package-wide one (`asEndpoint`): that same
   * env var, then a same-origin relative path (local dev). It is NOT prop-only —
   * an omitted prop in a build that inlined `NEXT_PUBLIC_AUTH_API_URL` sends the
   * browser to the AS host, not to `/api`. That is deliberate: every other AS call
   * in this package (`beginLogin`, `ssoSwitchUrl`, `centralEmailLogin`) already
   * resolves that way, and a card that disagreed would split `/start` from
   * `/callback` across two hosts — which the host-only OAuth state cookie cannot
   * survive. Pass the prop explicitly to be unambiguous.
   */
  authApiBase?: string
  /** Where a credential login is completed — see {@link LoginMode}. Default 'central'. */
  loginMode?: LoginMode
  /** IN-SITE MODE ONLY: called with the entered identifier (email, user id/slug, or
   *  phone) + password on submit (wire to useAuth().login — the backend classifies the
   *  identifier). Unused in central mode, where the authorization server verifies the
   *  credentials; required in in-site mode, which throws without it rather than
   *  appearing to log in. */
  onEmailLogin?: (identifier: string, password: string) => Promise<unknown>
  /** IN-SITE MODE ONLY: passwordless passkey sign-in (wire to useAuth().loginWithPasskey).
   *  Central mode runs the same ceremony against the AS instead, so it needs no handler —
   *  use {@link LoginCardProps.showPasskey} to show the button there. */
  onPasskeyLogin?: (identifier: string) => Promise<unknown>
  /** Show the "Continue with a passkey" method. Defaults to `Boolean(onPasskeyLogin)`,
   *  which is the whole story in in-site mode; central mode has no handler to infer it
   *  from, so a site gating passkeys behind a feature flag passes the flag's answer
   *  here. Independent of {@link LoginCardProps.showEmail}: the passkey is its own method in
   *  the list, no longer a button inside the email form, so `showEmail={false}` does not hide
   *  it. A host that wants neither passes `showPasskey={false}` too. */
  showPasskey?: boolean
  /** Show the "Continue with a token" method (default false): sign-in with one of the
   *  person's own personal API tokens, for a model driving a browser. Central mode only —
   *  the authorization server is what checks the token — so in-site mode never shows it.
   *  The hub passes its `enable_token_signin` flag's answer; the AS refuses the route
   *  while that flag is off, so the two agree. */
  showToken?: boolean
  /** Where to navigate after a successful email login. */
  postLoginRedirect: string
  /** OAuth provider id (default "github"). */
  githubProviderId?: string
  /** Path the OAuth callback returns to (default "/auth/callback"). */
  callbackPath?: string
  /** Show the "Continue with email" method and its email/password form (default true). It
   *  gates email alone: the passkey and token methods have their own gates
   *  ({@link LoginCardProps.showPasskey}, {@link LoginCardProps.showToken}). */
  showEmail?: boolean
  /**
   * The set of sign-in methods is not KNOWN yet (default false).
   *
   * `showEmail` / `showGithub` / `oauthProviders` are gates, so each answers "hidden"
   * both when a method is off and while its feature flag is still in flight. On a card
   * whose gated methods ARE the entire body, those two produce the same render — a
   * heading over an empty card, with nothing to sign in with and no reason given. A
   * host that reads its flags asynchronously passes the in-flight case here instead, and
   * the card says it is still loading rather than silently claiming there is no way in.
   */
  methodsPending?: boolean
  /** Show the "Continue with GitHub" button (default true). */
  showGithub?: boolean
  /** Optional explicit list of OAuth providers to render. Each routes through the
   *  same central-AS start with its `id` as the providerId. When provided, this list
   *  REPLACES the single built-in GitHub button, so the host page controls exactly
   *  which providers appear (e.g. gated by feature flags). Backward-compatible:
   *  omit it and the `showGithub` GitHub button renders as before. */
  oauthProviders?: { id: string; label: string; icon?: ReactNode }[]
  /** Optional alert rendered at the top of the card — e.g. a backend-connectivity
   *  problem that will prevent login from completing. Surfaced by the host page so
   *  a misconfigured/unreachable backend shows a clear reason instead of a dead
   *  button. */
  notice?: ReactNode
  /** Show the "Sign up" affordance linking to signupHref (default false). */
  showSignup?: boolean
  /** Target for the Sign up link (default "/signup"). */
  signupHref?: string
  /**
   * Local mode: when set, the GitHub button navigates straight here (e.g. a
   * self-enclosed app's own `/api/auth/github/start`) instead of the central-AS
   * `/oauth/signin/start` flow. Use for apps that are their own OAuth client.
   */
  githubStartHref?: string
  /**
   * What the identifier field accepts. `'email'` (default) is an email-only field:
   * `type="email"` with native browser validation and an "Email" label — the right
   * choice for a site whose backend authenticates by email only. `'identifier'`
   * accepts an email, a user id (slug), OR a verified phone: `type="text"` (native
   * email validation would block a slug/phone before submit), a broader default
   * label, and the identifierHint. A site must opt IN to `'identifier'` — the
   * default never advertises login methods a plain email backend can't accept.
   */
  identifierMode?: 'email' | 'identifier'
  /** Copy overrides. */
  heading?: string
  subheading?: string
  /** The email method's button in the list, and its form's title.
   *  Default: "Continue with email" */
  emailButtonLabel?: string
  githubButtonLabel?: string
  dividerLabel?: string
  /** Label for the identifier field (the email form's and the passkey form's). Defaults
   *  to "Email" in email mode, or "Email, user ID, or phone" in identifier mode. */
  emailLabel?: string
  /** Helper text under the email form's identifier field noting the accepted login
   *  forms. Defaults to empty in email mode, or an email/user-id/phone blurb in
   *  identifier mode. Pass an empty string to suppress it. */
  identifierHint?: string
  passwordLabel?: string
  /** The passkey method's button in the list, and its form's title.
   *  Default: "Continue with a passkey" */
  passkeyButtonLabel?: string
  /** Helper text under the passkey form's identifier field.
   *  Default: "Your browser will ask for the passkey saved for this account." */
  passkeyHint?: string
  /** The token method's button in the list, and its form's title.
   *  Default: "Continue with a token" */
  tokenButtonLabel?: string
  /** Label for the token field. Default: "Token" */
  tokenLabel?: string
  /** Helper text under the token field. */
  tokenHint?: string
  /** The one message for every refused token, whatever the reason, so a guesser learns
   *  nothing from it. */
  tokenRefusedLabel?: string
  /** Error shown when the token form is submitted empty. Default: "Paste a token to sign in." */
  tokenRequiredLabel?: string
  /** The submit button of every method's form. Default: "Log in" */
  submitLabel?: string
  /** The way back from a method's form to the list. Default: "← All sign-in options" */
  backLabel?: string
  signupPromptLabel?: string
  signupLinkLabel?: string
  /** Label shown inside the submit button while logging in. Default: "Logging in…" */
  loadingLabel?: string
  /** Body copy while {@link LoginCardProps.methodsPending} is true.
   *  Default: "Loading sign-in options…" */
  methodsPendingLabel?: string
  /** Error shown when passkey sign-in is attempted without an identifier.
   *  Defaults per identifierMode. */
  passkeyEmailRequiredLabel?: string
  /** Error shown when passkey sign-in fails. Default: "Passkey sign-in failed." */
  passkeyFailedLabel?: string
  /** Shown in place of the credential methods once the authorization server has said this
   *  login's client does not sign in with a password, a passkey or a token, when the card
   *  still has provider buttons to offer. */
  credentialsRefusedLabel?: string
  /** The same, when the card has no provider buttons either, so nothing is left to sign in
   *  with here: the card says so rather than going blank. */
  noMethodsLabel?: string
}

export function LoginCard({
  clientId,
  authApiBase,
  loginMode = 'central',
  onEmailLogin,
  onPasskeyLogin,
  showPasskey,
  showToken = false,
  postLoginRedirect,
  notice,
  githubProviderId = 'github',
  callbackPath = '/auth/callback',
  showEmail = true,
  showGithub = true,
  methodsPending = false,
  oauthProviders,
  showSignup = false,
  signupHref = '/signup',
  githubStartHref,
  identifierMode = 'email',
  heading = 'Welcome back.',
  subheading = 'Log in to your account',
  emailButtonLabel = 'Continue with email',
  githubButtonLabel = 'Continue with GitHub',
  dividerLabel = 'or',
  emailLabel,
  identifierHint,
  passwordLabel = 'Password',
  passkeyButtonLabel = 'Continue with a passkey',
  passkeyHint = 'Your browser will ask for the passkey saved for this account.',
  tokenButtonLabel = 'Continue with a token',
  tokenLabel = 'Token',
  tokenHint = 'Paste a personal token from Tokens in your hub account. Anyone with it can sign in as you, so keep it secret.',
  tokenRefusedLabel = "That token can't be used to sign in. Use a personal token with no scope that hasn't expired or been revoked.",
  tokenRequiredLabel = 'Paste a token to sign in.',
  submitLabel = 'Log in',
  backLabel = '← All sign-in options',
  signupPromptLabel = "Don't have an account?",
  signupLinkLabel = 'Sign up',
  loadingLabel = 'Logging in…',
  methodsPendingLabel = 'Loading sign-in options…',
  passkeyEmailRequiredLabel,
  passkeyFailedLabel = 'Passkey sign-in failed.',
  credentialsRefusedLabel = "This site doesn't sign in with a password, a passkey or a token. Use one of the options above.",
  noMethodsLabel = "There's no way to sign in to this site from here. Go back to the site you came from and try again.",
}: LoginCardProps): ReactElement {
  // In identifier mode the field also accepts a user id (slug) or phone, so it must
  // be type=text (native email validation would block those) and carry a broader
  // label + hint; the explicit props still override these mode defaults.
  const acceptsAnyIdentifier = identifierMode === 'identifier'
  const resolvedEmailLabel = emailLabel ?? (acceptsAnyIdentifier ? 'Email, user ID, or phone' : 'Email')
  const resolvedHint =
    identifierHint ??
    (acceptsAnyIdentifier
      ? 'Your email, your user ID, or a verified phone number with country code (e.g. +1…).'
      : '')
  const resolvedPasskeyRequiredLabel =
    passkeyEmailRequiredLabel ??
    (acceptsAnyIdentifier
      ? 'Enter your email, user ID, or phone to sign in with a passkey.'
      : 'Enter your email to sign in with a passkey.')
  const identifierInputType = acceptsAnyIdentifier ? 'text' : 'email'
  const router = useRouter()
  // The login identifier: an email, a user id (slug), or a phone number — the
  // backend classifies it, so this field applies no format validation.
  const [identifier, setIdentifier] = useState('')
  const [password, setPassword] = useState('')
  const [token, setToken] = useState('')
  // The list of methods first; picking email, passkey or token opens that method's form.
  const [view, setView] = useState<CardView>('list')
  const [error, setError] = useState<string | null>(null)
  const [isSubmitting, setIsSubmitting] = useState(false)
  // Set when password login returns a 202 second-factor challenge; swaps the card to
  // the MFA step instead of corrupting the session with the pending token.
  const [challenge, setChallenge] = useState<MfaChallenge | null>(null)
  // The target the PASSWORD step used, kept for the completion. A pending token names
  // a user and their enrolled factors — deliberately not a destination — so the AS
  // re-validates clientId + return on every step, and a completion that re-derived
  // them would deliver the exchange code to whichever site is being LOOKED at rather
  // than the one that started the login. null in in-site mode, which has no target.
  const [challengeTarget, setChallengeTarget] = useState<CentralLoginTarget | null>(null)

  const isCentral = loginMode === 'central'
  // In in-site mode the handler IS the passkey button's reason to exist; in central
  // mode there is no handler to infer from, so the host says (a site gating passkeys
  // behind a feature flag passes the flag's answer).
  // Whether the AS has refused this login's CLIENT the password and passkey routes (a
  // customer ecosystem's client signs in through its providers alone). The card cannot know
  // that ahead of time: the AS decides a client's realm from its ecosystem tag, and no route
  // answers it by slug, so a client-side list of "credential clients" was a copy that hid the
  // form from every first-party registration it did not name. The form is offered, and the
  // AS's refusal (isCentralClientRefusal) is what takes it away. In-site mode is its own
  // authorization server and never sees that refusal.
  const [credentialsRefused, setCredentialsRefused] = useState(false)
  const emailVisible = showEmail && !credentialsRefused
  // Each credential method is its own entry in the list, so each carries the AS's refusal
  // itself: a client refused the password is refused the passkey and the token too.
  const passkeyVisible = (showPasskey ?? Boolean(onPasskeyLogin)) && !credentialsRefused
  // The AS checks the token, so there is nothing for in-site mode to call.
  const tokenVisible = showToken && isCentral && !credentialsRefused
  const hasCredentialMethods = emailVisible || passkeyVisible || tokenVisible
  const hasProviders = Boolean(oauthProviders && oauthProviders.length > 0) || showGithub
  // The form showing, or the list when the picked method has since gone (the AS refused the
  // client, or the host switched the method off): never a form for a method that is hidden.
  const shownView: CardView =
    (view === 'email' && emailVisible) ||
    (view === 'passkey' && passkeyVisible) ||
    (view === 'token' && tokenVisible)
      ? view
      : 'list'
  // A secret typed or pasted into a form does not outlive it, however the form goes: the reader
  // leaving it (openView) or the method being taken away under it (here). Adjusted during
  // render, React's pattern for state derived from a change, so the stale form never paints and
  // a method that comes back opens on the list with empty fields.
  if (view !== shownView) {
    setView('list')
    setToken('')
    setPassword('')
  }

  // Where focus goes after the reader switches views: a form's first field, or, back on the
  // list, the button of the method they came from. The button just pressed leaves the page
  // with its view, which would drop keyboard focus to <body>. Only after a switch the reader
  // made (openView), never on the first render, so the card never takes focus on load.
  const pendingFocus = useRef<{ form: true } | { list: CardView } | null>(null)
  const cardRef = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const target = pendingFocus.current
    pendingFocus.current = null
    const card = cardRef.current
    if (!target || !card) return
    const el =
      'form' in target
        ? card.querySelector<HTMLElement>('.auth-card__form input')
        : card.querySelector<HTMLElement>(`[data-method="${target.list}"]`)
    el?.focus()
  }, [shownView])

  function openView(next: CardView) {
    setError(null)
    if (next !== 'token') setToken('')
    if (next !== 'email') setPassword('')
    pendingFocus.current = next === 'list' ? { list: view } : { form: true }
    setView(next)
  }
  // undefined until the browser has read the query (see readRelayUnknown); null when the
  // visitor came here directly.
  const relayedClientId = useSyncExternalStore(subscribeNever, readRelayedClientId, readRelayUnknown)
  // The sign-up makes a HUB account and drops any relay (it carries no clientId or return), so
  // it belongs only on a login for this card's own client: never on one relayed for another
  // client (a customer's, whose login it would abandon, or the admin console's, whose
  // operators a hub account can never be), and never before the relay is known.
  const signupVisible =
    showSignup &&
    !methodsPending &&
    !credentialsRefused &&
    relayedClientId !== undefined &&
    (relayedClientId === null || relayedClientId === clientId)

  /** The brand site this login owes its exchange code to — the AS's own parameters
   *  when it relayed another site's login here, otherwise the ones it would have
   *  supplied for a login begun on this page. */
  function resolveCentralTarget(): CentralLoginTarget {
    return centralLoginTarget({ clientId, callbackPath, authApiBase, returnTo: postLoginRedirect })
  }

  /** An in-site-mode handler that the call site failed to supply. Throwing beats
   *  returning: a login button that quietly does nothing looks like a network
   *  problem, and a mode whose whole job is to call this handler is misconfigured
   *  without it (fail-fast). Call it from INSIDE the step runLogin awaits, never
   *  before — outside that try the throw is an unhandled rejection, which leaves the
   *  button doing exactly the silent nothing this is meant to prevent. */
  function requireHandler<T>(handler: T | undefined, name: string): T {
    if (!handler) {
      throw new Error(
        `LoginCard loginMode="in-site" needs \`${name}\` — in-site mode completes the login ` +
          'against the calling app itself, so there is nothing to call without it.',
      )
    }
    return handler
  }

  function handleProvider(providerId: string) {
    // Local mode (the github self-enclosed app): go straight to its own start route.
    if (providerId === githubProviderId && githubStartHref) {
      window.location.href = githubStartHref
      return
    }
    // Same resolver as the credential path, so a provider login and a password login
    // agree on where the code goes: back to the site the AS named when it relayed a
    // login here, else this site's own callback (with postLoginRedirect stashed).
    const target = resolveCentralTarget()
    // providerSigninUrl goes straight to the login/OAuth API so /start and
    // /callback share a host (the OAuth state cookie is host-only), falling back
    // to the same-origin BFF proxy when no base is configured (local dev).
    window.location.href = providerSigninUrl({
      clientId: target.clientId,
      providerId,
      returnUrl: target.returnUrl,
      authApiBase,
    })
  }

  /** Run a login step, showing its MFA challenge or navigating on success. Shared by
   *  the password, passkey and token paths so all three treat a 202 the same way.
   *  `errorText` turns a failure into the message shown above the form's fields; it
   *  defaults to the error's own message, else `failureLabel`. */
  async function runLogin(
    step: () => Promise<unknown>,
    target: CentralLoginTarget | null,
    failureLabel: string,
    errorText: (err: unknown) => string = (err) => (err instanceof Error ? err.message : failureLabel),
  ): Promise<void> {
    setError(null)
    setIsSubmitting(true)
    try {
      const result = await step()
      // An enrolled second factor: switch to the MFA step rather than navigating —
      // no session exists until it completes.
      if (isMfaChallenge(result)) {
        setChallengeTarget(target)
        setChallenge(result)
        return
      }
      // A central step has already assigned window.location; only an in-site one
      // still owes the user a navigation.
      if (!target) router.push(postLoginRedirect)
    } catch (err) {
      // Report a 5xx/network login failure; a 4xx (wrong password) is expected and
      // skipped. Both the in-site (postCredentials) and central (centralLoginStep)
      // paths throw AuthHttpError, so the gate can tell them apart.
      reportUnexpectedAuthError(err, { feature: 'auth', step: 'login' })
      if (target && isCentralClientRefusal(err)) {
        // Not a wrong password: no password or passkey will ever work for this client, so the
        // form goes and the card says why instead of inviting another try.
        setCredentialsRefused(true)
        setError(null)
        return
      }
      setError(errorText(err))
    } finally {
      setIsSubmitting(false)
    }
  }

  async function handlePasskey(e: FormEvent) {
    e.preventDefault()
    if (!identifier.trim()) {
      setError(resolvedPasskeyRequiredLabel)
      return
    }
    const trimmedIdentifier = identifier.trim()
    if (!isCentral) {
      await runLogin(
        () => requireHandler(onPasskeyLogin, 'onPasskeyLogin')(trimmedIdentifier),
        null,
        passkeyFailedLabel,
      )
      return
    }
    const target = resolveCentralTarget()
    await runLogin(
      () => centralPasswordlessPasskey(target, trimmedIdentifier),
      target,
      passkeyFailedLabel,
    )
  }

  async function handleSubmit(e: FormEvent) {
    e.preventDefault()
    // Trim like the passkey path: a stray leading/trailing space (mobile autofill,
    // copy-paste) would otherwise miss an exact email/slug match server-side. In
    // email mode type=email already trims natively; this keeps identifier mode
    // consistent.
    const trimmedIdentifier = identifier.trim()
    if (!isCentral) {
      await runLogin(
        () => requireHandler(onEmailLogin, 'onEmailLogin')(trimmedIdentifier, password),
        null,
        'Login failed',
      )
      return
    }
    // The ONLY credential path for a site in the fleet: the AS verifies the password,
    // sets the central session on its own host, and hands back a one-time code for
    // the target's callback. That central session is what makes a visitor who signed
    // in here signed in on the other forty sites too.
    const target = resolveCentralTarget()
    await runLogin(
      () => centralEmailLogin({ ...target, identifier: trimmedIdentifier, password }),
      target,
      'Login failed',
    )
  }

  async function handleToken(e: FormEvent) {
    e.preventDefault()
    // A pasted token often carries a trailing newline or space; the token itself never does.
    const trimmedToken = token.trim()
    if (!trimmedToken) {
      setError(tokenRequiredLabel)
      return
    }
    // Central only (tokenVisible): the AS checks the token, sets the central session and
    // hands back the exchange code, exactly as for a password.
    const target = resolveCentralTarget()
    await runLogin(
      () => centralTokenLogin({ ...target, token: trimmedToken }),
      target,
      tokenRefusedLabel,
      // Every refusal (unknown, expired, revoked, scoped: a 401; the flag off: a 403) is the
      // one message, so the card says no more than the AS does about which it was. Anything
      // else is not about the token and keeps its own message: a 429, a 400 for a bad
      // client or return, a 5xx, a network failure.
      (err) =>
        err instanceof AuthHttpError && (err.status === 401 || err.status === 403)
          ? tokenRefusedLabel
          : err instanceof Error
            ? err.message
            : tokenRefusedLabel,
    )
  }

  /** A method's button in the list. Every method — provider or credential — is the same
   *  full-width button, so the list reads as one set of equal choices. */
  function methodButton(key: string, icon: ReactNode, label: string, onClick: () => void): ReactElement {
    return (
      <button key={key} type="button" onClick={onClick} data-method={key} className="auth-card__provider-btn">
        {icon}
        {label}
      </button>
    )
  }

  /** The parts every credential form shares, in the same order each time: the method's
   *  name with its icon, the one place errors show (above the fields), the fields, one
   *  "Log in" submit, and the way back to the list. */
  function methodForm(
    icon: ReactNode,
    title: string,
    onSubmit: (e: FormEvent) => void,
    fields: ReactNode,
  ): ReactElement {
    return (
      <form onSubmit={onSubmit} className="auth-card__form">
        <h2 className="auth-card__method">
          {icon}
          {title}
        </h2>
        {error && <div className="auth-card__error" role="alert">{error}</div>}
        {fields}
        <button type="submit" disabled={isSubmitting} className="auth-card__submit">
          {isSubmitting ? loadingLabel : submitLabel}
        </button>
        <button
          type="button"
          onClick={() => openView('list')}
          disabled={isSubmitting}
          className="auth-card__back"
        >
          {backLabel}
        </button>
      </form>
    )
  }

  if (challenge) {
    // Central completions, when the password step was central: only these mint the
    // central session, and finishing a central challenge on the site's own
    // /api/v1/auth/sessions is how a login ends up half-done. Omitted in in-site mode,
    // where MfaStep's AuthProvider defaults are correct.
    const operations: MfaOperations | undefined = challengeTarget
      ? {
          sendSms: (token) => centralSendMfaSms(challengeTarget, token),
          completeCode: (token, method, code) =>
            centralCompleteMfaCode(challengeTarget, token, method, code),
          completePasskey: (token) => centralCompleteMfaPasskey(challengeTarget, token),
        }
      : undefined
    return (
      <div className="auth-card">
        <MfaStep
          challenge={challenge}
          operations={operations}
          // Deliberately nothing to do in central mode: the completion has already
          // assigned window.location to the brand site's callback, and a competing
          // router.push here can cancel that navigation — which would strand the
          // site that started the login signed OUT, holding a code it never
          // received. Load-bearing, not an oversight.
          onSuccess={challengeTarget ? () => {} : () => router.push(postLoginRedirect)}
          onCancel={() => {
            setChallenge(null)
            setChallengeTarget(null)
          }}
        />
      </div>
    )
  }

  return (
    <div className="auth-card" ref={cardRef}>
      <h1 className="auth-card__heading">{heading}</h1>
      <p className="auth-card__subhead">{subheading}</p>

      {notice && <div className="auth-card__error" role="alert">{notice}</div>}

      {/* The methods are the card's whole body, so "not known yet" gets said out loud
          rather than rendering as "there are none". `role="status"` because it replaces
          content a screen reader is waiting on. */}
      {methodsPending && (
        <p className="auth-card__pending" role="status">{methodsPendingLabel}</p>
      )}

      {/* The list: every way in, each the same button. Providers first, in the order the
          host gives them, then the divider, then the credential methods. A provider button
          leaves for the provider; a credential one opens its own form below. */}
      {!methodsPending && shownView === 'list' && (hasProviders || hasCredentialMethods) && (
        <div className="auth-card__providers">
          {oauthProviders && oauthProviders.length > 0
            ? oauthProviders.map((p) => methodButton(p.id, p.icon, p.label, () => handleProvider(p.id)))
            : showGithub
              ? methodButton(githubProviderId, <GithubIcon />, githubButtonLabel, () => handleProvider(githubProviderId))
              : null}

          {hasProviders && hasCredentialMethods && (
            <div className="auth-card__divider">
              <span className="auth-card__divider-line" />
              <span className="auth-card__divider-text">{dividerLabel}</span>
              <span className="auth-card__divider-line" />
            </div>
          )}

          {emailVisible && methodButton('email', <EmailIcon />, emailButtonLabel, () => openView('email'))}
          {passkeyVisible && methodButton('passkey', <PasskeyIcon />, passkeyButtonLabel, () => openView('passkey'))}
          {tokenVisible && methodButton('token', <TokenIcon />, tokenButtonLabel, () => openView('token'))}
        </div>
      )}

      {!methodsPending && shownView === 'email' && methodForm(
        <EmailIcon />,
        emailButtonLabel,
        handleSubmit,
        <>
          <div className="auth-card__field">
            <label htmlFor="auth-email" className="auth-card__label">{resolvedEmailLabel}</label>
            {/* In identifier mode this is type=text, NOT email: the field also takes a
                user id (slug) or phone, and native email validation would block those
                before submit. autoComplete="username" keeps password managers filling it. */}
            <input
              id="auth-email"
              type={identifierInputType}
              autoComplete={acceptsAnyIdentifier ? 'username' : 'email'}
              value={identifier}
              onChange={(e) => setIdentifier(e.target.value)}
              required
              className="auth-card__input"
            />
            {resolvedHint && <p className="auth-card__hint">{resolvedHint}</p>}
          </div>
          <div className="auth-card__field">
            <label htmlFor="auth-password" className="auth-card__label">{passwordLabel}</label>
            {/* The one field on this card that WANTS a password manager. It says so with
                the standard token, which is also the fleet's single declaration of intent:
                everything built on the shared Input opts managers OUT unless a real
                autofill token is named (see @adh-sdk/ui lib/autofill). */}
            <input
              id="auth-password"
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
              className="auth-card__input"
            />
          </div>
        </>,
      )}

      {/* The passwordless passkey ceremony needs the account first, so its form asks for it. */}
      {!methodsPending && shownView === 'passkey' && methodForm(
        <PasskeyIcon />,
        passkeyButtonLabel,
        handlePasskey,
        <div className="auth-card__field">
          <label htmlFor="auth-passkey-identifier" className="auth-card__label">{resolvedEmailLabel}</label>
          <input
            id="auth-passkey-identifier"
            type={identifierInputType}
            autoComplete={acceptsAnyIdentifier ? 'username webauthn' : 'email webauthn'}
            value={identifier}
            onChange={(e) => setIdentifier(e.target.value)}
            className="auth-card__input"
          />
          {passkeyHint && <p className="auth-card__hint">{passkeyHint}</p>}
        </div>,
      )}

      {!methodsPending && shownView === 'token' && methodForm(
        <TokenIcon />,
        tokenButtonLabel,
        handleToken,
        <div className="auth-card__field">
          <label htmlFor="auth-token" className="auth-card__label">{tokenLabel}</label>
          {/* Masked, and no password manager may fill or save it: a token is not this
              site's password, and a manager that offered to save one would keep a
              credential that signs in as the person. The extensions' opt-out is the
              fleet's (@adh-sdk/ui lib/autofill), spread first so the field's own props win.
              The browser's own manager ignores autocomplete="off" on a password field, so
              this names `new-password` defensively, as IntegrationDetail does: the browser
              then never offers the saved site password here or reads the field as it. */}
          <input
            {...noAutofillProps}
            id="auth-token"
            type="password"
            autoComplete="new-password"
            spellCheck={false}
            autoCapitalize="off"
            autoCorrect="off"
            value={token}
            onChange={(e) => setToken(e.target.value)}
            className="auth-card__input auth-card__input--mono"
          />
          {tokenHint && <p className="auth-card__hint">{tokenHint}</p>}
        </div>,
      )}

      {!methodsPending && credentialsRefused && (
        <div className="auth-card__error" role="alert">
          {hasProviders ? credentialsRefusedLabel : noMethodsLabel}
        </div>
      )}

      {signupVisible && (
        <p className="auth-card__signup">
          {signupPromptLabel}{' '}
          <Link href={signupHref} className="auth-card__signup-link">{signupLinkLabel}</Link>
        </p>
      )}
    </div>
  )
}
