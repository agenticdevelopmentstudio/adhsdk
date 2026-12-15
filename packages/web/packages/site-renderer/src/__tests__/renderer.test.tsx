import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, expectTypeOf, it, vi } from 'vitest';
import { themes } from '@adh-sdk/themes';
import type { ElementContext } from '../elements';
import {
  SiteRenderer,
  siteAwaitedReads,
  siteDataReads,
  siteImageRefs,
  siteReadsData,
  type SiteEmptyPart,
  type SiteRendererProps,
} from '../renderer';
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

  it('names an unknown type, draws nothing for a missing required prop, and still draws the elements beside them', () => {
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
    expect(shown.some((text) => text.startsWith('Chart'))).toBe(false);
    expect(container.textContent).not.toContain('waiting for data');
    expect(screen.getByText('Still here')).toBeInTheDocument();
  });

  it("draws the host's empty part in place of an element whose required props have no value", () => {
    const parts: SiteEmptyPart[] = [];
    render(
      <SiteRenderer
        document={doc(['c'], {
          c: {
            type: 'chart',
            props: { kind: 'bar', labels: { $data: '/sales/labels' }, series: { $data: '/sales/series' } },
          },
        })}
        data={{}}
        renderEmptyPart={(part) => {
          parts.push(part);
          return <p>{part.name} empty</p>;
        }}
      />,
    );
    expect(screen.getByText('Chart empty')).toBeInTheDocument();
    expect(parts[0]).toEqual({
      id: 'c',
      type: 'chart',
      name: 'Chart',
      missing: ['labels', 'series'],
      pointers: ['/sales/labels', '/sales/series'],
    });
  });

  it('reads data when an element drawn from root binds a prop or is a log stream', () => {
    expect(siteReadsData(doc(['h'], { h: { type: 'heading', props: { text: 'Static' } } }))).toBe(false);
    expect(siteReadsData(doc(['l'], { l: { type: 'log-stream', props: { stream: 'main' } } }))).toBe(true);
    expect(
      siteReadsData(
        doc(['s'], {
          s: { type: 'section', props: { title: 'Inside' }, children: ['m'] },
          m: { type: 'markdown', props: { content: { $data: '/content' } } },
        }),
      ),
    ).toBe(true);
  });

  it('reads only what a push can feed: a named key, and a log stream by its name or the default', () => {
    // A binding of the whole data, or of an empty first token, names no key a push writes.
    expect(siteReadsData(doc(['j'], { j: { type: 'markdown', props: { content: { $data: '' } } } }))).toBe(false);
    expect(siteReadsData(doc(['j'], { j: { type: 'markdown', props: { content: { $data: '//x' } } } }))).toBe(false);
    // A log stream that writes no stream shows the catalog's default, `main`.
    expect(siteDataReads(doc(['l'], { l: { type: 'log-stream', props: {} } }))).toEqual({ keys: [], streams: ['main'] });
    // An empty stream name shows nothing a push can name.
    expect(siteReadsData(doc(['l'], { l: { type: 'log-stream', props: { stream: '' } } }))).toBe(false);
    expect(
      siteDataReads(
        doc(['a', 'b', 'l', 'm'], {
          a: { type: 'chart', props: { labels: { $data: '/sales/labels' }, series: { $data: '/sales/series' } } },
          b: { type: 'markdown', props: { content: { $data: '/a~1b' } } },
          l: { type: 'log-stream', props: { stream: 'build' } },
          m: { type: 'log-stream', props: { stream: 'build' } },
        }),
      ),
    ).toEqual({ keys: ['sales', 'a/b'], streams: ['build'] });
  });

  it('awaits a key also bound without a $literal, and never a literal-only key in a container child (site-renderer-100)', () => {
    // `title` is bound beside a literal by the heading and without one by the markdown: still awaited.
    expect(
      siteAwaitedReads(
        doc(['h', 'm'], {
          h: { type: 'heading', props: { text: { $data: '/title', $literal: 'Hi' } } },
          m: { type: 'markdown', props: { content: { $data: '/title' } } },
        }),
      ),
    ).toEqual({ keys: ['title'], streams: [] });
    // A section's child binds `note` only beside a literal: not awaited, though siteDataReads reads it.
    const nested = doc(['s'], {
      s: { type: 'section', props: { title: 'Inside' }, children: ['h'] },
      h: { type: 'heading', props: { text: { $data: '/note', $literal: 'Typed' } } },
    });
    expect(siteAwaitedReads(nested)).toEqual({ keys: [], streams: [] });
    expect(siteDataReads(nested)).toEqual({ keys: ['note'], streams: [] });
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

describe('SiteRenderer — site files by id (7.2.2)', () => {
  const API = 'https://api.example';
  const BASE = `${API}/api/public/sites/acme/status`;
  const page = doc(['img', 'link'], {
    img: { type: 'image', props: { src: { $data: '/shot' }, alt: 'Shot' } },
    link: { type: 'file-link', props: { file: '/files/brief.pdf' } },
  });
  const files = { '/files/shot.png': 'file_shot', '/files/brief.pdf': 'file_brief' };

  it("draws an image and a file link from the file's content address under fileBase, and no other host", () => {
    const { container } = render(
      <SiteRenderer document={page} data={{ shot: '/files/shot.png' }} fileIds={files} fileBase={BASE} />,
    );
    const img = container.querySelector('img');
    const link = screen.getByText('Download').closest('a');
    expect(img).toHaveAttribute('src', `${BASE}/files/file_shot/content`);
    expect(link).toHaveAttribute('href', `${BASE}/files/file_brief/content`);
    for (const url of [img!.getAttribute('src')!, link!.getAttribute('href')!]) {
      expect(new URL(url).origin).toBe(API);
    }
  });

  it('draws blob URLs from fileUrls, and hands a file link to onFileOpen', () => {
    const onFileOpen = vi.fn();
    const { container } = render(
      <SiteRenderer
        document={page}
        data={{ shot: '/files/shot.png' }}
        fileIds={files}
        fileBase={null}
        fileUrls={{ file_shot: 'blob:hub/shot' }}
        onFileOpen={onFileOpen}
      />,
    );
    expect(container.querySelector('img')).toHaveAttribute('src', 'blob:hub/shot');
    fireEvent.click(screen.getByRole('button', { name: 'Download' }));
    expect(onFileOpen).toHaveBeenCalledWith('file_brief');
  });

  // The prop was `files` (path to URL) before file bytes went through the hub; it now holds ids
  // under a new name, so a host still passing URLs as `files` gets a compile error, not blank files.
  it('takes file ids as fileIds and has no files prop', () => {
    expectTypeOf<SiteRendererProps>().toHaveProperty('fileIds');
    expectTypeOf<SiteRendererProps>().not.toHaveProperty('files');
    expectTypeOf<ElementContext>().toHaveProperty('fileIds');
    expectTypeOf<ElementContext>().not.toHaveProperty('files');
  });

  it("lists the file references the page's images show, bindings resolved, through containers", () => {
    const nested = doc(['card', 'img'], {
      card: { type: 'card', props: { title: 'Run' }, children: ['inner'] },
      inner: { type: 'image', props: { src: '/files/inner.png', alt: 'Inner' } },
      img: { type: 'image', props: { src: { $data: '/shot' }, alt: 'Shot' } },
      link: { type: 'file-link', props: { file: '/files/brief.pdf' } },
    });
    expect(siteImageRefs(nested, { shot: '/files/shot.png' })).toEqual(['/files/inner.png', '/files/shot.png']);
  });
});

/** Spy on console.error; `matching` returns the calls so far whose arguments include `text`. */
function consoleErrors(): { matching: (text: string) => unknown[][]; restore: () => void } {
  const spy = vi.spyOn(console, 'error').mockImplementation(() => {});
  return {
    matching: (text) =>
      spy.mock.calls.filter((args) => args.some((a: unknown) => typeof a === 'string' && a.includes(text))),
    restore: () => spy.mockRestore(),
  };
}

// React's warning for two siblings under one key.
const DUPLICATE_KEY = 'same key';

describe('SiteRenderer — the element error boundary', () => {
  // The `code` adapter is mocked above to return a component that throws on every render; the
  // boundary logs each catch with this message, so its count is how often the element re-threw.
  const CAUGHT = 'site element "Code" could not be drawn';
  const codeDoc = doc(['k'], { k: { type: 'code', props: { code: { $data: '/code' } } } });

  it('does not draw a broken element again when a re-render leaves its props unchanged', () => {
    const errors = consoleErrors();
    // Each render resolves the props into a fresh object, as a feed tick does.
    const { container, rerender } = render(<SiteRenderer document={codeDoc} data={{ code: 'echo hi' }} />);
    const first = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: 'echo hi', other: 1 }} />);
    rerender(<SiteRenderer document={codeDoc} data={{ code: 'echo hi', other: 2 }} />);
    const unchanged = errors.matching(CAUGHT).length;
    errors.restore();
    expect(first).toBeGreaterThan(0);
    expect(unchanged).toBe(first);
    expect(placeholders(container)).toContain('Code: could not be drawn');
  });

  it('tries a broken element again when its props change', () => {
    const errors = consoleErrors();
    const { container, rerender } = render(<SiteRenderer document={codeDoc} data={{ code: 'echo hi' }} />);
    const first = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: 'echo bye' }} />);
    const changed = errors.matching(CAUGHT).length;
    errors.restore();
    expect(changed).toBeGreaterThan(first);
    expect(placeholders(container)).toContain('Code: could not be drawn');
  });

  it('keys an object prop by its contents, not by its identity', () => {
    const errors = consoleErrors();
    const { rerender } = render(<SiteRenderer document={codeDoc} data={{ code: { a: 1, b: [1, 2] } }} />);
    const first = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: { a: 1, b: [1, 2] } }} />);
    const same = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: { a: 1, b: [1, 3] } }} />);
    const changed = errors.matching(CAUGHT).length;
    errors.restore();
    expect(same).toBe(first);
    expect(changed).toBeGreaterThan(same);
  });

  it('serializes a bigint prop, so a new bigint value resets the boundary and the same one does not', () => {
    const errors = consoleErrors();
    const { rerender } = render(<SiteRenderer document={codeDoc} data={{ code: BigInt(1) }} />);
    const first = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: BigInt(1) }} />);
    const same = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: BigInt(2) }} />);
    const changed = errors.matching(CAUGHT).length;
    errors.restore();
    expect(same).toBe(first);
    expect(changed).toBeGreaterThan(same);
  });

  it('serializes a cyclic prop without throwing, and still sees a change beside the cycle', () => {
    const cyclic = (x: number) => {
      const value: Record<string, unknown> = { x };
      value.self = value;
      return value;
    };
    const errors = consoleErrors();
    const { container, rerender } = render(<SiteRenderer document={codeDoc} data={{ code: cyclic(1) }} />);
    const first = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: cyclic(1) }} />);
    const same = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: cyclic(2) }} />);
    const changed = errors.matching(CAUGHT).length;
    errors.restore();
    expect(same).toBe(first);
    expect(changed).toBeGreaterThan(same);
    expect(placeholders(container)).toContain('Code: could not be drawn');
  });

  it('keys a value referenced twice the same way on each render', () => {
    const shared = { n: 1 };
    const errors = consoleErrors();
    const { rerender } = render(<SiteRenderer document={codeDoc} data={{ code: { a: shared, b: shared } }} />);
    const first = errors.matching(CAUGHT).length;
    rerender(<SiteRenderer document={codeDoc} data={{ code: { a: shared, b: shared } }} />);
    const same = errors.matching(CAUGHT).length;
    errors.restore();
    expect(same).toBe(first);
  });
});

