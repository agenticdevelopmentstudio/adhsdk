// websites/shared/auth/src/__tests__/LoginCard.test.tsx
import type { ReactNode } from 'react'
import { describe, it, expect, beforeEach, vi } from 'vitest'
import { render, screen, fireEvent, waitFor } from '@testing-library/react'

const push = vi.fn()
const centralEmailLogin = vi.fn()
const centralTokenLogin = vi.fn()
const centralPasswordlessPasskey = vi.fn()
const centralCompleteMfaCode = vi.fn()
const centralCompleteMfaPasskey = vi.fn()
const centralSendMfaSms = vi.fn()
const providerSigninUrl = vi.fn((..._args: unknown[]) => 'https://as.example/oauth/signin/start')
// What the AS relayed to this login page, or null for a direct visit. The real
// readCentralParams reads the page's query; tests set this instead.
let relayed: { clientId: string; returnUrl: string } | null = null

vi.mock('next/navigation', () => ({ useRouter: () => ({ push, replace: vi.fn() }) }))
vi.mock('next/link', () => ({ default: ({ children, href }: { children: ReactNode; href: string }) => <a href={href}>{children}</a> }))
// The card's whole job is to resolve ONE target and post the central steps against
// it, so the target resolver is the seam these tests drive: a stub standing in for
// both the relayed and the synthesized answer (sso.test.ts owns which is which).
// Which failures are the AS refusing the client is sso.ts's rule, so the real one is used.
vi.mock('../sso', async () => ({
  isCentralClientRefusal: (await vi.importActual<typeof import('../sso')>('../sso')).isCentralClientRefusal,
  readCentralParams: () => relayed,
  centralLoginTarget: (opts: { clientId: string; callbackPath?: string; authApiBase?: string; returnTo?: string }) =>
    relayed
      ? { ...relayed, authApiBase: opts.authApiBase }
      : {
          clientId: opts.clientId,
          returnUrl: `https://site.example${opts.callbackPath ?? '/auth/callback'}`,
          authApiBase: opts.authApiBase,
        },
  centralEmailLogin: (...a: unknown[]) => centralEmailLogin(...a),
  centralTokenLogin: (...a: unknown[]) => centralTokenLogin(...a),
  centralPasswordlessPasskey: (...a: unknown[]) => centralPasswordlessPasskey(...a),
  centralCompleteMfaCode: (...a: unknown[]) => centralCompleteMfaCode(...a),
  centralCompleteMfaPasskey: (...a: unknown[]) => centralCompleteMfaPasskey(...a),
  centralSendMfaSms: (...a: unknown[]) => centralSendMfaSms(...a),
  providerSigninUrl: (...a: unknown[]) => providerSigninUrl(...a),
}))
// MfaStep reads the AuthProvider through useOptionalAuth; the card renders outside
// one (the builder has no provider at all), so null is the honest answer here.
vi.mock('../context', () => ({ useOptionalAuth: () => null }))

import { LoginCard } from '../ui/LoginCard'
import { AuthHttpError } from '../client'
import { renderToString } from 'react-dom/server'

/** The AS's answer at the central password route for a customer client. */
const refusal = (): AuthHttpError =>
  new AuthHttpError(400, 'this client does not use the central sign-in', undefined, {
    error: { message: 'this client does not use the central sign-in' },
  })

/** Pick a credential method from the card's list of methods. */
function pick(method: 'email' | 'a passkey' | 'a token'): void {
  fireEvent.click(screen.getByRole('button', { name: `Continue with ${method}` }))
}

/** The one submit every method's form shares. */
function submit(): void {
  fireEvent.click(screen.getByRole('button', { name: /^log in$/i }))
}

function fillAndSubmit(): void {
  pick('email')
  fireEvent.change(screen.getByLabelText(/email/i), { target: { value: 'a@b.com' } })
  fireEvent.change(screen.getByLabelText(/password/i), { target: { value: 'pw' } })
  submit()
}

/** Open the passkey form, name the account, and submit it. */
function passkeyFor(identifier: string): void {
  pick('a passkey')
  fireEvent.change(screen.getByLabelText(/email/i), { target: { value: identifier } })
  submit()
}

