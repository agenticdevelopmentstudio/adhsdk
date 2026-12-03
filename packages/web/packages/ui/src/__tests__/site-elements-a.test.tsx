/** Tests for the first six ADH Sites element components: Callout, CodeSnippet,
 *  KeyValueList, ImageFigure, StatusTag and ColumnGrid. jsdom cannot resolve
 *  Tailwind utilities into computed styles, so tone vectors assert the utility
 *  classes that produce them. */
/// <reference types="@testing-library/jest-dom/vitest" />
import { useLayoutEffect, useRef } from 'react'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, describe, it, expect, vi } from 'vitest'
import { Callout } from '../components/callout'
import { CodeSnippet } from '../components/code-snippet'
import { KeyValueList } from '../components/key-value-list'
import { ImageFigure } from '../components/image-figure'
import { StatusTag } from '../components/status-tag'
import { ColumnGrid, columnGridTemplate } from '../components/column-grid'

const slot = (c: HTMLElement, name: string) =>
  c.querySelector(`[data-slot="${name}"]`) as HTMLElement

describe('Callout', () => {
  it('renders its title and body', () => {
    render(<Callout title="Heads up">Costs are estimates.</Callout>)
    expect(screen.getByText('Heads up')).toBeInTheDocument()
    expect(screen.getByText('Costs are estimates.')).toBeInTheDocument()
  })

  it('defaults to the info tone', () => {
    const { container } = render(<Callout>Text</Callout>)
    expect(slot(container, 'callout')).toHaveClass('border-l-apt-blue', 'bg-apt-blue/10')
  })

  it('paints each tone with its own edge, tint and icon colour', () => {
    const tones = {
      info: ['border-l-apt-blue', 'bg-apt-blue/10', 'text-apt-blue'],
      success: ['border-l-apt-green', 'bg-apt-green/10', 'text-apt-green'],
      warning: ['border-l-apt-orange', 'bg-apt-orange/10', 'text-apt-orange'],
    } as const
    for (const [tone, [edge, tint, icon]] of Object.entries(tones)) {
      const { container, unmount } = render(
        <Callout tone={tone as keyof typeof tones}>Text</Callout>,
      )
      const root = slot(container, 'callout')
      expect(root).toHaveClass(edge, tint)
      expect(root.querySelector('svg')).toHaveClass(icon)
      unmount()
    }
  })

  it('merges className', () => {
    const { container } = render(<Callout className="extra">Text</Callout>)
    expect(slot(container, 'callout')).toHaveClass('extra')
  })
})

describe('CodeSnippet', () => {
  // A test that stubs the clipboard defines it on `navigator` itself; put back what was there,
  // so the stub never reaches a later test in this file.
  const clipboardBefore = Object.getOwnPropertyDescriptor(navigator, 'clipboard')
  afterEach(() => {
    if (clipboardBefore) Object.defineProperty(navigator, 'clipboard', clipboardBefore)
    else Reflect.deleteProperty(navigator, 'clipboard')
  })

  it('renders the code as text in a pre/code with a language label and copy button', () => {
    const code = 'adh sites data put <run> /progress'
    const { container } = render(<CodeSnippet code={code} language="bash" />)
    const el = container.querySelector('pre > code') as HTMLElement
    expect(el.textContent).toBe(code)
    expect(slot(container, 'code-snippet-language')).toHaveTextContent('bash')
    expect(screen.getByRole('button', { name: 'Copy code' })).toBeInTheDocument()
  })

  it('omits the language label when none is given', () => {
    const { container } = render(<CodeSnippet code="x" />)
    expect(slot(container, 'code-snippet-language')).toBeNull()
  })

  // Vectors 006 and 007: without `wrap` the block keeps its lines and scrolls sideways.
  it('scrolls sideways and keeps its lines by default', () => {
    const { container } = render(<CodeSnippet code={'a\n  b'} />)
    const pre = container.querySelector('pre') as HTMLElement
    const code = container.querySelector('pre > code') as HTMLElement
    expect(pre).toHaveClass('overflow-x-auto', 'pr-24')
    expect(pre).not.toHaveClass('whitespace-pre-wrap')
    expect(code).toHaveClass('whitespace-pre')
    expect(code.textContent).toBe('a\n  b')
  })

  // Vector 015: with `wrap` long lines wrap inside the box, which can shrink below its content.
  it('wraps long lines inside the box with wrap, and still copies the code exactly', async () => {
    const writeText = vi.fn().mockResolvedValue(undefined)
    Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true })
    const code = "adh sites data put -E eco-1 notes content --markdown <<'EOF'\n# <heading>\n\n<your Markdown>\nEOF"
    const { container } = render(<CodeSnippet code={code} wrap />)
    const pre = container.querySelector('pre') as HTMLElement
    const el = container.querySelector('pre > code') as HTMLElement
    expect(pre).toHaveClass('whitespace-pre-wrap')
    expect(pre).not.toHaveClass('overflow-x-auto')
    expect(el).toHaveClass('whitespace-pre-wrap')
    expect(el).not.toHaveClass('whitespace-pre')
    expect(slot(container, 'code-snippet')).toHaveClass('min-w-0')
    expect(el.textContent).toBe(code)
    fireEvent.click(screen.getByRole('button', { name: 'Copy code' }))
    await waitFor(() => expect(writeText).toHaveBeenCalledWith(code))
  })
})

