import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { configureApiBase } from '@adh-sdk/data';
import type { AdhSiteFeed, AdhSiteFeedFile, AdhSiteRecord, AdhSiteTarget } from '@adh-sdk/data/adh-sites';
import { LiveSite } from '../live-site';

const useSiteFeed = vi.fn<(target: AdhSiteTarget | null) => AdhSiteFeed>();
const fetchSiteFileContent = vi.fn<(target: AdhSiteTarget, fileId: string, signedIn?: boolean) => Promise<Blob>>();

// The feed and the bearer read are faked; the route choice (`sitePublicFileBasePath`) is the real one.
vi.mock('@adh-sdk/data/adh-sites', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@adh-sdk/data/adh-sites')>()),
  useSiteFeed: (target: AdhSiteTarget | null) => useSiteFeed(target),
  fetchSiteFileContent: (target: AdhSiteTarget, fileId: string, signedIn?: boolean) =>
    fetchSiteFileContent(target, fileId, signedIn),
}));

vi.mock('@adh-sdk/markdown', () => ({
  MarkdownRenderer: ({ content }: { content: string }) => <div data-testid="markdown">{content}</div>,
}));

const TARGET: AdhSiteTarget = { kind: 'visitor', owner: 'mike', slug: 'run' };

const SITE: AdhSiteRecord = {
  id: 'site-1',
  slug: 'run',
  title: 'Run',
  description: null,
  templateKey: null,
  themeKey: null,
  colorMode: 'system',
  visibility: 'public',
  state: 'active',
  revision: 3,
  updatedAt: null,
  document: {
    schemaVersion: 1,
    root: ['h'],
    elements: { h: { type: 'heading', props: { text: { $data: '/headline' } } } },
  },
};

function feed(partial: Partial<AdhSiteFeed>): AdhSiteFeed {
  return {
    status: 'loading',
    site: null,
    data: {},
    logs: {},
    files: {},
    error: null,
    logsLoaded: true,
    filesLoaded: true,
    ...partial,
  };
}