beforeEach(() => {
  push.mockReset()
  centralEmailLogin.mockReset().mockResolvedValue(null)
  centralTokenLogin.mockReset().mockResolvedValue(null)
  centralPasswordlessPasskey.mockReset().mockResolvedValue(null)
  centralCompleteMfaCode.mockReset().mockResolvedValue(null)
  centralCompleteMfaPasskey.mockReset().mockResolvedValue(null)
  centralSendMfaSms.mockReset().mockResolvedValue(undefined)
  providerSigninUrl.mockReset().mockReturnValue('https://as.example/oauth/signin/start')
  window.sessionStorage.clear()
  relayed = null
})

describe('LoginCard central credential login', () => {
  // THE regression this branch exists for: a card reached DIRECTLY (no relayed
  // central params) used to call its own onEmailLogin, minting only that site's
  // session — so signing in at the hub left every other site anonymous. There is no
  // longer a direct-visit branch: the AS verifies the password either way.
  it('completes a password login CENTRALLY by default, with no in-site handler at all', async () => {
    render(<LoginCard clientId="adh" authApiBase="https://as.example" postLoginRedirect="/home" />)
    fillAndSubmit()
    await waitFor(() =>
      expect(centralEmailLogin).toHaveBeenCalledWith({
        clientId: 'adh',
        returnUrl: 'https://site.example/auth/callback',
        authApiBase: 'https://as.example',
        identifier: 'a@b.com',
        password: 'pw',
      }),
    )
    // The central step assigns window.location itself; a router.push here would race
    // that navigation and could cancel it.
    expect(push).not.toHaveBeenCalled()
  })

  it('trims the identifier before posting it', async () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    pick('email')
    fireEvent.change(screen.getByLabelText(/email/i), { target: { value: '  a@b.com  ' } })
    fireEvent.change(screen.getByLabelText(/password/i), { target: { value: 'pw' } })
    submit()
    await waitFor(() =>
      expect(centralEmailLogin).toHaveBeenCalledWith(expect.objectContaining({ identifier: 'a@b.com' })),
    )
  })

  it('surfaces a failed central login as an error and stays put', async () => {
    centralEmailLogin.mockRejectedValue(new Error('Invalid email or password'))
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    fillAndSubmit()
    await screen.findByText(/Invalid email or password/i)
    expect(push).not.toHaveBeenCalled()
  })

  it('runs the passkey login centrally when showPasskey is set, with no handler', async () => {
    render(<LoginCard clientId="adh" authApiBase="https://as.example" postLoginRedirect="/home" showPasskey />)
    passkeyFor('a@b.com')
    await waitFor(() =>
      expect(centralPasswordlessPasskey).toHaveBeenCalledWith(
        expect.objectContaining({ clientId: 'adh', authApiBase: 'https://as.example' }),
        'a@b.com',
      ),
    )
  })

  it('hides the passkey method unless asked for it', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    expect(screen.queryByRole('button', { name: /continue with a passkey/i })).toBeNull()
  })
})

