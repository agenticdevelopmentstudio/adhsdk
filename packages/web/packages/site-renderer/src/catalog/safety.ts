/**
 * Synced from adhbackend `src/adh/src/lib/sites/document/safety.ts` at `origin/contract-adh-sites-ux-fixes-phase-8-of-8`, last changed in e4174a93843c2741e6980a2b8e1ff41195d3e4ae.
 * Written by `tools/sync_site_catalog.py`; never edit it by hand. Re-run the tool to update.
 */
/**
 * The link and markdown rules of a site document (phase 3 design, "The link and markdown rules").
 *
 * Pure and zod-free: `props.ts` wraps these as prop refinements, and phase 7's renderer applies the
 * same functions to bound values, so a literal and a pushed value meet one rule.
 *
 * - The link rule is an allowlist: `https:`, `http:` and `mailto:`, or a `/path` (not `//`), a
 *   `#fragment` or a `?query`, holding no `\`. Everything else, `javascript:` and `data:` among it, is refused.
 * - A file reference is an `https:` URL or a site file path, `/files/<name>`. A name may hold any
 *   printable character a file name can (spaces, `?`, `#`, `%`, `&`, accents, emoji, a leading dot);
 *   it may not hold a control character, a bidirectional control or `\`, nor step outside `/files/`.
 * - A markdown prop holds no HTML tag or comment, and every link destination in it passes the link
 *   rule. Fenced code blocks and inline code spans are skipped.
 */

/** The schemes the link rule allows, lower case. */
export const SITE_LINK_SCHEMES = ['https', 'http', 'mailto'] as const;
export type SiteLinkScheme = (typeof SITE_LINK_SCHEMES)[number];

/** The prefix of a site file path, as the mockup writes it (`/files/run-diagram.png`). */
export const SITE_FILE_PATH_PREFIX = '/files/';

/** The fault codes `markdownFaults` reports; the validator uses them as its own codes. */
export type SiteMarkdownFaultCode = 'raw_html' | 'unsafe_url';
export interface SiteMarkdownFault {
  code: SiteMarkdownFaultCode;
  /** The UTF-16 offset in the markdown where the fault starts. */
  offset: number;
}

/** ASCII control characters (with DEL) and every whitespace character, which browsers ignore in a URL. */
// eslint-disable-next-line no-control-regex -- matching control characters is the point
const IGNORED_IN_URL_RE = /[\u0000-\u001f\u007f\s]/g;
const SCHEME_RE = /^([a-z][a-z0-9+.-]*):/i;
/** The most characters (Unicode code points) a site file's name (the part after `/files/`) may hold. */
export const SITE_FILE_NAME_MAX_LENGTH = 256;
/** The site file path rule, in words: the message of a refused path. */
export const SITE_FILE_PATH_RULE_MESSAGE =
  `a site file path is /files/<name>: a name of 1 to ${SITE_FILE_NAME_MAX_LENGTH} characters ` +
  'with no control character, bidirectional control or backslash, no encoded / or \\ ' +
  '(%2f, %5c), and no empty, . or .. segment';
/**
 * What a site file name may never hold: a control character (C0, DEL and C1), a bidirectional
 * control (every Unicode Bidi_Control character: the marks U+061C, U+200E and U+200F, and the
 * embedding, override and isolate controls U+202A to U+202E and U+2066 to U+2069, which can make
 * `invoice\u202efdp.exe` read as `invoiceexe.pdf`), or a backslash.
 */
// eslint-disable-next-line no-control-regex -- matching control characters is the point
const SITE_FILE_NAME_FORBIDDEN_RE =
  /[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069\\]/;
