// @vitest-environment jsdom
import { render, screen, fireEvent, cleanup, waitFor } from '@testing-library/react'
import { describe, it, expect, afterEach, vi } from 'vitest'
import { ClientAuthSettingsPane } from './ClientAuthSettingsPane'
import {
  clientAuthApi,
  signInSettingsApi,
  signupListApi,
  type EcosystemClientAuth,
  type SignInSettingsPolicy,
} from '@adh-sdk/data/ecosystem-config'

// The pane reads its providers from the client auth include and its settings through the sign-in
// settings API (`/ecosystem/auth-settings/:id`); both are stubbed, the path helpers are real.
vi.mock('@adh-sdk/data/ecosystem-config', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/data/ecosystem-config')>()),
  clientAuthApi: {
    ecosystem: vi.fn(),
    updateEcosystem: vi.fn(),
  },
  signInSettingsApi: {
    read: vi.fn(),
    update: vi.fn(),
  },
  signupListApi: {
    list: vi.fn(),
  },
}))

const PROVIDERS = [
  { slug: 'github', name: 'GitHub' },
  { slug: 'google', name: 'Google' },
]

function config(over: Partial<EcosystemClientAuth['settings']> = {}): EcosystemClientAuth {
  return {
    settings: {
      signupMode: 'invite_only',
      loginEnabled: true,
      passwordEnabled: true,
      allowedProviders: null,
      loginAllowedEmails: null,
      ...over,
    },
    registration: null,
    providers: PROVIDERS,
  }
}

/** The stored sign-in settings behind a client auth answer: its policy, plus passkey and token. */
const policyOf = (c: EcosystemClientAuth): SignInSettingsPolicy => ({ ...c.settings, passkeyEnabled: true, tokenEnabled: false })

// Each test reads a different ecosystem: the item cache is shared across tests in this file.
let n = 0
async function renderPane(loaded: EcosystemClientAuth) {
  const id = `eco${++n}`
  vi.mocked(clientAuthApi.ecosystem).mockResolvedValue(loaded)
  const stored = policyOf(loaded)
  vi.mocked(signInSettingsApi.read).mockResolvedValue(stored)
  vi.mocked(signInSettingsApi.update).mockImplementation(async (_where, patch) => ({ ...stored, ...patch }))
  render(<ClientAuthSettingsPane ecosystemId={id} />)
  await screen.findByRole('switch', { name: 'Email and password' })
  return id
}

const save = () => fireEvent.click(screen.getByRole('button', { name: 'Save' }))
const putBody = () => vi.mocked(signInSettingsApi.update).mock.calls[0]?.[1]

// A base-ui Switch labels both its role="switch" span and a hidden checkbox, so it is found by role.
const sw = (name: string) => screen.getByRole('switch', { name })

afterEach(() => {
  cleanup()
  vi.clearAllMocks()
})