// The hub's login page is where every site's central login lands, so the client it
// signs in FOR is whichever one the AS relayed — not the card's own `adh`.
describe('LoginCard for a relayed client', () => {
  const google = [{ id: 'google', label: 'Continue with Google' }]

  // An operator signing in to the admin console with a passkey: the options request
  // has to name `admin`, or the AS hands back the hub realm's options.
  it('runs the passkey login for the relayed admin client', async () => {
    relayed = { clientId: 'admin', returnUrl: 'https://admin.example/auth/callback' }
    render(<LoginCard clientId="adh" authApiBase="https://as.example" postLoginRedirect="/home" showPasskey />)
    passkeyFor('root@example.com')
    await waitFor(() =>
      expect(centralPasswordlessPasskey).toHaveBeenCalledWith(
        { clientId: 'admin', returnUrl: 'https://admin.example/auth/callback', authApiBase: 'https://as.example' },
        'root@example.com',
      ),
    )
  })

  // Which clients sign in with a password is the AS's call (it goes by the client's ecosystem
  // tag, and a site's own registration in the hub ecosystem looks like any other slug), so a
  // relayed login always starts with the credential methods offered.
  it('offers the password form to any relayed client until the AS refuses it', () => {
    relayed = { clientId: 'hub-site-registration', returnUrl: 'https://site.example/auth/callback' }
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showPasskey showGithub={false} oauthProviders={google} />,
    )
    expect(screen.getByRole('button', { name: /continue with a passkey/i })).toBeTruthy()
    pick('email')
    expect(screen.getByLabelText(/email/i)).toBeTruthy()
  })

  // A customer (ecosystem) client signs in with a social provider only. The AS's 400 is not a
  // wrong password: the form goes, and the card says why rather than inviting another try.
  it('drops the form and says why when the AS refuses the client', async () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    centralEmailLogin.mockRejectedValue(refusal())
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showPasskey showGithub={false} oauthProviders={google} />,
    )
    fillAndSubmit()
    expect(await screen.findByRole('alert')).toHaveProperty(
      'textContent',
      "This site doesn't sign in with a password, a passkey or a token. Use one of the options above.",
    )
    expect(screen.queryByLabelText(/password/i)).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with email/i })).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with a passkey/i })).toBeNull()
    expect(screen.queryByText('or')).toBeNull()
    expect(screen.getByRole('button', { name: /continue with google/i })).toBeTruthy()
  })

  // The passwordless passkey's options route refuses a customer client as `client not found`.
  it('treats the passkey options refusal the same way', async () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    centralPasswordlessPasskey.mockRejectedValue(new AuthHttpError(400, 'client not found'))
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showPasskey oauthProviders={google} />)
    passkeyFor('a@b.com')
    await screen.findByText("This site doesn't sign in with a password, a passkey or a token. Use one of the options above.")
    expect(screen.queryByLabelText(/email/i)).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with email/i })).toBeNull()
  })

  // With no provider buttons either, the card never goes blank.
  it('says there is no way in when the AS refuses and no provider is shown', async () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    centralEmailLogin.mockRejectedValue(refusal())
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showGithub={false} oauthProviders={[]} />)
    fillAndSubmit()
    expect(await screen.findByRole('alert')).toHaveProperty(
      'textContent',
      "There's no way to sign in to this site from here. Go back to the site you came from and try again.",
    )
  })

  // A wrong password is still a wrong password: the form stays.
  it('keeps the form for any other 400', async () => {
    centralEmailLogin.mockRejectedValue(new AuthHttpError(400, 'Invalid email or password'))
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    fillAndSubmit()
    await screen.findByText('Invalid email or password')
    expect(screen.getByLabelText(/password/i)).toBeTruthy()
  })

  // The hub's sign-up makes a hub account and drops the relay, so it is offered only on a
  // login for the card's own client.
  it('hides the hub sign-up link from a relayed customer client', () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showSignup showGithub={false} oauthProviders={google} />,
    )
    expect(screen.queryByRole('link', { name: 'Sign up' })).toBeNull()
  })

  // A hub account can never be an operator, so the console's login gets no hub sign-up.
  it('hides the hub sign-up link from the relayed admin client', () => {
    relayed = { clientId: 'admin', returnUrl: 'https://admin.example/auth/callback' }
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showSignup showGithub={false} oauthProviders={google} />,
    )
    expect(screen.queryByRole('link', { name: 'Sign up' })).toBeNull()
  })

  it('keeps the sign-up link for a direct visit to the hub login', () => {
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showSignup showGithub={false} oauthProviders={google} />,
    )
    expect(screen.getByRole('link', { name: 'Sign up' })).toBeTruthy()
  })

  // The server cannot see the query, so it must not guess "direct visit": a link in the HTML of
  // a relayed login would vanish from under the reader on hydration.
  it('leaves the sign-up link out of the server render', () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    const html = renderToString(
      <LoginCard clientId="adh" postLoginRedirect="/home" showSignup showGithub={false} oauthProviders={google} />,
    )
    expect(html).not.toContain('Sign up')
  })

  it('holds the sign-up link back while the methods are pending', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showSignup methodsPending />)
    expect(screen.queryByRole('link', { name: 'Sign up' })).toBeNull()
  })

  it('keeps the password form and the passkey for the relayed admin client', () => {
    relayed = { clientId: 'admin', returnUrl: 'https://admin.example/auth/callback' }
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showPasskey showGithub={false} oauthProviders={google} />,
    )
    expect(screen.getByRole('button', { name: /continue with email/i })).toBeTruthy()
    expect(screen.getByRole('button', { name: /continue with a passkey/i })).toBeTruthy()
    pick('email')
    expect(screen.getByLabelText(/email/i)).toBeTruthy()
  })

  // In-site mode is an app that is its own authorization server; the central client
  // rule does not reach it.
  it('leaves in-site mode alone', () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    render(<LoginCard clientId="builds" loginMode="in-site" onEmailLogin={vi.fn()} postLoginRedirect="/overview" />)
    pick('email')
    expect(screen.getByLabelText(/email/i)).toBeTruthy()
  })
})

