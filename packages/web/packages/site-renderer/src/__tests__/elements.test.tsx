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
    fileSizes: { file_brief: 1536, file_diagram: 9 },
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
  'file-list': { props: { files: ['/files/narratives-brief.pdf'] }, children: [] },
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
    expect(catalogTypes).toHaveLength(31);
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

describe('file-list (adh-sites-ux-fixes 4.2)', () => {
  const fileList = ELEMENT_ADAPTERS['file-list']!;
  const BRIEF = '/files/narratives-brief.pdf';
  const DIAGRAM = '/files/run-diagram.png';

  /** Each row's link: the anchor (or the host's button) that carries the file's name. */
  function links(container: HTMLElement): HTMLElement[] {
    return Array.from(container.querySelectorAll<HTMLElement>('li a, li button'));
  }

  it('4.2.4 draws a file list holding one of the site\'s files', () => {
    const { container } = render(<>{fileList({ files: [BRIEF] }, makeContext())}</>);
    expect(links(container).map((link) => link.textContent)).toEqual(['narratives-brief.pdf']);
  });

  it('4.2.5 draws a file list holding several of the site\'s files, in order', () => {
    const { container } = render(<>{fileList({ files: [DIAGRAM, BRIEF] }, makeContext())}</>);
    expect(links(container).map((link) => link.textContent)).toEqual(['run-diagram.png', 'narratives-brief.pdf']);
  });

  it("8.1 draws a file list of 150 of the site's files, every one of them, in order", () => {
    const paths = Array.from({ length: 150 }, (_, i) => `/files/f${i}.txt`);
    const fileIds = Object.fromEntries(paths.map((path, i) => [path, `file_${i}`]));
    const ctx = makeContext([], { fileIds });
    const { container } = render(<>{fileList({ files: paths }, ctx)}</>);
    expect(links(container).map((link) => link.textContent)).toEqual(paths.map((_, i) => `f${i}.txt`));
  });

  it('4.2.6 shows the title of a file list that has one', () => {
    render(<>{fileList({ files: [BRIEF], title: 'Downloads' }, makeContext())}</>);
    expect(screen.getByText('Downloads')).toBeInTheDocument();
  });

  it('4.2.7 draws a file list without a title, with no title above it', () => {
    const { container } = render(<>{fileList({ files: [BRIEF] }, makeContext())}</>);
    expect(links(container)).toHaveLength(1);
    expect(container.textContent).toBe('narratives-brief.pdf1.5 KB');
  });

  it('4.2.8 draws each file as a link showing its name', () => {
    const { container } = render(<>{fileList({ files: [DIAGRAM, BRIEF] }, makeContext())}</>);
    expect(screen.getByText('run-diagram.png').closest('a')).not.toBeNull();
    expect(screen.getByText('narratives-brief.pdf').closest('a')).not.toBeNull();
    expect(container.querySelectorAll('li a')).toHaveLength(2);
  });

  it("4.2.9 shows each file's size", () => {
    render(<>{fileList({ files: [DIAGRAM, BRIEF] }, makeContext())}</>);
    expect(screen.getByText('9 B')).toBeInTheDocument();
    expect(screen.getByText('1.5 KB')).toBeInTheDocument();
  });

  it('4.2.10 each link downloads its file: the content address, saved under its name', () => {
    render(<>{fileList({ files: [DIAGRAM, BRIEF] }, makeContext())}</>);
    const brief = screen.getByText('narratives-brief.pdf').closest('a')!;
    expect(brief).toHaveAttribute('href', `${FILE_BASE}/files/file_brief/content`);
    expect(brief).toHaveAttribute('download', 'narratives-brief.pdf');
    const diagram = screen.getByText('run-diagram.png').closest('a')!;
    expect(diagram).toHaveAttribute('href', `${FILE_BASE}/files/file_diagram/content`);
    expect(diagram).toHaveAttribute('download', 'run-diagram.png');
  });

  it('4.2.10 each link hands its file to the host when the host opens files itself', () => {
    const onFileOpen = vi.fn();
    const { container } = render(
      <>{fileList({ files: [DIAGRAM, BRIEF] }, makeContext([], { fileBase: null, onFileOpen }))}</>,
    );
    expect(container.querySelector('a')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'narratives-brief.pdf' }));
    expect(onFileOpen).toHaveBeenCalledWith('file_brief');
    fireEvent.click(screen.getByRole('button', { name: 'run-diagram.png' }));
    expect(onFileOpen).toHaveBeenLastCalledWith('file_diagram');
  });

  it('4.2.21 leaves out a path the site holds no file for, never drawing it as a broken link', () => {
    const { container } = render(<>{fileList({ files: ['/files/gone.pdf', BRIEF] }, makeContext())}</>);
    expect(screen.queryByText('gone.pdf')).toBeNull();
    expect(links(container).map((link) => link.textContent)).toEqual(['narratives-brief.pdf']);
    expect(container.querySelector('[href*="gone"]')).toBeNull();
  });

  it('4.2.21 draws nothing when none of its paths is a file the site holds', () => {
    const { container } = render(<>{fileList({ files: ['/files/gone.pdf'], title: 'Downloads' }, makeContext())}</>);
    expect(container.textContent).toBe('');
    expect(container.querySelector('a, button')).toBeNull();
  });
});