describe('SiteRenderer — keys for repeated ids', () => {
  it('gives every placement its own key, even beside ids that look like a repeat', () => {
    // A suffix key gave the second `x` the key `x~1`, the key of the element whose id is `x~1`.
    // The count now leads (`0:x~1`, `0:x`, `1:x`, `0:1:x`), so none of them collide.
    const errors = consoleErrors();
    const { container } = render(
      <SiteRenderer
        document={doc(['x~1', 'x', 'x', '1:x'], {
          x: { type: 'heading', props: { text: 'Plain' } },
          'x~1': { type: 'heading', props: { text: 'Tilde' } },
          '1:x': { type: 'heading', props: { text: 'Colon' } },
        })}
      />,
    );
    const duplicates = errors.matching(DUPLICATE_KEY);
    errors.restore();
    expect(duplicates).toEqual([]);
    expect(screen.getByText('Tilde')).toBeInTheDocument();
    expect(screen.getByText('Colon')).toBeInTheDocument();
    expect(screen.getAllByText('Plain')).toHaveLength(1);
    expect(placeholders(container)).toContain('Heading: drawn twice');
  });

  it('keys the repeated children of a container apart too', () => {
    const errors = consoleErrors();
    render(
      <SiteRenderer
        document={doc(['card'], {
          card: { type: 'card', props: { title: 'Outer' }, children: ['a~1', 'a', 'a', '1:a'] },
          a: { type: 'heading', props: { text: 'A' } },
          'a~1': { type: 'heading', props: { text: 'A tilde' } },
          '1:a': { type: 'heading', props: { text: 'A colon' } },
        })}
      />,
    );
    const duplicates = errors.matching(DUPLICATE_KEY);
    errors.restore();
    expect(duplicates).toEqual([]);
    expect(screen.getByText('A tilde')).toBeInTheDocument();
    expect(screen.getByText('A colon')).toBeInTheDocument();
  });
});