describe('LoginCard second factor', () => {
  // The pending token names a user and their factors, deliberately NOT a destination,
  // so the completion has to carry the target the password step used — otherwise the
  // exchange code is delivered to whichever site is being looked at.
  it('completes the challenge against the SAME target the password step used', async () => {
    centralEmailLogin.mockResolvedValue({ mfaRequired: true, token: 't1', methods: ['totp'] })
    render(<LoginCard clientId="admin" authApiBase="https://as.example" postLoginRedirect="/home" />)
    fillAndSubmit()
    await screen.findByText(/Two-factor authentication/i)
    fireEvent.change(screen.getByLabelText(/6-digit code/i), { target: { value: '123456' } })
    fireEvent.click(screen.getByRole('button', { name: /^verify$/i }))
    await waitFor(() =>
      expect(centralCompleteMfaCode).toHaveBeenCalledWith(
        { clientId: 'admin', returnUrl: 'https://site.example/auth/callback', authApiBase: 'https://as.example' },
        't1',
        'totp',
        '123456',
      ),
    )
    // Same reason as the password step: the completion owns the navigation.
    expect(push).not.toHaveBeenCalled()
  })

  it('completes a central challenge with a passkey through the central route', async () => {
    centralEmailLogin.mockResolvedValue({ mfaRequired: true, token: 't2', methods: ['webauthn'] })
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    fillAndSubmit()
    await screen.findByText(/Two-factor authentication/i)
    fireEvent.click(screen.getByRole('button', { name: /use your passkey/i }))
    await waitFor(() => expect(centralCompleteMfaPasskey).toHaveBeenCalledWith(expect.anything(), 't2'))
  })

  it('backs out of the challenge to the password form', async () => {
    centralEmailLogin.mockResolvedValue({ mfaRequired: true, token: 't3', methods: ['totp'] })
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    fillAndSubmit()
    await screen.findByText(/Two-factor authentication/i)
    fireEvent.click(screen.getByRole('button', { name: /back to sign in/i }))
    await screen.findByRole('button', { name: /^log in$/i })
    expect(screen.getByLabelText(/password/i)).toBeTruthy()
  })
})

describe('LoginCard in-site mode', () => {
  // The declared exception: an app that IS its own authorization server (the builds
  // and status backends). It must never touch the central client.
  it('calls the app\'s own handler and navigates itself', async () => {
    const onEmailLogin = vi.fn().mockResolvedValue(undefined)
    render(
      <LoginCard clientId="builds" loginMode="in-site" onEmailLogin={onEmailLogin} postLoginRedirect="/overview" />,
    )
    fillAndSubmit()
    await waitFor(() => expect(onEmailLogin).toHaveBeenCalledWith('a@b.com', 'pw'))
    expect(centralEmailLogin).not.toHaveBeenCalled()
    // Nothing assigned window.location here, so the card owes the navigation.
    await waitFor(() => expect(push).toHaveBeenCalledWith('/overview'))
  })

  it('renders the passkey method from the handler alone', () => {
    render(
      <LoginCard
        clientId="builds"
        loginMode="in-site"
        onEmailLogin={vi.fn()}
        onPasskeyLogin={vi.fn()}
        postLoginRedirect="/overview"
      />,
    )
    expect(screen.getByRole('button', { name: /continue with a passkey/i })).toBeTruthy()
  })

  // Fail fast, and visibly: a mode whose entire job is to call the handler is
  // misconfigured without one, and a button that silently does nothing reads as a
  // network problem.
  it('reports a missing handler instead of appearing to log in', async () => {
    render(<LoginCard clientId="builds" loginMode="in-site" postLoginRedirect="/overview" />)
    fillAndSubmit()
    await screen.findByText(/needs `onEmailLogin`/i)
    expect(centralEmailLogin).not.toHaveBeenCalled()
    expect(push).not.toHaveBeenCalled()
  })

  // Same defect, other button: the message only reaches the visitor if the check runs
  // INSIDE the awaited step, so assert it at both call sites rather than trusting one.
  it('reports a missing passkey handler the same way', async () => {
    render(<LoginCard clientId="builds" loginMode="in-site" onEmailLogin={vi.fn()} showPasskey postLoginRedirect="/overview" />)
    passkeyFor('a@b.com')
    await screen.findByText(/needs `onPasskeyLogin`/i)
    expect(centralPasswordlessPasskey).not.toHaveBeenCalled()
  })
})

