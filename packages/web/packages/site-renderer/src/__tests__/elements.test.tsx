import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { LogTailLine } from '@adh-sdk/ui/blocks/log-tail';
import { propDefaults, siteCatalog } from '../catalog';
import { ELEMENT_ADAPTERS, ElementShapeError, type ElementContext } from '../elements';
import { SiteElementPlaceholder } from '../placeholder';
import { isBinding, resolvePointer, type SiteElement } from '../site-document';

// The real renderer runs shiki asynchronously; the adapters only decide WHETHER markdown renders.
vi.mock('@adh-sdk/markdown', () => ({
  MarkdownRenderer: ({ content }: { content: string }) => <div data-testid="markdown">{content}</div>,
}));

const LOG_LINES: LogTailLine[] = [
  { seq: 410, kind: 'error', text: 'extract a.md · provider timeout', at: '2026-12-01T14:02:11Z' },
  { seq: 411, kind: 'ok', text: 'extract b.md · 14 facts', at: '2026-12-01T14:02:19Z' },
];

const FILE_BASE = 'https://api.example/api/public/sites/acme/status';

function makeContext(children: readonly string[] = [], more: Partial<ElementContext> = {}): ElementContext {
  return {
    fileIds: {
      '/files/narratives-brief.pdf': 'file_brief',
      '/files/run-diagram.png': 'file_diagram',
    },
    fileBase: FILE_BASE,
    fileUrls: {},
    onFileOpen: null,
    logs: { main: LOG_LINES },
    children,
    renderChildren: (ids) => ids.map((id) => <div key={id} data-testid={`child-${id}`} />),
    childProps: (id) => ({ title: `Panel ${id}` }),
    panel: false,
    ...more,
  };
}

/** The first element of `type` in any template, with its bindings resolved against that template's sample data. */
function templateSample(type: string): { props: Record<string, unknown>; children: string[] } | undefined {
  for (const template of siteCatalog.templates) {
    const element: SiteElement | undefined = Object.values(template.document.elements).find((e) => e.type === type);
    if (!element) continue;
    const props: Record<string, unknown> = {};
    for (const [name, value] of Object.entries(element.props)) {
      if (isBinding(value)) {
        const resolved = resolvePointer(template.sampleData, value.$data);
        if (resolved !== undefined) props[name] = resolved;
      } else {
        props[name] = value;
      }
    }
    return { props, children: element.children ?? [] };
  }
  return undefined;
}

// Minimal valid props for the types no template uses, and the text a title and subtitle need: the
// templates leave theirs empty, for the renderer to fill from the site.
const MINIMAL: Record<string, { props: Record<string, unknown>; children: string[] }> = {
  title: { props: { text: 'Narratives run' }, children: [] },
  subtitle: { props: { text: 'Extracting facts from the planning repo' }, children: [] },
  badge: { props: { text: 'passing', tone: 'success' }, children: [] },
  card: { props: { title: 'Extraction' }, children: ['a', 'b'] },
  code: { props: { code: 'adh sites data put run /progress', language: 'bash' }, children: [] },
  divider: { props: { label: 'or' }, children: [] },
  heading: { props: { text: 'What is left', level: 3 }, children: [] },
  image: { props: { src: '/files/run-diagram.png', alt: 'Run diagram', caption: 'Five phases' }, children: [] },
  list: { props: { items: ['Collect', 'Extract'], ordered: true }, children: [] },
  steps: { props: { steps: ['Collect', 'Extract', 'Card'], current: 'Extract' }, children: [] },
};

function sampleFor(type: string): { props: Record<string, unknown>; children: string[] } {
  const sample = templateSample(type) ?? MINIMAL[type];
  if (!sample) throw new Error(`no sample props for ${type}`);
  // A template's props win; the minimal ones fill what it leaves out (a title's text).
  return {
    props: { ...propDefaults(type), ...MINIMAL[type]?.props, ...sample.props },
    children: sample.children,
  };
}

describe('ELEMENT_ADAPTERS', () => {
  it('covers exactly the catalog types', () => {
    const catalogTypes = siteCatalog.elements.map((element) => element.type).sort();
    expect(Object.keys(ELEMENT_ADAPTERS).sort()).toEqual(catalogTypes);
    expect(catalogTypes).toHaveLength(30);
  });

  for (const { type } of siteCatalog.elements) {
    it(`draws ${type} from its sample props`, () => {
      const adapter = ELEMENT_ADAPTERS[type]!;
      const { props, children } = sampleFor(type);
      const { container } = render(<>{adapter(props, makeContext(children))}</>);
      expect(container.firstChild).not.toBeNull();
    });
  }
});