describe('file names shown whole and downloaded under (adh-sites-ux-fixes 4.1.10, 4.1.12, 4.2.22)', () => {
  const NAMES = [
    'Screenshot 2026-05-18 at 3.49.36\u202fPM.png',
    'what?.pdf',
    'notes #3.txt',
    '100% done & dusted.txt',
    'résumé café.pdf',
    'party 🎉.png',
  ];
  const fileIds = Object.fromEntries(NAMES.map((name, i) => [`/files/${name}`, `file_${i}`]));
  const fileSizes = Object.fromEntries(NAMES.map((_name, i) => [`file_${i}`, 100]));
  const ctx = () => makeContext([], { fileIds, fileSizes });

  it.each(NAMES)('4.2.22 a file list shows %s whole, and its link downloads under that name', (name) => {
    const { container } = render(<>{ELEMENT_ADAPTERS['file-list']!({ files: [`/files/${name}`] }, ctx())}</>);
    const link = container.querySelector('li a')!;
    expect(link.textContent).toBe(name);
    expect(link).toHaveAttribute('download', name);
    expect(link).toHaveAttribute('href', `${FILE_BASE}/files/${fileIds[`/files/${name}`]}/content`);
  });

  it.each(NAMES)('4.1.10 a file link shows %s whole, and 4.1.12 its Download saves under that name', (name) => {
    // Read through textContent, not getByText: its normaliser folds the narrow no-break space.
    const { container } = render(<>{ELEMENT_ADAPTERS['file-link']!({ file: `/files/${name}` }, ctx())}</>);
    expect(container.querySelector('.truncate')!.textContent).toBe(name);
    const download = screen.getByText('Download').closest('a')!;
    expect(download).toHaveAttribute('download', name);
  });

  it('cuts only an https URL at its query and fragment', () => {
    render(<>{ELEMENT_ADAPTERS['file-link']!({ file: 'https://cdn.example/a/report.pdf?sig=1#p2' }, makeContext())}</>);
    expect(screen.getByText('report.pdf')).toBeInTheDocument();
  });

  it('4.1.14 a file link and an image referencing a name from before the change still resolve', () => {
    const { container } = render(
      <>
        {ELEMENT_ADAPTERS.image!({ src: '/files/run-diagram.png', alt: 'Run diagram' }, makeContext())}
        {ELEMENT_ADAPTERS['file-link']!({ file: '/files/narratives-brief.pdf' }, makeContext())}
      </>,
    );
    expect(container.querySelector('img')).toHaveAttribute('src', `${FILE_BASE}/files/file_diagram/content`);
    expect(screen.getByText('narratives-brief.pdf')).toBeInTheDocument();
    const download = screen.getByText('Download').closest('a')!;
    expect(download).toHaveAttribute('href', `${FILE_BASE}/files/file_brief/content`);
    expect(download).toHaveAttribute('download', 'narratives-brief.pdf');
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