describe('LoginCard provider buttons', () => {
  // The card builds no URL of its own: it hands the /start contract to the shared
  // builder, which is the same one the hub's signup page calls — that is what keeps
  // the two pages from drifting on the query.
  it('starts the provider leg through the shared builder, forwarding the AS base', () => {
    render(
      <LoginCard
        clientId="adh"
        authApiBase="https://as.example"
        postLoginRedirect="/home"
        showGithub={false}
        oauthProviders={[{ id: 'google', label: 'Continue with Google' }]}
      />,
    )
    fireEvent.click(screen.getByRole('button', { name: /continue with google/i }))
    expect(providerSigninUrl).toHaveBeenCalledWith(
      expect.objectContaining({ clientId: 'adh', providerId: 'google', authApiBase: 'https://as.example' }),
    )
  })

  // With the prop omitted the card passes `undefined` STRAIGHT THROUGH rather than
  // pinning the same-origin proxy itself — so the builder's own rule applies (the env
  // var, then the proxy). See the prop's doc comment and sso.test.ts.
  it('forwards an omitted base as undefined, leaving the fallback to the builder', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        showGithub={false}
        oauthProviders={[{ id: 'google', label: 'Continue with Google' }]}
      />,
    )
    fireEvent.click(screen.getByRole('button', { name: /continue with google/i }))
    expect(providerSigninUrl).toHaveBeenCalledWith(expect.objectContaining({ authApiBase: undefined }))
  })

  // The provider leg and the credential leg resolve the destination the SAME way, so
  // a relayed login can't send its code to one site through the password form and
  // another through the GitHub button.
  it('sends the provider leg to the same target the credential leg resolves', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        showGithub={false}
        callbackPath="/cb"
        oauthProviders={[{ id: 'google', label: 'Continue with Google' }]}
      />,
    )
    fireEvent.click(screen.getByRole('button', { name: /continue with google/i }))
    expect(providerSigninUrl).toHaveBeenCalledWith(
      expect.objectContaining({ returnUrl: 'https://site.example/cb' }),
    )
  })

  // A self-enclosed app's own start route wins outright — it is not an AS client.
  it('uses githubStartHref verbatim when given one', () => {
    const assign = vi.fn()
    const original = window.location
    Object.defineProperty(window, 'location', { configurable: true, value: { ...original, set href(v: string) { assign(v) } } })
    render(
      <LoginCard clientId="builds" loginMode="in-site" onEmailLogin={vi.fn()} postLoginRedirect="/overview" githubStartHref="/api/auth/github/start" />,
    )
    fireEvent.click(screen.getByRole('button', { name: /continue with github/i }))
    expect(assign).toHaveBeenCalledWith('/api/auth/github/start')
    expect(providerSigninUrl).not.toHaveBeenCalled()
    Object.defineProperty(window, 'location', { configurable: true, value: original })
  })
})

// Every method on this card is a GATE, so a host whose feature flags are still in
// flight hands down the same "hidden" answer as a host that has them all switched
// off — and on THIS card the gated methods are the entire body. Rendered as a bare
// heading over an empty card, that reads as "there is no way to log in", which is
// the report `methodsPending` exists to answer.
describe('LoginCard while the sign-in methods are still unknown', () => {
  it('says it is still loading rather than rendering an empty card', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        methodsPending
        showGithub={false}
        showEmail={false}
        oauthProviders={[]}
      />,
    )
    // role=status, not alert: it stands in for content a screen reader is waiting on.
    expect(screen.getByRole('status').textContent).toMatch(/loading sign-in options/i)
  })

  it('renders no method while pending, even with every one switched on', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        methodsPending
        oauthProviders={[{ id: 'google', label: 'Continue with Google' }]}
      />,
    )
    expect(screen.queryByRole('button', { name: /continue with google/i })).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with github/i })).toBeNull()
    expect(screen.queryByLabelText(/email/i)).toBeNull()
    expect(screen.queryByLabelText(/password/i)).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with email/i })).toBeNull()
  })

  it('takes the pending copy from the host', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        methodsPending
        methodsPendingLabel="Checking what you can sign in with…"
        oauthProviders={[]}
      />,
    )
    expect(screen.getByRole('status').textContent).toBe('Checking what you can sign in with…')
  })

  // The state is opt-in: a host that knows its methods up front (every self-enclosed
  // app in the fleet) must render exactly as it did before the prop existed.
  it('is off by default, leaving the ordinary render untouched', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        oauthProviders={[{ id: 'google', label: 'Continue with Google' }]}
      />,
    )
    expect(screen.queryByRole('status')).toBeNull()
    expect(screen.getByRole('button', { name: /continue with google/i })).toBeTruthy()
    expect(screen.getByRole('button', { name: /continue with email/i })).toBeTruthy()
  })
})