/** An `https://` URL with a host, holding no control character or whitespace anywhere. */
// eslint-disable-next-line no-control-regex -- matching control characters is the point
const HTTPS_URL_RE = /^https:\/\/[^/?#\u0000-\u001f\u007f\s][^\u0000-\u001f\u007f\s]*$/i;

/**
 * The link rule. Control characters and whitespace are stripped first, so `java\tscript:` and
 * ` javascript:` are judged as the browser would read them.
 */
export function isSafeLink(value: string): boolean {
  const v = value.replace(IGNORED_IN_URL_RE, '');
  if (v === '') return false;
  const scheme = SCHEME_RE.exec(v);
  if (scheme) {
    return (SITE_LINK_SCHEMES as readonly string[]).includes(scheme[1]!.toLowerCase());
  }
  // Browsers read `\` as `/` in a relative URL, so `/\evil.example` is protocol-relative.
  if (v.includes('\\')) return false;
  if (v.startsWith('/')) return !v.startsWith('//');
  return v.startsWith('#') || v.startsWith('?');
}

/**
 * A site file path: `/files/<name>`, the name 1 to {@link SITE_FILE_NAME_MAX_LENGTH} characters
 * (Unicode code points: a single-code-point emoji such as 😀 counts once, while a flag or a
 * joined family emoji counts once for each code point it is made of). The name may hold any whitespace (the narrow no-break
 * space macOS puts in a screenshot's name among it), `?`, `#`, `%`, `&`, accented letters, emoji
 * and a leading dot: it is stored as the file's name and never becomes part of a URL (files are
 * served by id) or a storage key. It may not hold a control character (C0, DEL, C1), a
 * bidirectional control or `\`, and no segment may be empty, `.` or `..`. Browsers read `%2e` as
 * `.`, so it is decoded before the segments are checked; an encoded `/` or `\` (`%2f`, `%5c`) is
 * refused outright. Every name the earlier, narrower rule accepted still passes.
 */
export function isSiteFilePath(value: string): boolean {
  if (!value.startsWith(SITE_FILE_PATH_PREFIX)) return false;
  const raw = value.slice(SITE_FILE_PATH_PREFIX.length);
  const length = [...raw].length;
  if (length < 1 || length > SITE_FILE_NAME_MAX_LENGTH) return false;
  if (SITE_FILE_NAME_FORBIDDEN_RE.test(raw)) return false;
  if (/%(?:2f|5c)/i.test(raw)) return false;
  const name = raw.replace(/%2e/gi, '.');
  return name.split('/').every((segment) => segment !== '' && segment !== '.' && segment !== '..');
}

/** The file's name as people see it: the last segment of a site file path. */
export function siteFileName(path: string): string {
  const rest = path.startsWith(SITE_FILE_PATH_PREFIX)
    ? path.slice(SITE_FILE_PATH_PREFIX.length)
    : path;
  return rest.slice(rest.lastIndexOf('/') + 1);
}

/** A file reference: an `https:` URL or a site file path. */
export function isSafeFileRef(value: string): boolean {
  return isSiteFilePath(value) || HTTPS_URL_RE.test(value);
}

/**
 * Every fault in a markdown text, in order of offset. Code is skipped; a `<` followed by a letter,
 * `/`, `!` or `?` is `raw_html` unless it opens an autolink; each destination of `[..](url)`,
 * `![..](url)`, `[ref]: url` and `<scheme:...>` must pass the link rule or is `unsafe_url`.
 */
export function markdownFaults(text: string): SiteMarkdownFault[] {
  const masked = maskCode(text);
  const faults: SiteMarkdownFault[] = [];
  /** Spans (start inclusive, end exclusive) already read as a link, so their `<` is not a tag. */
  const consumed: Array<[number, number]> = [];
  /** Where an angle destination (`[..](<url>)`, `[ref]: <url>`) starts: judged once, there. */
  const judged = new Set<number>();

  // Inline links and images: `](` then the destination.
  for (let i = masked.indexOf(']('); i !== -1; i = masked.indexOf('](', i + 2)) {
    const start = skipLinkSpace(masked, i + 2);
    const dest = readDestination(masked, start);
    if (dest === null) continue;
    if (dest.consumable) consumed.push([start, dest.end]);
    if (masked[start] === '<') judged.add(start);
    if (dest.url !== '' && !isSafeLink(dest.url))
      faults.push({ code: 'unsafe_url', offset: start });
  }

  // Reference definitions: `[ref]: url` at the start of a line, after any indentation, blockquote
  // markers and list markers (a definition inside `> ` or `- ` is still a definition).
  const definitionRe = /^[ \t]*(?:(?:>|[-+*]|\d{1,9}[.)])[ \t]*)*\[[^\]\n]+\]:/gm;
  for (let m = definitionRe.exec(masked); m; m = definitionRe.exec(masked)) {
    const start = skipLinkSpace(masked, m.index + m[0].length);
    const dest = readDestination(masked, start);
    if (dest === null) continue;
    if (dest.consumable) consumed.push([start, dest.end]);
    if (masked[start] === '<') judged.add(start);
    if (dest.url !== '' && !isSafeLink(dest.url))
      faults.push({ code: 'unsafe_url', offset: start });
  }

  // Autolinks: `<scheme:...>` must pass the link rule; `<name@host>` renders as a mailto link.
  const autolinkRe = /<([a-z][a-z0-9+.-]{1,31}:[^\s<>]*)>/gi;
  for (let m = autolinkRe.exec(masked); m; m = autolinkRe.exec(masked)) {
    if (escaped(masked, m.index) || judged.has(m.index)) continue;
    consumed.push([m.index, m.index + m[0].length]);
    if (!isSafeLink(m[1]!)) faults.push({ code: 'unsafe_url', offset: m.index });
  }
  const emailRe =
    /<[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*>/gi;
  for (let m = emailRe.exec(masked); m; m = emailRe.exec(masked)) {
    if (!escaped(masked, m.index)) consumed.push([m.index, m.index + m[0].length]);
  }

  // Raw HTML: `<` followed by a letter, `/`, `!` or `?` (a processing instruction), outside code,
  // escapes and the links above.
  // The spans are sorted by start and walked with one advancing pointer, so the pass is linear.
  const spans = consumed.filter(([s, e]) => e > s).sort((a, b) => a[0] - b[0]);
  let p = 0;
  for (let i = 0; i < masked.length; i++) {
    const c = masked[i];
    if (c === '\\') {
      i++;
      continue;
    }
    if (c !== '<') continue;
    const next = masked[i + 1];
    if (next === undefined || !/[A-Za-z/!?]/.test(next)) continue;
    // Spans ending at or before `i` can hold no later `<` either. The first span left ending after
    // `i` holds `i` exactly when it starts at or before it; any later span starts later still.
    while (p < spans.length && spans[p]![1] <= i) p++;
    if (p < spans.length && spans[p]![0] <= i) continue;
    faults.push({ code: 'raw_html', offset: i });
  }

  return faults.sort((a, b) => a.offset - b.offset);
}