describe('the sinks at the adapters', () => {
  it('renders a refused link-list link as text, with no href', () => {
    const { container } = render(
      <>
        {ELEMENT_ADAPTERS['link-list']!(
          { links: [{ label: 'Click me', url: 'javascript:alert(1)' }] },
          makeContext(),
        )}
      </>,
    );
    expect(screen.getByText('Click me')).toBeInTheDocument();
    expect(screen.getByText('Click me').closest('a')).toBeNull();
    expect(container.querySelector('[href]')).toBeNull();
  });

  it('renders markdown holding raw HTML as plain text', () => {
    const content = '<img src=x onerror=1>';
    const { container } = render(<>{ELEMENT_ADAPTERS.markdown!({ content }, makeContext())}</>);
    expect(container.querySelector('img')).toBeNull();
    expect(screen.queryByTestId('markdown')).toBeNull();
    expect(screen.getByText(content)).toBeInTheDocument();
  });

  it('renders safe markdown through the markdown renderer', () => {
    render(<>{ELEMENT_ADAPTERS.markdown!({ content: 'Some *text*' }, makeContext())}</>);
    expect(screen.getByTestId('markdown')).toHaveTextContent('Some *text*');
  });

  it('draws a file-link to an unknown site file without a Download link', () => {
    render(<>{ELEMENT_ADAPTERS['file-link']!({ file: '/files/gone.pdf' }, makeContext())}</>);
    expect(screen.getByText('gone.pdf')).toBeInTheDocument();
    expect(screen.queryByText('Download')).toBeNull();
  });

  it("draws an image and a file-link from the file's content address under fileBase", () => {
    const { container } = render(
      <>
        {ELEMENT_ADAPTERS.image!({ src: '/files/run-diagram.png', alt: 'Run diagram' }, makeContext())}
        {ELEMENT_ADAPTERS['file-link']!({ file: '/files/narratives-brief.pdf' }, makeContext())}
      </>,
    );
    expect(container.querySelector('img')).toHaveAttribute('src', `${FILE_BASE}/files/file_diagram/content`);
    expect(screen.getByText('Download').closest('a')).toHaveAttribute(
      'href',
      `${FILE_BASE}/files/file_brief/content`,
    );
  });

  it('hands a file-link click to onFileOpen with the file id when the host gives one', () => {
    const onFileOpen = vi.fn();
    const ctx = makeContext([], { fileBase: null, onFileOpen });
    const { container } = render(<>{ELEMENT_ADAPTERS['file-link']!({ file: '/files/narratives-brief.pdf' }, ctx)}</>);

    expect(container.querySelector('a')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Download' }));
    expect(onFileOpen).toHaveBeenCalledWith('file_brief');
    expect(screen.queryByText('This file is not available.')).toBeNull();
  });

  it('draws an image from its blob URL in fileUrls, and the unavailable box before it loads', () => {
    const blobCtx = makeContext([], { fileBase: null, fileUrls: { file_diagram: 'blob:hub/1' } });
    const { container, rerender } = render(
      <>{ELEMENT_ADAPTERS.image!({ src: '/files/run-diagram.png', alt: 'Run diagram' }, blobCtx)}</>,
    );
    expect(container.querySelector('img')).toHaveAttribute('src', 'blob:hub/1');

    rerender(
      <>{ELEMENT_ADAPTERS.image!({ src: '/files/run-diagram.png', alt: 'Run diagram' }, makeContext([], { fileBase: null }))}</>,
    );
    expect(container.querySelector('img')).toBeNull();
    expect(container.querySelector('[data-slot="image-figure-unavailable"]')).not.toBeNull();
  });
});

describe('shape checks', () => {
  it('throws ElementShapeError for table rows given a string', () => {
    expect(() =>
      ELEMENT_ADAPTERS.table!({ columns: [{ key: 'a', label: 'A' }], rows: 'not rows' }, makeContext()),
    ).toThrow(ElementShapeError);
  });
});

describe('table column alignment', () => {
  it('aligns a center column centred, a right column right, and a left or unset column left', () => {
    const { container } = render(
      <>
        {ELEMENT_ADAPTERS.table!(
          {
            columns: [
              { key: 'name', label: 'Name', align: 'left' },
              { key: 'state', label: 'State', align: 'center' },
              { key: 'count', label: 'Count', align: 'right' },
              { key: 'note', label: 'Note' },
            ],
            rows: [{ name: 'extract', state: 'ok', count: 14, note: 'fine' }],
          },
          makeContext(),
        )}
      </>,
    );
    const header = (key: string) => container.querySelector(`[role="columnheader"][data-col="${key}"]`)!;
    const cell = (key: string) => container.querySelector(`[role="cell"][data-col="${key}"]`)!;
    for (const at of [header, cell]) {
      expect(at('state')).toHaveClass('text-center');
      expect(at('state')).not.toHaveClass('text-right');
      expect(at('count')).toHaveClass('text-right');
      expect(at('count')).not.toHaveClass('text-center');
      for (const key of ['name', 'note']) {
        expect(at(key)).not.toHaveClass('text-center');
        expect(at(key)).not.toHaveClass('text-right');
      }
    }
    expect(cell('state')).toHaveTextContent('ok');
  });
});

describe('SiteElementPlaceholder', () => {
  it('names the element and the reason', () => {
    const { container } = render(<SiteElementPlaceholder name="Chart" reason="could not be drawn" />);
    expect(screen.getByText('Chart: could not be drawn')).toBeInTheDocument();
    expect(container.querySelector('[data-site-placeholder]')).not.toBeNull();
  });
});