// The card opens on ONE list of every way in, each the same button: the providers in the
// host's order, the divider, then email, passkey and token. Each credential method opens
// its own form, built the same way every time.
describe('LoginCard list of sign-in methods', () => {
  const providers = [
    { id: 'github', label: 'Continue with GitHub' },
    { id: 'google', label: 'Continue with Google' },
  ]

  it('lists the providers in the host order, then the divider, then email, passkey and token', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        showGithub={false}
        oauthProviders={providers}
        showPasskey
        showToken
      />,
    )
    expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual([
      'Continue with GitHub',
      'Continue with Google',
      'Continue with email',
      'Continue with a passkey',
      'Continue with a token',
    ])
    expect(screen.getByText('or')).toBeTruthy()
    // Nothing is a form until a method is picked.
    expect(screen.queryByLabelText(/password/i)).toBeNull()
    expect(screen.queryByLabelText(/token/i)).toBeNull()
  })

  it('gives every method the same button style', () => {
    render(
      <LoginCard clientId="adh" postLoginRedirect="/home" showGithub={false} oauthProviders={providers} showPasskey showToken />,
    )
    for (const b of screen.getAllByRole('button')) expect(b.className).toBe('auth-card__provider-btn')
  })

  it('leaves the token method off by default', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showPasskey />)
    expect(screen.queryByRole('button', { name: /continue with a token/i })).toBeNull()
  })

  it('shows each credential method only when it is enabled', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        showGithub={false}
        oauthProviders={providers}
        showEmail={false}
        showPasskey={false}
        showToken
      />,
    )
    expect(screen.queryByRole('button', { name: /continue with email/i })).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with a passkey/i })).toBeNull()
    expect(screen.getByRole('button', { name: /continue with a token/i })).toBeTruthy()
  })

  it('draws no divider when there is nothing on one side of it', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showGithub={false} oauthProviders={providers} showEmail={false} />)
    expect(screen.queryByText('or')).toBeNull()
  })

  // The AS checks the token, so a card that is its own authorization server has nothing to
  // call: the method never shows there, whatever the host passes.
  it('never offers the token method in in-site mode', () => {
    render(
      <LoginCard clientId="builds" loginMode="in-site" onEmailLogin={vi.fn()} showToken postLoginRedirect="/overview" />,
    )
    expect(screen.queryByRole('button', { name: /continue with a token/i })).toBeNull()
  })

  it('opens each method as its own form with the same parts, and goes back to the list', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showPasskey showToken identifierMode="identifier" />)
    for (const [method, title] of [
      ['email', 'Continue with email'],
      ['a passkey', 'Continue with a passkey'],
      ['a token', 'Continue with a token'],
    ] as const) {
      pick(method)
      expect(screen.getByRole('heading', { level: 2 }).textContent).toBe(title)
      expect(screen.getByRole('button', { name: /^log in$/i })).toBeTruthy()
      fireEvent.click(screen.getByRole('button', { name: '← All sign-in options' }))
      expect(screen.queryByRole('heading', { level: 2 })).toBeNull()
      expect(screen.getByRole('button', { name: `Continue with ${method}` })).toBeTruthy()
    }
  })

  it('asks the passkey form for the account and says what happens next', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showPasskey identifierMode="identifier" />)
    pick('a passkey')
    expect(screen.getByLabelText('Email, user ID, or phone')).toBeTruthy()
    expect(screen.getByText('Your browser will ask for the passkey saved for this account.')).toBeTruthy()
    expect(screen.queryByLabelText(/password/i)).toBeNull()
  })

  it('asks the passkey form for the account before running the ceremony', async () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showPasskey identifierMode="identifier" />)
    pick('a passkey')
    submit()
    await screen.findByText('Enter your email, user ID, or phone to sign in with a passkey.')
    expect(centralPasswordlessPasskey).not.toHaveBeenCalled()
  })

  it('shows the email form hint in identifier mode', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" identifierMode="identifier" />)
    pick('email')
    expect(
      screen.getByText('Your email, your user ID, or a verified phone number with country code (e.g. +1…).'),
    ).toBeTruthy()
  })

  it('shows "Logging in…" on the submit while a login runs', async () => {
    let finish: (v: null) => void = () => {}
    centralEmailLogin.mockReturnValue(new Promise((resolve) => (finish = resolve)))
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    fillAndSubmit()
    expect(await screen.findByRole('button', { name: 'Logging in…' })).toHaveProperty('disabled', true)
    finish(null)
  })

  it('clears a method’s error when the reader goes back to the list', async () => {
    centralEmailLogin.mockRejectedValue(new Error('Invalid email or password'))
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    fillAndSubmit()
    await screen.findByText('Invalid email or password')
    fireEvent.click(screen.getByRole('button', { name: '← All sign-in options' }))
    pick('a token')
    expect(screen.queryByText('Invalid email or password')).toBeNull()
  })

  it('keeps the sign-up line at the bottom of every view', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showSignup showToken />)
    expect(screen.getByRole('link', { name: 'Sign up' })).toBeTruthy()
    pick('a token')
    expect(screen.getByRole('link', { name: 'Sign up' })).toBeTruthy()
  })
})