describe('KeyValueList', () => {
  it('renders a dl with a muted key column', () => {
    const { container } = render(
      <KeyValueList
        items={[
          { key: 'Model', value: 'default' },
          { key: 'Workers', value: 4 },
        ]}
      />,
    )
    const dl = container.querySelector('dl')!
    const dts = dl.querySelectorAll('dt')
    const dds = dl.querySelectorAll('dd')
    expect(dts).toHaveLength(2)
    expect(dds).toHaveLength(2)
    expect(dts[0]).toHaveTextContent('Model')
    expect(dts[0]).toHaveClass('text-apt-text-muted')
    expect(dds[1]).toHaveTextContent('4')
  })
})

describe('ImageFigure', () => {
  it('renders a lazy image and a caption', () => {
    const { container } = render(
      <ImageFigure src="/files/run.png" alt="Run diagram" caption="Five phases" />,
    )
    const img = screen.getByAltText('Run diagram')
    expect(img).toHaveAttribute('src', '/files/run.png')
    expect(img).toHaveAttribute('loading', 'lazy')
    expect(img).toHaveAttribute('decoding', 'async')
    expect(container.querySelector('figcaption')).toHaveTextContent('Five phases')
  })

  it('shows the unavailable box when there is no src', () => {
    const { container } = render(<ImageFigure alt="Run diagram" />)
    expect(container.querySelector('img')).toBeNull()
    const box = slot(container, 'image-figure-unavailable')
    expect(box).toHaveAttribute('role', 'img')
    expect(box).toHaveAttribute('aria-label', 'Run diagram')
    expect(box).toHaveClass('h-[150px]')
  })

  it('swaps to the unavailable box when the image fails to load', () => {
    const { container } = render(<ImageFigure src="/missing.png" alt="Missing" />)
    fireEvent.error(container.querySelector('img')!)
    expect(container.querySelector('img')).toBeNull()
    expect(slot(container, 'image-figure-unavailable')).toBeInTheDocument()
  })

  it('tries a new src on its very first render after an earlier src failed', () => {
    // A layout effect in the parent runs on every commit, before any passive effect, so it sees
    // each frame React paints. A failed flag reset in an effect would commit one frame of the
    // unavailable box for the new src; the failure derived from the failed src commits none.
    const frames: (string | null)[] = []
    function Probe({ src }: { src: string }) {
      const ref = useRef<HTMLDivElement>(null)
      useLayoutEffect(() => {
        frames.push(ref.current!.querySelector('img')?.getAttribute('src') ?? null)
      })
      return (
        <div ref={ref}>
          <ImageFigure src={src} alt="Diagram" />
        </div>
      )
    }
    const { container, rerender } = render(<Probe src="/missing.png" />)
    fireEvent.error(container.querySelector('img')!)
    expect(container.querySelector('img')).toBeNull()

    const before = frames.length
    rerender(<Probe src="/files/run.png" />)
    const after = frames.slice(before)
    expect(after.length).toBeGreaterThan(0)
    expect(after.every((src) => src === '/files/run.png')).toBe(true)
    expect(screen.getByAltText('Diagram')).toHaveAttribute('src', '/files/run.png')
  })

  it('keeps a failed src failed across a re-render with the same src', () => {
    const { container, rerender } = render(<ImageFigure src="/missing.png" alt="Missing" caption="One" />)
    fireEvent.error(container.querySelector('img')!)
    rerender(<ImageFigure src="/missing.png" alt="Missing" caption="Two" />)
    expect(container.querySelector('img')).toBeNull()
    expect(slot(container, 'image-figure-unavailable')).toBeInTheDocument()
  })

  it('fails only the src that failed: a new src that fails too swaps to the box again', () => {
    const { container, rerender } = render(<ImageFigure src="/a.png" alt="Pic" />)
    fireEvent.error(container.querySelector('img')!)
    rerender(<ImageFigure src="/b.png" alt="Pic" />)
    expect(container.querySelector('img')).toHaveAttribute('src', '/b.png')
    fireEvent.error(container.querySelector('img')!)
    expect(container.querySelector('img')).toBeNull()
    expect(slot(container, 'image-figure-unavailable')).toBeInTheDocument()
  })
})