describe('ClientAuthSettingsPane', () => {
  it('sends only the policy fields that changed', async () => {
    const id = await renderPane(config())
    fireEvent.click(sw('Email and password'))
    fireEvent.change(screen.getByLabelText('Sign-up mode'), { target: { value: 'closed' } })
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalledTimes(1))
    expect(vi.mocked(signInSettingsApi.update).mock.calls[0]?.[0]).toEqual({ ecosystemId: id })
    expect(putBody()).toEqual({ passwordEnabled: false, signupMode: 'closed' })
  })

  it('turns one provider off into the list of the rest', async () => {
    await renderPane(config())
    fireEvent.click(sw('Google'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).toEqual({ allowedProviders: ['github'] })
  })

  it('sends null, not the full list, when every provider is on', async () => {
    await renderPane(config({ allowedProviders: ['github'] }))
    fireEvent.click(sw('Google'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).toEqual({ allowedProviders: null })
  })

  it('9.f6 the last provider switch is not disabled, and turning it off sends []', async () => {
    await renderPane(config({ allowedProviders: ['github'] }))
    expect(sw('GitHub')).not.toHaveAttribute('data-disabled')
    expect(sw('Google')).not.toHaveAttribute('data-disabled')
    expect(screen.queryByText('At least one provider stays on.')).toBeNull()
    fireEvent.click(sw('GitHub'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).toEqual({ allowedProviders: [] })
  })

  // Each application has its own login registration: the ecosystem's is neither shown nor sent.
  it('shows no login registration, even when the ecosystem still has one', async () => {
    await renderPane({
      ...config(),
      registration: { clientId: 'cid_1', allowedReturnOrigins: ['https://a.com'], redirectUris: [] },
    })
    expect(screen.queryByText('Login registration')).toBeNull()
    expect(screen.queryByDisplayValue('cid_1')).toBeNull()
    fireEvent.click(sw('Email and password'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).not.toHaveProperty('registration')
  })
})

describe('ClientAuthSettingsPane: who can sign in', () => {
  const ALICE = 'alice@example.com'
  const BOB = 'bob@example.com'
  const entry = (email: string) => ({
    id: `e-${email}`,
    email,
    roleId: null,
    setId: null,
    createdAt: '2026-11-22T00:00:00.000Z',
    grantedAt: null,
    grantedCustomerId: null,
  })

  it('starts as everyone, and draws no email rows: the people are the sign-up list', async () => {
    await renderPane(config())
    expect(sw('Only listed people')).not.toHaveAttribute('data-checked')
    expect(screen.getByText('Everyone can sign in.')).toBeInTheDocument()
    expect(screen.queryAllByPlaceholderText('name@example.com')).toHaveLength(0)
    expect(screen.queryByRole('button', { name: 'Add person' })).toBeNull()
  })

  it('links to the Sign-up list pane when the host says where it is', async () => {
    const id = `eco${++n}`
    vi.mocked(clientAuthApi.ecosystem).mockResolvedValue(config())
    vi.mocked(signInSettingsApi.read).mockResolvedValue(policyOf(config()))
    render(<ClientAuthSettingsPane ecosystemId={id} signupListHref="/acme/products/p1/signup-list" />)
    const link = await screen.findByRole('link', { name: 'sign-up list' })
    expect(link).toHaveAttribute('href', '/acme/products/p1/signup-list')
  })

  it('turned on, sends the sign-up list emails, read at save time', async () => {
    await renderPane(config())
    vi.mocked(signupListApi.list).mockResolvedValue([entry(ALICE), entry(BOB)])
    fireEvent.click(sw('Only listed people'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(signupListApi.list).toHaveBeenCalledTimes(1)
    expect(putBody()).toEqual({ loginAllowedEmails: [ALICE, BOB] })
  })

  it('turned on with an empty sign-up list, sends an empty list: nobody', async () => {
    await renderPane(config())
    vi.mocked(signupListApi.list).mockResolvedValue([])
    fireEvent.click(sw('Only listed people'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).toEqual({ loginAllowedEmails: [] })
  })

  it('turned off, sends null: everyone, without reading the sign-up list', async () => {
    await renderPane(config({ loginAllowedEmails: [ALICE] }))
    expect(sw('Only listed people')).toHaveAttribute('data-checked')
    fireEvent.click(sw('Only listed people'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).toEqual({ loginAllowedEmails: null })
    expect(signupListApi.list).not.toHaveBeenCalled()
  })

  it('never sends the list for another change while it stays on', async () => {
    await renderPane(config({ loginAllowedEmails: [ALICE] }))
    fireEvent.click(sw('Email and password'))
    save()
    await waitFor(() => expect(signInSettingsApi.update).toHaveBeenCalled())
    expect(putBody()).toEqual({ passwordEnabled: false })
  })

  it('ecosystem-config-037: fails the save, keeping the switch on, when the backend drops the list', async () => {
    const loaded = config()
    await renderPane(loaded)
    vi.mocked(signupListApi.list).mockResolvedValue([entry(ALICE)])
    // A backend without the allow-list strips the unknown field and answers 200.
    vi.mocked(signInSettingsApi.update).mockImplementation(async (_where, patch) => {
      const { loginAllowedEmails: _dropped, ...kept } = patch
      return { ...policyOf(loaded), ...kept }
    })
    fireEvent.click(sw('Only listed people'))
    save()
    expect(await screen.findByText(/sign-in list was not saved/)).toBeInTheDocument()
    expect(sw('Only listed people')).toHaveAttribute('data-checked')
  })
})