describe('LoginCard token sign-in', () => {
  const REFUSED =
    "That token can't be used to sign in. Use a personal token with no scope that hasn't expired or been revoked."

  function tokenField(): HTMLInputElement {
    return screen.getByLabelText('Token') as HTMLInputElement
  }

  function pasteAndSubmit(value: string): void {
    pick('a token')
    fireEvent.change(tokenField(), { target: { value } })
    submit()
  }

  it('masks the field, sets it in monospace and keeps every password manager out of it', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    pick('a token')
    const field = tokenField()
    expect(field.type).toBe('password')
    expect(field.className).toContain('auth-card__input--mono')
    // Defensive: the browser's own manager ignores "off" on a password field, so the field
    // names new-password, which it never fills with the saved site password.
    expect(field.getAttribute('autocomplete')).toBe('new-password')
    // The fleet's opt-out (@adh-sdk/ui lib/autofill): autocomplete alone moves no extension.
    for (const attr of ['data-1p-ignore', 'data-lpignore', 'data-bwignore', 'data-protonpass-ignore']) {
      expect(field.hasAttribute(attr)).toBe(true)
    }
    expect(field.getAttribute('data-form-type')).toBe('other')
    expect(
      screen.getByText(
        'Paste a personal token from Tokens in your hub account. Anyone with it can sign in as you, so keep it secret.',
      ),
    ).toBeTruthy()
  })

  it('signs in centrally with the pasted token, trimmed, and leaves the navigation to the step', async () => {
    render(<LoginCard clientId="adh" authApiBase="https://as.example" postLoginRedirect="/home" showToken />)
    pasteAndSubmit('  tmp_abc123\n')
    await waitFor(() =>
      expect(centralTokenLogin).toHaveBeenCalledWith({
        clientId: 'adh',
        returnUrl: 'https://site.example/auth/callback',
        authApiBase: 'https://as.example',
        token: 'tmp_abc123',
      }),
    )
    // Like the password step: the central step assigns window.location itself.
    expect(push).not.toHaveBeenCalled()
    expect(centralEmailLogin).not.toHaveBeenCalled()
  })

  it('signs in for the relayed client, like every other method', async () => {
    relayed = { clientId: 'acme-hub-site', returnUrl: 'https://acme.example/auth/callback' }
    render(<LoginCard clientId="adh" authApiBase="https://as.example" postLoginRedirect="/home" showToken />)
    pasteAndSubmit('tmp_abc123')
    await waitFor(() =>
      expect(centralTokenLogin).toHaveBeenCalledWith(
        expect.objectContaining({ clientId: 'acme-hub-site', returnUrl: 'https://acme.example/auth/callback' }),
      ),
    )
  })

  it.each([
    ['an unknown, expired, revoked or scoped token (401)', new AuthHttpError(401, 'invalid credentials')],
    ['the flag switched off (403)', new AuthHttpError(403, 'token sign-in is not available')],
  ])('shows the one refusal message for %s', async (_label, err) => {
    centralTokenLogin.mockRejectedValue(err)
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    pasteAndSubmit('tmp_nope')
    expect(await screen.findByRole('alert')).toHaveProperty('textContent', REFUSED)
    // The form stays, so the reader can paste another.
    expect(tokenField()).toBeTruthy()
    expect(screen.queryByText(err.message)).toBeNull()
  })

  it.each([
    ['a server failure (503)', new AuthHttpError(503, 'Service unavailable')],
    ['a rate limit (429)', new AuthHttpError(429, 'Too many requests')],
    ['a bad client or return (400)', new AuthHttpError(400, 'return not allowed for this client')],
  ])('keeps the own message of %s, since that is not a refusal', async (_label, err) => {
    centralTokenLogin.mockRejectedValue(err)
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    pasteAndSubmit('tmp_abc123')
    await screen.findByText(err.message)
    expect(screen.queryByText(REFUSED)).toBeNull()
  })

  it('asks for a token before posting an empty one', async () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    pasteAndSubmit('   ')
    await screen.findByText('Paste a token to sign in.')
    expect(centralTokenLogin).not.toHaveBeenCalled()
  })

  it('drops every credential method when the AS refuses the client', async () => {
    relayed = { clientId: 'acme-shop', returnUrl: 'https://acme.example/auth/callback' }
    centralTokenLogin.mockRejectedValue(refusal())
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        showToken
        showGithub={false}
        oauthProviders={[{ id: 'google', label: 'Continue with Google' }]}
      />,
    )
    pasteAndSubmit('tmp_abc123')
    await screen.findByText("This site doesn't sign in with a password, a passkey or a token. Use one of the options above.")
    expect(screen.queryByRole('button', { name: /continue with a token/i })).toBeNull()
    expect(screen.queryByRole('button', { name: /continue with email/i })).toBeNull()
    expect(screen.getByRole('button', { name: /continue with google/i })).toBeTruthy()
  })

  it('forgets the pasted token when the reader goes back to the list', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    pick('a token')
    fireEvent.change(tokenField(), { target: { value: 'tmp_secret' } })
    fireEvent.click(screen.getByRole('button', { name: '← All sign-in options' }))
    pick('a token')
    expect(tokenField().value).toBe('')
  })

  it('moves focus into the form on open and back to the chosen method on Back', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    // The card never takes focus on load.
    expect(document.activeElement).toBe(document.body)
    pick('a token')
    expect(document.activeElement).toBe(tokenField())
    fireEvent.click(screen.getByRole('button', { name: '← All sign-in options' }))
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Continue with a token' }))
  })

  it('forgets the typed password when the reader goes back to the list', () => {
    render(<LoginCard clientId="adh" postLoginRedirect="/home" />)
    pick('email')
    fireEvent.change(screen.getByLabelText(/password/i), { target: { value: 'hunter2' } })
    fireEvent.click(screen.getByRole('button', { name: '← All sign-in options' }))
    pick('email')
    expect((screen.getByLabelText(/password/i) as HTMLInputElement).value).toBe('')
  })

  it('forgets the pasted token when the method is taken away under its form', () => {
    const { rerender } = render(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    pick('a token')
    fireEvent.change(tokenField(), { target: { value: 'tmp_secret' } })
    // The host's flag flickers off and back on: the card falls back to the list.
    rerender(<LoginCard clientId="adh" postLoginRedirect="/home" showToken={false} />)
    expect(screen.queryByLabelText('Token')).toBeNull()
    rerender(<LoginCard clientId="adh" postLoginRedirect="/home" showToken />)
    // Back on the list, not straight into the old form, and the token is gone.
    expect(screen.queryByLabelText('Token')).toBeNull()
    pick('a token')
    expect(tokenField().value).toBe('')
  })

  it('takes its copy from the host', () => {
    render(
      <LoginCard
        clientId="adh"
        postLoginRedirect="/home"
        showToken
        tokenButtonLabel="Use a token"
        tokenLabel="Personal token"
        tokenHint="Hint text"
        submitLabel="Sign in"
        backLabel="Back"
      />,
    )
    fireEvent.click(screen.getByRole('button', { name: 'Use a token' }))
    expect(screen.getByLabelText('Personal token')).toBeTruthy()
    expect(screen.getByText('Hint text')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Sign in' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Back' })).toBeTruthy()
  })
})
