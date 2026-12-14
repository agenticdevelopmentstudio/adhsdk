/**
 * The media group: image, file-link, link-list and file-list. Every file goes through
 * `resolveFileRef` and every link through `siteSafeHref`, whether the value was written in the
 * document or bound.
 */
import { ArrowDown, FileText } from 'lucide-react';
import { LinkList, type LinkItem } from '@adh-sdk/ui/blocks/link-list';
import { buttonVariants } from '@adh-sdk/ui/components/button';
import { ImageFigure } from '@adh-sdk/ui/components/image-figure';
import { SectionLabel } from '@adh-sdk/ui/components/section-label';
import { formatBytes } from '@adh-sdk/ui/lib/quantities';
import { cn } from '@adh-sdk/ui/lib/utils';
import { SITE_FILE_PATH_PREFIX, isSiteFilePath, siteFileName } from '../catalog/safety';
import { resolveFileRef, siteSafeHref } from '../sinks';
import {
  linkValue,
  optionalString,
  requireArray,
  requireString,
  requireStringArray,
  type ElementAdapter,
} from './types';

// A refused or unknown file has no URL, nor has a site file whose bytes are not loaded yet:
// ImageFigure then draws its "image unavailable" box.
const image: ElementAdapter = (props, ctx) => {
  const source = resolveFileRef(requireString(props, 'src'), ctx.fileIds, ctx.fileBase, ctx.fileUrls);
  return (
    <ImageFigure
      src={source.url}
      alt={requireString(props, 'alt')}
      caption={optionalString(props, 'caption')}
    />
  );
};

/**
 * The name a file reference shows and downloads under. A site file path's name is its last
 * segment after `/files/`, whole: a site file's name may hold `?`, `#`, `%` and `&`, and it is
 * never part of a URL. Only an `https:` URL has its query and fragment cut before its last path
 * segment is taken.
 */
function fileName(ref: string): string {
  if (ref.startsWith(SITE_FILE_PATH_PREFIX)) return siteFileName(ref) || ref;
  const path = ref.split(/[?#]/, 1)[0] ?? ref;
  const last = path.split('/').filter(Boolean).pop();
  return last ?? ref;
}

const fileLink: ElementAdapter = (props, ctx) => {
  const file = requireString(props, 'file');
  const label = optionalString(props, 'label') ?? fileName(file);
  const detail = optionalString(props, 'detail');
  const resolved = resolveFileRef(file, ctx.fileIds, ctx.fileBase, ctx.fileUrls);
  // A site file the host opens itself (its bytes need the bearer): Download asks the host, which
  // fetches the file when it is clicked. Otherwise it is a plain link to the URL.
  const { fileId } = resolved;
  const open = fileId !== undefined && ctx.onFileOpen ? ctx.onFileOpen : null;
  const available = resolved.url !== undefined || open !== null;
  const buttonClass = cn(buttonVariants({ variant: 'outline', size: 'xs' }), 'shrink-0');
  return (
    <div className="flex items-center gap-3 rounded-lg border border-apt-border px-3 py-2 text-sm">
      <span className="inline-flex size-[38px] shrink-0 items-center justify-center rounded-md border border-apt-border bg-apt-surface-2 text-apt-text-muted">
        <FileText aria-hidden className="size-4" />
      </span>
      <span className="flex min-w-0 flex-1 flex-col">
        <span className="truncate text-apt-text">{label}</span>
        {detail ? <span className="text-xs text-apt-text-dim">{detail}</span> : null}
        {available ? null : (
          <span className="text-xs text-apt-text-dim">
            {resolved.refused ? 'This file link is not allowed.' : 'This file is not available.'}
          </span>
        )}
      </span>
      {open !== null && fileId !== undefined ? (
        <button type="button" onClick={() => open(fileId)} className={buttonClass}>
          <ArrowDown aria-hidden />
          Download
        </button>
      ) : resolved.url ? (
        <a href={resolved.url} download={fileName(file)} target="_blank" rel="noopener noreferrer" className={buttonClass}>
          <ArrowDown aria-hidden />
          Download
        </a>
      ) : null}
    </div>
  );
};

// A refused link keeps its label as plain text: LinkList draws a row with no href as a span.
const linkList: ElementAdapter = (props) => {
  const links = requireArray(props, 'links').map((value, i) => linkValue(value, `links[${i}]`));
  const heading = optionalString(props, 'title');
  const items: LinkItem[] = links.map((link) => ({
    title: link.label,
    href: siteSafeHref(link.url),
    description: link.note,
    kind: 'url',
  }));
  return (
    <div className="flex flex-col gap-2">
      {heading ? <SectionLabel>{heading}</SectionLabel> : null}
      <LinkList links={items} emptyLabel="No links." />
    </div>
  );
};

/**
 * A list of the site's files, each a link showing its name and size that downloads it: through the
 * host's `onFileOpen` when it gives one (the host fetches the bytes), else an anchor whose
 * `download` is the file's name. A path the site holds no file for, one the file rule refuses, or
 * one with no way to reach its bytes is left out rather than drawn as a broken link; with nothing
 * left to show the element draws nothing. An empty `files` never reaches here: the renderer treats
 * it as an empty part (`noFiles`).
 */
const fileList: ElementAdapter = (props, ctx) => {
  const files = requireStringArray(props, 'files');
  const heading = optionalString(props, 'title');
  const items: LinkItem[] = [];
  for (const file of files) {
    if (!isSiteFilePath(file)) continue;
    const resolved = resolveFileRef(file, ctx.fileIds, ctx.fileBase, ctx.fileUrls);
    const { fileId } = resolved;
    if (fileId === undefined) continue;
    const name = fileName(file);
    const size = Object.hasOwn(ctx.fileSizes, fileId) ? ctx.fileSizes[fileId] : undefined;
    const description = size === undefined ? undefined : formatBytes(size);
    const open = ctx.onFileOpen;
    if (open) {
      items.push({ title: name, kind: 'file', description, onOpen: () => open(fileId) });
    } else if (resolved.url !== undefined) {
      items.push({ title: name, kind: 'file', description, href: resolved.url, download: name });
    }
  }
  if (items.length === 0) return null;
  return (
    <div className="flex flex-col gap-2">
      {heading ? <SectionLabel>{heading}</SectionLabel> : null}
      <LinkList links={items} />
    </div>
  );
};

/** The media group's adapters, by element type. */
export const MEDIA_ADAPTERS: Readonly<Record<string, ElementAdapter>> = {
  image,
  'file-link': fileLink,
  'link-list': linkList,
  'file-list': fileList,
};