describe('SiteRenderer — accordion panels', () => {
  const accordionDoc = (openFirst: boolean, children: string[]) =>
    doc(['acc'], {
      acc: { type: 'accordion', props: { openFirst }, children },
      s: { type: 'section', props: { title: 'Same' } },
      t: { type: 'section', props: { title: 'Other' } },
      '1:s': { type: 'section', props: { title: 'Colon' } },
    });

  const expanded = () => screen.getAllByRole('button').map((b) => b.getAttribute('aria-expanded'));

  it('gives a section listed twice two panels, each under its own key', () => {
    const errors = consoleErrors();
    render(<SiteRenderer document={accordionDoc(false, ['s', 's', '1:s', 't'])} />);
    const duplicates = errors.matching(DUPLICATE_KEY);
    errors.restore();
    expect(duplicates).toEqual([]);
    expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual(['Same', 'Same', 'Colon', 'Other']);
  });

  it('opens only the first panel when the first section is listed again later', () => {
    render(<SiteRenderer document={accordionDoc(true, ['s', 't', 's'])} />);
    expect(expanded()).toEqual(['true', 'false', 'false']);
  });

  it('opens one panel of a repeated section without opening its twin', () => {
    render(<SiteRenderer document={accordionDoc(false, ['s', 's', 't'])} />);
    expect(expanded()).toEqual(['false', 'false', 'false']);
    fireEvent.click(screen.getAllByRole('button')[1]!);
    expect(expanded()).toEqual(['false', 'true', 'false']);
  });
});