describe('LiveSite', () => {
  beforeEach(() => {
    useSiteFeed.mockReset();
  });

  it('shows skeletons while loading', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'loading' }));
    const { container } = render(<LiveSite target={TARGET} />);
    expect(container.querySelectorAll('[data-slot="skeleton"]').length).toBeGreaterThan(0);
    expect(useSiteFeed).toHaveBeenCalledWith(TARGET);
  });

  it('says the site is not available when gone', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'gone' }));
    render(<LiveSite target={TARGET} />);
    expect(screen.getByText('This site is not available.')).toBeInTheDocument();
  });

  it('draws the host\'s gone slot instead of the default note', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'gone' }));
    render(<LiveSite target={TARGET} gone={<p>Ask the owner for access.</p>} />);
    expect(screen.getByText('Ask the owner for access.')).toBeInTheDocument();
    expect(screen.queryByText('This site is not available.')).not.toBeInTheDocument();
  });

  it('shows the error message on error', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'error', error: 'The hub could not be reached.' }));
    render(<LiveSite target={TARGET} />);
    expect(screen.getByRole('alert')).toHaveTextContent('The hub could not be reached.');
  });

  it('draws the site with the feed\'s data when ready', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SITE, data: { headline: 'Live headline' } }));
    const { container } = render(<LiveSite target={TARGET} />);
    expect(screen.getByText('Live headline')).toBeInTheDocument();
    expect(container.querySelector('[data-site-scope]')).not.toBeNull();
  });

  // 3.3(d): the Design topic previews its unsaved layout with the site's live data.
  it('3.3(d) draws a given document instead of the stored one, with the feed\'s data', () => {
    useSiteFeed.mockReturnValue(
      feed({ status: 'ready', site: SITE, data: { headline: 'Live headline', other: 'Other value' } }),
    );
    const draft = {
      schemaVersion: 1,
      root: ['h', 'p'],
      elements: {
        h: { type: 'heading', props: { text: { $data: '/headline' } } },
        p: { type: 'heading', props: { text: { $data: '/other' } } },
      },
    };
    const { rerender } = render(<LiveSite target={TARGET} document={draft} />);
    expect(screen.getByText('Live headline')).toBeInTheDocument();
    expect(screen.getByText('Other value')).toBeInTheDocument();
    // An edit to the draft redraws at once.
    rerender(<LiveSite target={TARGET} document={{ ...draft, root: ['p'] }} />);
    expect(screen.queryByText('Live headline')).not.toBeInTheDocument();
    expect(screen.getByText('Other value')).toBeInTheDocument();
  });

  // The page's heading is the site's: a title and subtitle with no text draw the feed site's.
  const HEADED: AdhSiteRecord = {
    ...SITE,
    slug: 'board',
    title: 'Board',
    description: 'What ships this week',
    document: {
      schemaVersion: 1,
      root: ['t', 's'],
      elements: { t: { type: 'title', props: {} }, s: { type: 'subtitle', props: {} } },
    },
  };

  it('gives the renderer the feed site, so the heading is the site title (site-renderer-078)', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: HEADED }));
    const { container } = render(<LiveSite target={TARGET} />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Board');
    expect(screen.getByText('What ships this week')).toBeInTheDocument();
    expect(container.querySelector('[data-site-placeholder]')).toBeNull();
  });

  it('draws the slug when the feed site has a blank title', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: { ...HEADED, title: '', description: null } }));
    render(<LiveSite target={TARGET} />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('board');
    expect(screen.queryByText('What ships this week')).toBeNull();
  });

  it('redraws the heading when the feed reloads a renamed site', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: HEADED }));
    const { rerender } = render(<LiveSite target={TARGET} />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Board');
    useSiteFeed.mockReturnValue(
      feed({ status: 'ready', site: { ...HEADED, title: 'Release board', revision: HEADED.revision + 1 } }),
    );
    rerender(<LiveSite target={TARGET} />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Release board');
  });

  // site-renderer-077: the unfed slot, decided only once the logs and files are in.
  const SALES: AdhSiteRecord = {
    ...SITE,
    document: {
      schemaVersion: 1,
      root: ['c'],
      elements: { c: { type: 'chart', props: { labels: { $data: '/sales/labels' }, series: { $data: '/sales/series' } } } },
    },
  };

  it('draws the unfed slot for a page that reads data when nothing is pushed (site-renderer-077)', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SALES }));
    const { container, rerender } = render(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.getByText('Nothing yet')).toBeInTheDocument();
    expect(container.querySelector('[data-site-scope]')).toBeNull();

    useSiteFeed.mockReturnValue(
      feed({ status: 'ready', site: SALES, data: { sales: { labels: ['a'], series: [{ name: 'n', values: [1] }] } } }),
    );
    rerender(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.queryByText('Nothing yet')).toBeNull();
    expect(container.querySelector('[data-site-scope]')).not.toBeNull();

    const literal: AdhSiteRecord = {
      ...SITE,
      document: { schemaVersion: 1, root: ['h'], elements: { h: { type: 'heading', props: { text: 'Hello' } } } },
    };
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: literal }));
    rerender(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.getByText('Hello')).toBeInTheDocument();
    expect(screen.queryByText('Nothing yet')).toBeNull();
  });

  it('draws a literal-carrying binding without data instead of the unfed slot (literal bindings are not waited on)', () => {
    const typed: AdhSiteRecord = {
      ...SITE,
      document: { schemaVersion: 1, root: ['h'], elements: { h: { type: 'heading', props: { text: { $data: '/k', $literal: 'Hi' } } } } },
    };
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: typed, data: {} }));
    render(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.getByText('Hi')).toBeInTheDocument();
    expect(screen.queryByText('Nothing yet')).toBeNull();
  });

  it('counts a push to a key bound only beside a $literal as pushed, while another part still waits (site-renderer-099)', () => {
    const mixed: AdhSiteRecord = {
      ...SITE,
      document: {
        schemaVersion: 1,
        root: ['h', 's'],
        elements: {
          h: { type: 'heading', props: { text: { $data: '/title', $literal: 'Hi' } } },
          s: { type: 'stat-tile', props: { label: 'Sales', value: { $data: '/sales' } } },
        },
      },
    };
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: mixed, data: {} }));
    const { container, rerender } = render(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.getByText('Nothing yet')).toBeInTheDocument();

    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: mixed, data: { title: 'Pushed title' } }));
    rerender(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.queryByText('Nothing yet')).toBeNull();
    expect(container.querySelector('[data-site-scope]')).not.toBeNull();
    expect(screen.getByText('Pushed title')).toBeInTheDocument();
  });

  // A page that binds `sales` and shows the `build` log stream.
  const SALES_AND_BUILD: AdhSiteRecord = {
    ...SITE,
    document: {
      schemaVersion: 1,
      root: ['c', 'l'],
      elements: {
        c: { type: 'chart', props: { labels: { $data: '/sales/labels' }, series: { $data: '/sales/series' } } },
        l: { type: 'log-stream', props: { stream: 'build' } },
      },
    },
  };

  it('keeps the skeleton, not the unfed slot, until the logs are in for a page that shows a log stream', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SALES_AND_BUILD, logsLoaded: false }));
    const { container, rerender } = render(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.queryByText('Nothing yet')).toBeNull();
    expect(container.querySelector('[aria-busy="true"]')).not.toBeNull();
    // A page that shows no log stream does not wait on the logs, and no page waits on the files.
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SALES, logsLoaded: false, filesLoaded: false }));
    rerender(<LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />);
    expect(screen.getByText('Nothing yet')).toBeInTheDocument();
  });

  it('counts only what the page reads as pushed: its keys and its log streams, never a file (site-renderer-083)', () => {
    const line = { seq: 1, kind: 'info', text: 'go', at: null } as AdhSiteFeed['logs'][string][number];
    const view = () => <LiveSite target={TARGET} unfed={<p>Nothing yet</p>} />;
    // A key the page never binds, a line on another stream, and a file feed none of its parts.
    useSiteFeed.mockReturnValue(
      feed({
        status: 'ready',
        site: SALES_AND_BUILD,
        data: { other: 1 },
        logs: { main: [line], build: [] },
        files: { 'a.png': { id: 'file_a', contentType: 'image/png', sizeBytes: 1 } },
      }),
    );
    const { rerender } = render(view());
    expect(screen.getByText('Nothing yet')).toBeInTheDocument();
    // A line on the stream it shows does.
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SALES_AND_BUILD, logs: { build: [line] } }));
    rerender(view());
    expect(screen.queryByText('Nothing yet')).toBeNull();
    // So does a key it binds, even one whose value is null.
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SALES_AND_BUILD, data: { sales: null } }));
    rerender(view());
    expect(screen.queryByText('Nothing yet')).toBeNull();
  });

  it('passes its renderEmptyPart to the renderer (site-renderer-078)', () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: SALES, data: { other: 1 } }));
    render(<LiveSite target={TARGET} renderEmptyPart={(part) => <p>{part.name} empty</p>} />);
    expect(screen.getByText('Chart empty')).toBeInTheDocument();
  });

  it('draws the noPage slot for a page with nothing to draw', () => {
    const empty: AdhSiteRecord = { ...SITE, document: { schemaVersion: 1, root: [], elements: {} } };
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: empty }));
    const { rerender } = render(<LiveSite target={TARGET} />);
    expect(screen.getByText('This site has no page yet.')).toBeInTheDocument();
    rerender(<LiveSite target={TARGET} noPage={<p>Add a layout</p>} />);
    expect(screen.getByText('Add a layout')).toBeInTheDocument();
    expect(screen.queryByText('This site has no page yet.')).toBeNull();
  });
});

