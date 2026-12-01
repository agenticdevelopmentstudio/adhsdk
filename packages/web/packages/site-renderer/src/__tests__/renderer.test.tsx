import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { themes } from '@adh-sdk/themes';
import { SiteRenderer } from '../renderer';
import type { SiteDocument, SiteElement } from '../site-document';

// The real renderer runs shiki asynchronously; these tests only need to know what was drawn.
vi.mock('@adh-sdk/markdown', () => ({
  MarkdownRenderer: ({ content }: { content: string }) => <div data-testid="markdown">{content}</div>,
}));

// Two adapters are swapped for ones that fail: `divider` throws while the walk calls it, and
// `code` returns a component that throws while React renders it. No other test here uses either.
vi.mock('../elements', async (importOriginal) => {
  const original = await importOriginal<typeof import('../elements')>();
  function Thrower(): never {
    throw new Error('component exploded');
  }
  return {
    ...original,
    ELEMENT_ADAPTERS: {
      ...original.ELEMENT_ADAPTERS,
      divider: () => {
        throw new Error('adapter exploded');
      },
      code: () => <Thrower />,
    },
  };
});

function doc(root: string[], elements: Record<string, SiteElement>): SiteDocument {
  return { schemaVersion: 1, root, elements };
}

function placeholders(container: HTMLElement): string[] {
  return Array.from(container.querySelectorAll('[data-site-placeholder]')).map((el) => el.textContent ?? '');
}

describe('SiteRenderer', () => {
  it('resolves a binding, unescaping ~1 in a key', () => {
    render(
      <SiteRenderer
        document={doc(['h'], { h: { type: 'heading', props: { text: { $data: '/run/a~1b' } } } })}
        data={{ run: { 'a/b': 'Bound heading' } }}
      />,
    );
    expect(screen.getByText('Bound heading')).toBeInTheDocument();
  });

  it('leaves the default in place when a binding resolves to nothing (progress-bar.showPercent)', () => {
    render(
      <SiteRenderer
        document={doc(['p'], {
          p: {
            type: 'progress-bar',
            props: { progress: { done: 3, total: 4 }, showPercent: { $data: '/nowhere' } },
          },
        })}
        data={{}}
      />,
    );
    expect(screen.getByText('75%')).toBeInTheDocument();
  });

  it('names an unknown type and a missing required prop, and still draws the elements beside them', () => {
    const { container } = render(
      <SiteRenderer
        document={doc(['a', 'b', 'c'], {
          a: { type: 'gauge', props: {} },
          b: { type: 'heading', props: { text: 'Still here' } },
          c: { type: 'chart', props: { kind: 'bar', labels: { $data: '/labels' }, series: { $data: '/series' } } },
        })}
        data={{}}
      />,
    );
    const shown = placeholders(container);
    expect(shown.some((text) => text.includes('Unknown element "gauge"'))).toBe(true);
    expect(shown).toContain('Chart: waiting for data');
    expect(screen.getByText('Still here')).toBeInTheDocument();
  });

  it('shows the reason of a value of the wrong shape', () => {
    const { container } = render(
      <SiteRenderer
        document={doc(['p'], { p: { type: 'progress-bar', props: { progress: { $data: '/progress' } } } })}
        data={{ progress: 'most of it' }}
      />,
    );
    expect(placeholders(container)).toContain('Progress bar: progress must be an object');
  });

  it('contains an adapter that throws, and a component that throws, and draws the rest', () => {
    const spy = vi.spyOn(console, 'error').mockImplementation(() => {});
    const { container } = render(
      <SiteRenderer
        document={doc(['d', 'h', 'k'], {
          d: { type: 'divider', props: {} },
          h: { type: 'heading', props: { text: 'Between them' } },
          k: { type: 'code', props: { code: 'echo hi' } },
        })}
      />,
    );
    spy.mockRestore();
    const shown = placeholders(container);
    expect(shown).toContain('Divider: could not be drawn');
    expect(shown).toContain('Code: could not be drawn');
    expect(screen.getByText('Between them')).toBeInTheDocument();
  });

  it('draws an id placed twice once, and names a missing id', () => {
    const { container } = render(
      <SiteRenderer
        document={doc(['h', 'h', 'ghost'], { h: { type: 'heading', props: { text: 'Once only' } } })}
      />,
    );
    expect(screen.getAllByText('Once only')).toHaveLength(1);
    const shown = placeholders(container);
    expect(shown).toContain('Heading: drawn twice');
    expect(shown.some((text) => text.includes('"ghost"'))).toBe(true);
  });

  it('draws a container\'s children through the same walk', () => {
    render(
      <SiteRenderer
        document={doc(['card'], {
          card: { type: 'card', props: { title: 'Outer' }, children: ['inner'] },
          inner: { type: 'heading', props: { text: { $data: '/inner' } } },
        })}
        data={{ inner: 'Inner heading' }}
      />,
    );
    expect(screen.getByText('Outer')).toBeInTheDocument();
    expect(screen.getByText('Inner heading')).toBeInTheDocument();
  });

  it('renders a scoped <style> for a known themeKey, and none for an unknown one', () => {
    const key = Object.hasOwn(themes, 'dracula') ? 'dracula' : Object.keys(themes)[0];
    const known = render(<SiteRenderer document={doc([], {})} themeKey={key} colorMode="dark" />);
    const scope = known.container.querySelector('[data-site-scope]')?.getAttribute('data-site-scope');
    expect(scope).toBeTruthy();
    const style = known.container.querySelector('style');
    expect(style).not.toBeNull();
    expect(style?.innerHTML).toContain(`@scope ([data-site-scope="${scope}"])`);
    known.unmount();

    const unknown = render(<SiteRenderer document={doc([], {})} themeKey="no-such-theme" />);
    expect(unknown.container.querySelector('style')).toBeNull();
  });

  it('renders no href for a bound link of javascript:x', () => {
    const { container } = render(
      <SiteRenderer
        document={doc(['l'], { l: { type: 'link-list', props: { links: { $data: '/links' } } } })}
        data={{ links: [{ label: 'Run it', url: 'javascript:x' }] }}
      />,
    );
    expect(screen.getByText('Run it')).toBeInTheDocument();
    expect(container.querySelector('[href]')).toBeNull();
  });
});
