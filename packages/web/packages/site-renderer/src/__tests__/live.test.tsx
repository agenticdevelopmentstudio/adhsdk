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
  return { status: 'loading', site: null, data: {}, logs: {}, files: {}, error: null, ...partial };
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
});