/** Whether the character at `index` is backslash-escaped (an odd run of backslashes before it). */
function escaped(text: string, index: number): boolean {
  let n = 0;
  for (let i = index - 1; i >= 0 && text[i] === '\\'; i--) n++;
  return n % 2 === 1;
}

/**
 * The offset of a link destination that may start at `from`: CommonMark allows spaces, tabs and at
 * most one line ending (then more spaces and tabs) after `](` or `[ref]:`.
 */
function skipLinkSpace(text: string, from: number): number {
  let i = from;
  const blanks = () => {
    while (i < text.length && (text[i] === ' ' || text[i] === '\t')) i++;
  };
  blanks();
  if (text[i] === '\r' && text[i + 1] === '\n') i += 2;
  else if (text[i] === '\n' || text[i] === '\r') i++;
  else return i;
  blanks();
  return i;
}

/**
 * Text between `<` and `>` that CommonMark could read as an HTML tag, comment, declaration or
 * processing instruction: a tag name then whitespace, `/` or the end; `/name`; or `!` / `?`.
 */
const TAG_LIKE_RE = /^(?:[A-Za-z][A-Za-z0-9-]*(?:[\s/][\s\S]*)?|\/[A-Za-z][A-Za-z0-9-]*\s*|[!?][\s\S]*)$/;