describe('StatusTag', () => {
  it('renders the status with a leading dot', () => {
    const { container } = render(<StatusTag status="running" tone="accent" />)
    const tag = slot(container, 'status-tag')
    expect(tag).toHaveTextContent('running')
    expect(tag.firstElementChild).toHaveClass('rounded-full', 'bg-current')
  })

  it('defaults to the neutral tone', () => {
    const { container } = render(<StatusTag status="queued" />)
    expect(slot(container, 'status-tag')).toHaveClass('border-apt-border', 'text-apt-text-muted')
  })

  it('paints each tone', () => {
    const tones = {
      accent: 'text-apt-gold-bright',
      success: 'text-apt-green',
      orange: 'text-apt-orange',
      error: 'text-apt-red',
      blue: 'text-apt-blue',
      muted: 'text-apt-text-dim',
    } as const
    for (const [tone, cls] of Object.entries(tones)) {
      const { container, unmount } = render(
        <StatusTag status="s" tone={tone as keyof typeof tones} />,
      )
      expect(slot(container, 'status-tag')).toHaveClass(cls)
      unmount()
    }
  })
})

describe('ColumnGrid', () => {
  const cols = (el: HTMLElement) => el.style.getPropertyValue('--cols')

  it('renders its children in a grid that stacks below sm', () => {
    const { container } = render(
      <ColumnGrid>
        <div>A</div>
        <div>B</div>
      </ColumnGrid>,
    )
    const grid = slot(container, 'column-grid')
    expect(grid).toHaveClass('grid', 'grid-cols-1', 'sm:[grid-template-columns:var(--cols)]')
    expect(grid.children).toHaveLength(2)
  })

  it('sets the template for each split', () => {
    const cases = {
      equal: 'minmax(0,1fr) minmax(0,1fr) minmax(0,1fr)',
      'wide-first': 'minmax(0,2fr) minmax(0,1fr) minmax(0,1fr)',
      'wide-last': 'minmax(0,1fr) minmax(0,1fr) minmax(0,2fr)',
    } as const
    for (const [split, template] of Object.entries(cases)) {
      const { container, unmount } = render(
        <ColumnGrid split={split as keyof typeof cases}>
          <div>A</div>
          <div>B</div>
          <div>C</div>
        </ColumnGrid>,
      )
      expect(cols(slot(container, 'column-grid'))).toBe(template)
      unmount()
    }
  })

  it('clamps the column count to 2 through 4', () => {
    expect(columnGridTemplate(1)).toBe('minmax(0,1fr) minmax(0,1fr)')
    expect(columnGridTemplate(6).split(' ')).toHaveLength(4)
  })
})
