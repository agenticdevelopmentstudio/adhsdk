/** CopyableLink: a full URL as a live link that opens in a new tab, with a copy button that
 *  copies the same full URL (adh-sites-ux-fixes 1.3.5 to 1.3.9). */
/// <reference types="@testing-library/jest-dom/vitest" />
import { render, screen, fireEvent, act } from '@testing-library/react'
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { CopyableLink } from '../components/copyable-link'

const SITE_URL = 'https://hub.test/mikefullerton/sites/test-page'
let writeText: ReturnType<typeof vi.fn>

beforeEach(() => {
  writeText = vi.fn().mockResolvedValue(undefined)
  Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true })
})
afterEach(() => {
  vi.restoreAllMocks()
})

describe('CopyableLink', () => {
  it('1.3.8 shows the full URL, scheme included, as the link text and its href', () => {
    render(<CopyableLink url={SITE_URL} />)
    const link = screen.getByRole('link', { name: SITE_URL })
    expect(link).toHaveAttribute('href', SITE_URL)
    expect(link).toHaveTextContent(/^https:\/\//)
  })

  it('1.3.2 opens in a new tab', () => {
    render(<CopyableLink url={SITE_URL} />)
    expect(screen.getByRole('link')).toHaveAttribute('target', '_blank')
  })

  it('1.3.9 carries rel=noopener noreferrer', () => {
    render(<CopyableLink url={SITE_URL} />)
    expect(screen.getByRole('link')).toHaveAttribute('rel', 'noopener noreferrer')
  })

  it('1.3.7 the copy button copies the full URL', async () => {
    render(<CopyableLink url={SITE_URL} />)
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: 'Copy address' }))
    })
    expect(writeText).toHaveBeenCalledWith(SITE_URL)
  })

  it('names the copy button by copyLabel', () => {
    render(<CopyableLink url={SITE_URL} copyLabel="Copy site URL" />)
    expect(screen.getByRole('button', { name: 'Copy site URL' })).toBeInTheDocument()
  })

  it('forwards className to the wrapper and linkClassName to the anchor', () => {
    const { container } = render(<CopyableLink url={SITE_URL} className="ml-auto" linkClassName="text-sm" />)
    expect(container.firstElementChild).toHaveClass('ml-auto')
    expect(screen.getByRole('link')).toHaveClass('text-sm')
  })
})