describe('SiteRenderer — the heading is the site\'s', () => {
  const titleOnly = doc(['t'], { t: { type: 'title', props: {} } });
  const subtitleOnly = doc(['s'], { s: { type: 'subtitle', props: {} } });

  it('draws the site title for a title with no text, never a placeholder (site-renderer-074)', () => {
    const { container } = render(<SiteRenderer document={titleOnly} data={{}} site={{ title: 'Release board' }} />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Release board');
    expect(placeholders(container)).toEqual([]);
  });

  it('draws the slug when the site title is blank (site-renderer-074)', () => {
    const { container } = render(
      <SiteRenderer document={titleOnly} data={{}} site={{ title: '', slug: 'release-board' }} />,
    );
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('release-board');
    expect(placeholders(container)).toEqual([]);
  });

  it('draws nothing for a title of only spaces and no site (site-renderer-075)', () => {
    const { container } = render(
      <SiteRenderer document={doc(['t'], { t: { type: 'title', props: { text: '  ' } } })} data={{}} />,
    );
    expect(container.querySelector('h1')).toBeNull();
    expect(placeholders(container)).toEqual([]);
  });

  it('draws nothing for a title when the site title and slug are both blank', () => {
    const { container } = render(
      <SiteRenderer document={titleOnly} data={{}} site={{ title: ' ', slug: '' }} />,
    );
    expect(container.querySelector('h1')).toBeNull();
    expect(placeholders(container)).toEqual([]);
  });

  it('draws the description for a subtitle with no text, and nothing when it is null (site-renderer-076)', () => {
    const { container, rerender } = render(
      <SiteRenderer
        document={subtitleOnly}
        data={{}}
        site={{ title: 'Release board', description: 'What ships this week' }}
      />,
    );
    expect(screen.getByText('What ships this week').tagName).toBe('P');
    rerender(<SiteRenderer document={subtitleOnly} data={{}} site={{ title: 'Release board', description: null }} />);
    expect(screen.queryByText('What ships this week')).toBeNull();
    expect(container.querySelector('p')).toBeNull();
    expect(placeholders(container)).toEqual([]);
  });

  it('keeps literal title and subtitle text over the site', () => {
    render(
      <SiteRenderer
        document={doc(['t', 's'], {
          t: { type: 'title', props: { text: 'Literal title' } },
          s: { type: 'subtitle', props: { text: 'Literal subtitle' } },
        })}
        data={{}}
        site={{ title: 'Site title', description: 'Site description' }}
      />,
    );
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Literal title');
    expect(screen.getByText('Literal subtitle')).toBeInTheDocument();
    expect(screen.queryByText('Site title')).toBeNull();
    expect(screen.queryByText('Site description')).toBeNull();
  });

  it('falls back to the site when a bound title resolves to nothing', () => {
    render(
      <SiteRenderer
        document={doc(['t'], { t: { type: 'title', props: { text: { $data: '/run/title' } } } })}
        data={{}}
        site={{ title: 'Release board' }}
      />,
    );
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Release board');
  });

  it('redraws the heading when the site is renamed', () => {
    const { rerender } = render(<SiteRenderer document={titleOnly} data={{}} site={{ title: 'Before' }} />);
    rerender(<SiteRenderer document={titleOnly} data={{}} site={{ title: 'After' }} />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('After');
  });

  it('leaves the text of other elements alone', () => {
    // Only the site title's absence is asserted: what a heading with no text draws instead is
    // the empty-part rule's business, not this test's.
    render(
      <SiteRenderer
        document={doc(['h'], { h: { type: 'heading', props: {} } })}
        data={{}}
        site={{ title: 'Release board' }}
      />,
    );
    expect(screen.queryByText('Release board')).toBeNull();
  });
});

describe('SiteRenderer — a binding keeps its literal (2.5)', () => {
  const described = (text: unknown) => doc(['d'], { d: { type: 'description', props: { text } } });

  it('draws the text of a description with no Data key (2.5.1)', () => {
    render(<SiteRenderer document={described('Typed by the owner')} data={{}} />);
    expect(screen.getByText('Typed by the owner')).toBeInTheDocument();
  });

  it('draws the literal of a description whose Data key has no data (2.5.2)', () => {
    render(<SiteRenderer document={described({ $data: '/description', $literal: 'Typed by the owner' })} data={{}} />);
    expect(screen.getByText('Typed by the owner')).toBeInTheDocument();
  });

  it('draws the pushed value in place of the literal once it arrives (2.5.3)', () => {
    const page = described({ $data: '/description', $literal: 'Typed by the owner' });
    const { rerender } = render(<SiteRenderer document={page} data={{}} />);
    rerender(<SiteRenderer document={page} data={{ description: 'Pushed from the run' }} />);
    expect(screen.getByText('Pushed from the run')).toBeInTheDocument();
    expect(screen.queryByText('Typed by the owner')).toBeNull();
  });

  it('draws the newest pushed value when it is replaced (2.5.13)', () => {
    const page = described({ $data: '/description', $literal: 'Typed by the owner' });
    const { rerender } = render(<SiteRenderer document={page} data={{ description: 'First' }} />);
    rerender(<SiteRenderer document={page} data={{ description: 'Second' }} />);
    expect(screen.getByText('Second')).toBeInTheDocument();
    expect(screen.queryByText('First')).toBeNull();
  });

  it('draws nothing for a binding with no literal and no data, as before (2.5.4)', () => {
    const parts: SiteEmptyPart[] = [];
    const { container } = render(
      <SiteRenderer
        document={described({ $data: '/description' })}
        data={{}}
        renderEmptyPart={(part) => {
          parts.push(part);
          return null;
        }}
      />,
    );
    expect(container.textContent).toBe('');
    expect(parts).toEqual([
      { id: 'd', type: 'description', name: 'Description', missing: ['text'], pointers: ['/description'] },
    ]);
  });

  it('falls back to the literal when the Data key was pushed null or an empty string (2.5.11)', () => {
    const page = described({ $data: '/description', $literal: 'Typed by the owner' });
    const { rerender } = render(<SiteRenderer document={page} data={{ description: null }} />);
    expect(screen.getByText('Typed by the owner')).toBeInTheDocument();
    rerender(<SiteRenderer document={page} data={{ description: '' }} />);
    expect(screen.getByText('Typed by the owner')).toBeInTheDocument();
  });
});

describe('SiteRenderer — an image or file link with no file chosen (2.2)', () => {
  const page = doc(['img', 'link'], {
    img: { type: 'image', props: { alt: 'Describe the image' } },
    link: { type: 'file-link', props: {} },
  });

  it('draws nothing for a visitor, who has no renderEmptyPart (2.2.13)', () => {
    const { container } = render(<SiteRenderer document={page} data={{}} />);
    expect(container.textContent).toBe('');
    expect(container.querySelector('img')).toBeNull();
    expect(container.querySelector('a')).toBeNull();
    expect(placeholders(container)).toEqual([]);
  });

  it('hands the host an empty part marked noFile, which a manager shows as No file chosen (2.2.12)', () => {
    const parts: SiteEmptyPart[] = [];
    render(
      <SiteRenderer
        document={page}
        data={{}}
        renderEmptyPart={(part) => {
          parts.push(part);
          return null;
        }}
      />,
    );
    expect(parts).toEqual([
      { id: 'img', type: 'image', name: 'Image', missing: ['src'], pointers: [], noFile: true },
      { id: 'link', type: 'file-link', name: 'File link', missing: ['file'], pointers: [], noFile: true },
    ]);
  });

  it('does not mark a bound file prop that has no data as noFile: it waits for its data', () => {
    const parts: SiteEmptyPart[] = [];
    render(
      <SiteRenderer
        document={doc(['img'], { img: { type: 'image', props: { src: { $data: '/shot' }, alt: 'Shot' } } })}
        data={{}}
        renderEmptyPart={(part) => {
          parts.push(part);
          return null;
        }}
      />,
    );
    expect(parts).toEqual([{ id: 'img', type: 'image', name: 'Image', missing: ['src'], pointers: ['/shot'] }]);
  });
});

describe('SiteRenderer — a file list (adh-sites-ux-fixes 4.2)', () => {
  const FILE_BASE = 'https://api.example/api/public/sites/acme/status';
  const FILE_IDS = { '/files/brief.pdf': 'file_brief' };

  it('4.2.11 draws nothing for a visitor when the list holds no files', () => {
    const page = doc(['list'], { list: { type: 'file-list', props: { files: [], title: 'Downloads' } } });
    const { container } = render(<SiteRenderer document={page} fileIds={FILE_IDS} fileBase={FILE_BASE} />);
    expect(container.textContent).toBe('');
    expect(container.querySelector('a, button')).toBeNull();
    expect(placeholders(container)).toEqual([]);
  });

  it('4.2.12 hands the manager\'s renderEmptyPart a part marked noFiles when the list holds no files', () => {
    const page = doc(['list'], { list: { type: 'file-list', props: { files: [] } } });
    const parts: SiteEmptyPart[] = [];
    const { container } = render(
      <SiteRenderer
        document={page}
        renderEmptyPart={(part) => {
          parts.push(part);
          return part.noFiles ? <p>No files in this list yet</p> : null;
        }}
      />,
    );
    expect(parts).toEqual([
      { id: 'list', type: 'file-list', name: 'File list', missing: ['files'], pointers: [], noFiles: true },
    ]);
    expect(container.textContent).toBe('No files in this list yet');
  });

  it('4.2.17 draws a file-list through its adapter, never as Unknown element', () => {
    const page = doc(['list'], { list: { type: 'file-list', props: { files: ['/files/brief.pdf'] } } });
    const { container } = render(
      <SiteRenderer document={page} fileIds={FILE_IDS} fileBase={FILE_BASE} fileSizes={{ file_brief: 2048 }} />,
    );
    expect(container.textContent).not.toContain('Unknown element');
    expect(placeholders(container)).toEqual([]);
    expect(screen.getByText('brief.pdf').closest('a')).toHaveAttribute('download', 'brief.pdf');
    expect(screen.getByText('2.0 KB')).toBeInTheDocument();
  });
});