describe('LiveSite — site files', () => {
  const API = 'https://api.example';
  const shot: AdhSiteFeedFile = { id: 'file_shot', contentType: 'image/png', sizeBytes: 4 };
  const brief: AdhSiteFeedFile = { id: 'file_brief', contentType: 'application/pdf', sizeBytes: 9 };
  const FILES = { '/files/shot.png': shot, '/files/brief.pdf': brief };
  const PAGE = {
    schemaVersion: 1,
    root: ['img', 'link'],
    elements: {
      img: { type: 'image', props: { src: '/files/shot.png', alt: 'Shot' } },
      link: { type: 'file-link', props: { file: '/files/brief.pdf' } },
    },
  };
  const PUBLIC: AdhSiteRecord = {
    ...SITE,
    document: PAGE,
    address: { ecosystem: 'acme', site: 'run-site', path: '/acme/sites/run-site' },
  };
  const createObjectURL = vi.fn<(blob: Blob) => string>();
  const revokeObjectURL = vi.fn<(url: string) => void>();
  const original = { createObjectURL: URL.createObjectURL, revokeObjectURL: URL.revokeObjectURL };

  beforeEach(() => {
    useSiteFeed.mockReset();
    fetchSiteFileContent.mockReset();
    createObjectURL.mockReset();
    revokeObjectURL.mockReset();
    configureApiBase(API);
    URL.createObjectURL = createObjectURL;
    URL.revokeObjectURL = revokeObjectURL;
  });

  afterEach(() => {
    configureApiBase(null);
    URL.createObjectURL = original.createObjectURL;
    URL.revokeObjectURL = original.revokeObjectURL;
  });

  it.each<[string, AdhSiteTarget]>([
    ['an anonymous visitor', { kind: 'visitor', owner: 'mike', slug: 'run' }],
    ['a signed-in visitor', { kind: 'visitor', owner: 'mike', slug: 'run' }],
    ['the manager', { kind: 'manager', ecosystemId: 'eco_1', slug: 'run' }],
  ])("draws a public, active site's files from the public route's content addresses for %s (7.2.4)", (who, target) => {
    if (who === 'a signed-in visitor') localStorage.setItem('auth_tokens', JSON.stringify({ accessToken: 'tok' }));
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: PUBLIC, files: FILES }));

    const { container, unmount } = render(<LiveSite target={target} />);

    const base = `${API}/public/sites/acme/run-site`;
    expect(container.querySelector('img')).toHaveAttribute('src', `${base}/files/file_shot/content`);
    expect(screen.getByText('Download').closest('a')).toHaveAttribute('href', `${base}/files/file_brief/content`);
    expect(fetchSiteFileContent).not.toHaveBeenCalled();
    unmount();
    localStorage.clear();
  });

  it("falls back to the visitor target's owner and slug when the public site has no address (7.2.4)", () => {
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: { ...PUBLIC, address: null }, files: FILES }));
    const { container, unmount } = render(<LiveSite target={TARGET} />);
    expect(container.querySelector('img')).toHaveAttribute(
      'src',
      `${API}/public/sites/mike/run/files/file_shot/content`,
    );
    unmount();
  });

  it("fetches a hub-visible site's images through the reader's route and draws blob URLs, revoked on unmount (7.2.5)", async () => {
    const hubSite: AdhSiteRecord = { ...PUBLIC, visibility: 'hub' };
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: hubSite, files: FILES }));
    fetchSiteFileContent.mockResolvedValue(new Blob(['png!'], { type: 'image/png' }));
    createObjectURL.mockReturnValue('blob:hub/shot');

    const { container, unmount } = render(<LiveSite target={TARGET} />);

    await waitFor(() => expect(container.querySelector('img')).toHaveAttribute('src', 'blob:hub/shot'));
    // Only the image the page shows is fetched as it loads; the file link waits for a click.
    expect(fetchSiteFileContent).toHaveBeenCalledTimes(1);
    expect(fetchSiteFileContent.mock.calls[0]!.slice(0, 2)).toEqual([TARGET, 'file_shot']);
    expect(container.querySelector('a[href]')).toBeNull();

    unmount();
    expect(revokeObjectURL).toHaveBeenCalledWith('blob:hub/shot');
  });

  it('fetches an inactive public site\'s file link on the click, then saves it (7.2.5)', async () => {
    const inactive: AdhSiteRecord = { ...PUBLIC, state: 'inactive' };
    const manager: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'run' };
    useSiteFeed.mockReturnValue(feed({ status: 'ready', site: inactive, files: FILES }));
    fetchSiteFileContent.mockResolvedValue(new Blob(['bytes'], { type: 'application/pdf' }));
    createObjectURL.mockImplementation((blob) => `blob:hub/${blob.size}`);
    const clicked: string[] = [];
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(function (this: HTMLAnchorElement) {
        clicked.push(`${this.download} ${this.href}`);
      });

    const { unmount } = render(<LiveSite target={manager} />);
    await waitFor(() => expect(fetchSiteFileContent).toHaveBeenCalledTimes(1)); // the image
    fireEvent.click(screen.getByRole('button', { name: 'Download' }));

    await waitFor(() => expect(clicked).toEqual(['brief.pdf blob:hub/5']));
    expect(fetchSiteFileContent.mock.calls.map((c) => c[1])).toEqual(['file_shot', 'file_brief']);
    unmount();
    expect(revokeObjectURL).toHaveBeenCalledWith('blob:hub/5');
    click.mockRestore();
  });

  // A name with a narrow no-break space, `?`, `#`, `%`, `&`, an accent and an emoji.
  const ODD_NAME = 'Q&A #2 100%? résumé 🎉 3.49.36\u202fPM.pdf';
  const ODD: AdhSiteFeedFile = { id: 'file_odd', contentType: 'application/pdf', sizeBytes: 1536 };
  const LIST_PAGE = {
    schemaVersion: 1,
    root: ['list'],
    elements: { list: { type: 'file-list', props: { files: [`/files/${ODD_NAME}`, '/files/brief.pdf'] } } },
  };

  it("4.2.9 a file list shows each file's size from the feed", () => {
    useSiteFeed.mockReturnValue(
      feed({ status: 'ready', site: { ...PUBLIC, document: LIST_PAGE }, files: { ...FILES, [`/files/${ODD_NAME}`]: ODD } }),
    );
    const { unmount } = render(<LiveSite target={TARGET} />);
    expect(screen.getByText('1.5 KB')).toBeInTheDocument();
    expect(screen.getByText('9 B')).toBeInTheDocument();
    unmount();
  });

  it('4.1.12 a file list on a site whose bytes need the bearer saves the download under the original name', async () => {
    const inactive: AdhSiteRecord = { ...PUBLIC, state: 'inactive', document: LIST_PAGE };
    const manager: AdhSiteTarget = { kind: 'manager', ecosystemId: 'eco_1', slug: 'run' };
    useSiteFeed.mockReturnValue(
      feed({ status: 'ready', site: inactive, files: { ...FILES, [`/files/${ODD_NAME}`]: ODD } }),
    );
    fetchSiteFileContent.mockResolvedValue(new Blob(['bytes'], { type: 'application/pdf' }));
    createObjectURL.mockImplementation((blob) => `blob:hub/${blob.size}`);
    const saved: string[] = [];
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(function (this: HTMLAnchorElement) {
        saved.push(this.download);
      });

    const { container, unmount } = render(<LiveSite target={manager} />);
    const odd = Array.from(container.querySelectorAll('li button')).find((b) => b.textContent === ODD_NAME)!;
    fireEvent.click(odd);

    await waitFor(() => expect(saved).toEqual([ODD_NAME]));
    expect(fetchSiteFileContent.mock.calls.map((c) => c[1])).toEqual(['file_odd']);
    unmount();
    click.mockRestore();
  });
});
