import { render, screen } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { AdhSiteFeed, AdhSiteRecord, AdhSiteTarget } from '@adh-sdk/data/adh-sites';
import { LiveSite } from '../live-site';

const useSiteFeed = vi.fn<(target: AdhSiteTarget | null) => AdhSiteFeed>();

vi.mock('@adh-sdk/data/adh-sites', () => ({
  useSiteFeed: (target: AdhSiteTarget | null) => useSiteFeed(target),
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
        files: { 'a.png': 'https://x/a.png' },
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
