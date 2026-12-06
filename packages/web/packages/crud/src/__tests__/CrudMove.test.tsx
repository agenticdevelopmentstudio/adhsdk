import '@testing-library/jest-dom/vitest'
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import type { AuthUser } from '@adh-sdk/auth'
import type { CrudColumn, CrudTableMeta } from '../types'
import type { CrudMover } from '../CrudMove'

// The move is an admin route, so crud never calls it: the Move action exists only when a site
// supplies a mover through `CrudMoveProvider`. Lists still go through `listAllV1`.
let auth: { user: AuthUser | null; isLoading: boolean } = { user: null, isLoading: false }
const admin = { id: 'u1', email: 'u@example.com', capabilities: ['admin'] } as unknown as AuthUser

vi.mock('@adh-sdk/auth/client', () => ({
  authedJson: vi.fn(),
  listAllV1: vi.fn(),
}))
vi.mock('@adh-sdk/auth', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/auth')>()),
  useOptionalAuth: () => auth,
  useAuth: () => auth,
}))

const { authedJson, listAllV1 } = vi.mocked(await import('@adh-sdk/auth/client'))
const { CrudDataView } = await import('../CrudDataView')
const { CrudMoveProvider } = await import('../CrudMove')

const col = (name: string, overrides: Partial<CrudColumn> = {}): CrudColumn => ({
  name,
  type: 'string',
  required: false,
  nullable: false,
  serverManaged: false,
  ...overrides,
})

/** An ecosystem-scoped, single-key table an admin may write: everything Move needs but a mover. */
const meta: CrudTableMeta = {
  key: 'personas/personas',
  schema: 'personas',
  table: 'personas',
  basePath: '/v1/personas/personas',
  itemPath: '/v1/personas/personas/{id}',
  pkParams: ['id'],
  exposure: 'owner',
  columns: [col('id', { serverManaged: true }), col('ecosystem_id'), col('name')],
}

const ROWS = [
  { id: 'r1', ecosystem_id: 'eco-a', name: 'One' },
  { id: 'r2', ecosystem_id: 'eco-a', name: 'Two' },
]

beforeEach(() => {
  auth = { user: admin, isLoading: false }
  authedJson.mockReset()
  listAllV1.mockReset()
  listAllV1.mockImplementation(async (path: string) =>
    path.startsWith('/api/v1/ecosystems')
      ? [{ id: 'eco-b', name: 'Bravo' }]
      : (ROWS as never[]),
  )
})

describe('the Move action', () => {
  it('with no provider, the Move action is not offered', async () => {
    render(<CrudDataView meta={meta} />)
    await screen.findByText('One')
    expect(screen.queryByRole('button', { name: /move to ecosystem/i })).not.toBeInTheDocument()
  })

  it('with a provider, Move calls the mover once per selected row and sums the counts', async () => {
    const counts: Record<string, Record<string, number>> = {
      r1: { 'personas.personas': 1, 'personas.memories': 2 },
      r2: { 'personas.personas': 1 },
    }
    const mover = vi.fn<CrudMover>(async ({ id }) => ({ moved: counts[id] ?? {} }))
    const user = userEvent.setup()
    render(
      <CrudMoveProvider mover={mover}>
        <CrudDataView meta={meta} />
      </CrudMoveProvider>,
    )
    await screen.findByText('One')
    await user.click(screen.getByRole('checkbox', { name: 'Select all rows' }))
    await user.click(screen.getByRole('button', { name: /move to ecosystem/i }))

    const dialog = await screen.findByRole('dialog')
    await waitFor(() => expect(listAllV1).toHaveBeenCalledWith('/api/v1/ecosystems'))
    await within(dialog).findByRole('option', { name: /bravo/i })
    await user.selectOptions(within(dialog).getByRole('combobox'), 'eco-b')
    await user.click(within(dialog).getByRole('button', { name: /preview what moves/i }))

    await waitFor(() => expect(mover).toHaveBeenCalledTimes(2))
    expect(mover).toHaveBeenCalledWith({ schema: 'personas', table: 'personas', id: 'r1', target: 'eco-b', dryRun: true })
    expect(mover).toHaveBeenCalledWith({ schema: 'personas', table: 'personas', id: 'r2', target: 'eco-b', dryRun: true })
    // Summed across the batch: two persona rows and the first row's two memories.
    expect(await within(dialog).findByText('Will move: 2 personas.personas, 2 personas.memories')).toBeInTheDocument()
    // Nothing reached the network on its own: the site's mover is the only route.
    expect(authedJson).not.toHaveBeenCalled()
  })
})