/**
 * A link destination starting at `start`: `<...>` is unwrapped, otherwise it runs up to the first
 * whitespace or `)`. Null when a `<` destination is never closed on its line (or holds a `<`).
 *
 * `consumable` says whether the span may hide its `<` from the raw-HTML check. The scanner does
 * not prove that `](` or `[ref]:` begins a real link, and when it does not, CommonMark reads a
 * `<...>` there as raw HTML; so a `<...>` whose content could be a tag is never consumable, and
 * its `<` is judged as HTML. That refuses the rare real link written `[a](<b c>)`, which is the
 * safe direction.
 */
function readDestination(
  text: string,
  start: number,
): { url: string; end: number; consumable: boolean } | null {
  // Each scan stops at the next `<` (angle) or `](` (bare), so the scans that start at successive
  // `](` never overlap and the whole pass stays linear. Cutting a bare destination at `](` cannot
  // make an unsafe one look safe: the rule is decided by its start, and the `](` after the cut is
  // read as a destination of its own.
  if (text[start] === '<') {
    let close = start + 1;
    while (close < text.length && text[close] !== '<' && text[close] !== '>' && text[close] !== '\n')
      close++;
    if (text[close] !== '>') return null;
    const url = text.slice(start + 1, close);
    return { url, end: close + 1, consumable: !TAG_LIKE_RE.test(url) };
  }
  let end = start;
  while (end < text.length && !/[\s)]/.test(text[end]!) && !(text[end] === ']' && text[end + 1] === '('))
    end++;
  return { url: text.slice(start, end), end, consumable: true };
}

/**
 * The text with fenced code blocks and inline code spans replaced by spaces (newlines kept), so
 * offsets into it are offsets into the original.
 */
function maskCode(text: string): string {
  const chars = text.split('');
  const blank = (from: number, to: number) => {
    for (let i = from; i < to; i++) if (chars[i] !== '\n') chars[i] = ' ';
  };

  // Fenced blocks: a line of three or more backticks or tildes (up to three spaces of indent),
  // closed by a line of the same character at least as long, or by the end of the text.
  const lines = text.split('\n');
  let offset = 0;
  let fence: { char: string; length: number; from: number } | null = null;
  for (const line of lines) {
    const lineEnd = offset + line.length;
    const m = /^ {0,3}(`{3,}|~{3,})/.exec(line);
    if (fence) {
      if (m && m[1]![0] === fence.char && m[1]!.length >= fence.length && line.trim() === m[1]) {
        blank(fence.from, lineEnd);
        fence = null;
      }
    } else if (m && !(m[1]![0] === '`' && line.slice(m[0].length).includes('`'))) {
      fence = { char: m[1]![0]!, length: m[1]!.length, from: offset };
    }
    offset = lineEnd + 1;
  }
  if (fence) blank(fence.from, text.length);

  // Inline code spans: a run of n backticks closed by the next run of exactly n.
  const rest = chars.join('');
  for (let i = 0; i < rest.length; i++) {
    if (rest[i] === '\\') {
      i++;
      continue;
    }
    if (rest[i] !== '`') continue;
    let n = 1;
    while (rest[i + n] === '`') n++;
    let close = -1;
    for (let j = i + n; j < rest.length; j++) {
      if (rest[j] !== '`') continue;
      let k = 1;
      while (rest[j + k] === '`') k++;
      if (k === n) {
        close = j;
        break;
      }
      j += k - 1;
    }
    if (close === -1) {
      i += n - 1;
      continue;
    }
    blank(i, close + n);
    i = close + n - 1;
  }

  return chars.join('');
}
