// The commands that push each part of a site's page with the adh CLI (adh-tools
// `tools/adh/scripts/sites/commands.py`): the waiting states, the Data topic's Copy push command
// and the wizard's Done step all read them. Each carries `-E <ecosystem>`, which the CLI requires
// unless `$ADH_ECOSYSTEM` is set.
//
// The commands come from the new site alone: its ecosystem, its slug and its document. The value
// they write is a placeholder shaped by the catalog's schema for the bound prop, never a
// template's `sampleData`: that is the gallery preview's demo content, the new site has no data
// yet, and a sample's text in the command reads as someone else's page.

import {
  SITE_FILE_PATH_PREFIX,
  SITE_FILE_PROPS,
  catalogElement,
  isBinding,
  siteDataKeyOf,
  siteLogStreamOf,
  type SiteDocument,
} from '@adh-sdk/site-renderer';
import { siteElementRows } from './site-document-edit';

/** A word a POSIX shell takes as is: no quoting needed. */
const PLAIN_WORD = /^[A-Za-z0-9_./:@%+=-]+$/;

/** The placeholder the data command shows when the document binds nothing. */
const KEY_PLACEHOLDER = '<key>';

/** The text a string placeholder holds. */
const TEXT_PLACEHOLDER = '<text>';

/** The Markdown a markdown key's heredoc holds: several lines, so it reads as Markdown. */
const MARKDOWN_PLACEHOLDER = ['# <heading>', '', '<your Markdown>'];

/** The heredoc's end word. Quoted where it opens, so the shell expands nothing inside it. */
const HEREDOC_END = 'EOF';

/** A value in single quotes for a POSIX shell, each `'` closed, escaped and reopened. */
function singleQuoted(value: string): string {
  return `'${value.replace(/'/g, `'\\''`)}'`;
}

/** A word as a shell reads it: as is when plain, else single-quoted. */
function shellWord(value: string): string {
  return PLAIN_WORD.test(value) ? value : singleQuoted(value);
}

/** A JSON pointer's tokens, each unescaped (`~1` is `/`, `~0` is `~`). */
function pointerTokens(pointer: string): string[] {
  return pointer
    .slice(1)
    .split('/')
    .map((token) => token.replace(/~1/g, '/').replace(/~0/g, '~'));
}

/** A binding that names a key: its element, its element type, its prop and its pointer's tokens. */
interface KeyBinding {
  elementId: string;
  elementType: string;
  prop: string;
  tokens: string[];
}

/**
 * Every binding that names a key, grouped by key in page order: each key holds every binding
 * under it, in page order. A part's command writes the whole value at its key, so it has to carry
 * a placeholder for each of them. A pointer that names no key (`""` binds the whole data; an
 * empty first segment) is passed over: the renderer's `siteDataKeyOf` decides, as it does for
 * whether the page reads data at all.
 */
function bindingsByKey(document: SiteDocument): Map<string, KeyBinding[]> {
  const keys = new Map<string, KeyBinding[]>();
  for (const row of siteElementRows(document)) {
    const element = document.elements[row.id];
    if (!element) continue;
    for (const [prop, value] of Object.entries(element.props ?? {})) {
      if (!isBinding(value)) continue;
      const key = siteDataKeyOf(value.$data);
      if (key === null) continue;
      const tokens = pointerTokens(value.$data);
      const found = keys.get(key) ?? [];
      found.push({ elementId: row.id, elementType: element.type, prop, tokens });
      keys.set(key, found);
    }
  }
  return keys;
}

/** The member name an object placeholder shows when its schema names none (a free-form map). */
const MEMBER_PLACEHOLDER = '<key>';

/** The most items an array placeholder shows, however many its schema's `minItems` asks for. */
const MAX_PLACEHOLDER_ITEMS = 5;

/** How deep a schema is followed before the placeholder falls back to text. */
const MAX_SCHEMA_DEPTH = 8;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * A placeholder that shows the shape a schema asks for, so the command names what to fill in:
 * the first branch of a choice, the first value of an enum, an object's required members, one
 * item of an array whose items are described, and one `<key>` member of a free-form map.
 */
function placeholderOf(schema: unknown, depth = 0): unknown {
  if (!isRecord(schema) || depth > MAX_SCHEMA_DEPTH) return TEXT_PLACEHOLDER;
  const branches = schema.anyOf ?? schema.oneOf;
  if (Array.isArray(branches) && branches.length > 0) return placeholderOf(branches[0], depth + 1);
  if (Array.isArray(schema.enum) && schema.enum.length > 0) return schema.enum[0];
  const type = Array.isArray(schema.type) ? schema.type[0] : schema.type;
  switch (type) {
    case 'number':
    case 'integer':
      return 0;
    case 'boolean':
      return false;
    case 'null':
      return null;
    case 'array': {
      if (schema.items === undefined) return [];
      const least = typeof schema.minItems === 'number' ? schema.minItems : 1;
      const count = Math.min(Math.max(least, 1), MAX_PLACEHOLDER_ITEMS);
      return Array.from({ length: count }, () => placeholderOf(schema.items, depth + 1));
    }
    case 'object': {
      const properties = isRecord(schema.properties) ? schema.properties : {};
      const required = Array.isArray(schema.required) ? schema.required : [];
      const value: Record<string, unknown> = {};
      for (const name of required) {
        if (typeof name === 'string') value[name] = placeholderOf(properties[name], depth + 1);
      }
      if (required.length === 0 && isRecord(schema.additionalProperties)) {
        value[MEMBER_PLACEHOLDER] = placeholderOf(schema.additionalProperties, depth + 1);
      }
      return value;
    }
    default:
      return TEXT_PLACEHOLDER;
  }
}

/** A placeholder for the bound prop, shaped by its schema in the catalog. */
function placeholderFor(elementType: string, prop: string): unknown {
  return placeholderOf(catalogElement(elementType)?.props.find((p) => p.name === prop)?.schema);
}

/** The prop that names a site file, by element type (the renderer's): what a file part's upload fills in. */
const FILE_PROPS = SITE_FILE_PROPS;

/** The prop a file part fills with the file's name, by element type. */
const FILE_NAME_PROPS: Readonly<Record<string, string>> = { 'file-link': 'label' };

/** The extension a file part's example file name takes, by element type. */
const FILE_EXTENSIONS: Readonly<Record<string, string>> = { 'file-link': 'pdf', image: 'png' };

/** A pointer token that is an array index: `0`, or digits with no leading zero (RFC 6901). */
const ARRAY_INDEX = /^(0|[1-9]\d*)$/;

/**
 * The largest index a placeholder array is padded up to. A larger index reads as an object
 * member, which a pointer resolves just the same, so a huge index never builds a huge array.
 */
const MAX_PLACEHOLDER_INDEX = 99;

/** The array index a pointer token names, or null when it names an object member. */
function arrayIndex(token: string): number | null {
  if (!ARRAY_INDEX.test(token)) return null;
  const index = Number(token);
  return index <= MAX_PLACEHOLDER_INDEX ? index : null;
}

/**
 * `current` with `value` set at `path`. An index token makes an array with the value at that
 * index and `null` before it, so the pointer resolves to the value; any other token makes an
 * object member. What is already there stays: the first binding to claim a place keeps it, and a
 * later one that needs a different shape there (a member of what is an array, say) is left out.
 */
function setAt(current: unknown, path: string[], value: unknown): unknown {
  const [token, ...rest] = path;
  if (token === undefined) return current === undefined ? value : current;
  const index = arrayIndex(token);
  if (index !== null) {
    if (current !== undefined && !Array.isArray(current)) return current;
    const list: unknown[] = Array.isArray(current) ? [...current] : [];
    while (list.length <= index) list.push(null);
    list[index] = setAt(list[index] ?? undefined, rest, value);
    return list;
  }
  if (current !== undefined && !isRecord(current)) return current;
  const members = new Map<string, unknown>(isRecord(current) ? Object.entries(current) : []);
  members.set(token, setAt(members.get(token), rest, value));
  return Object.fromEntries(members);
}

/**
 * The whole value at the bindings' key: each bound prop's placeholder, set at its pointer's later
 * tokens, so every element that reads under the key has something to show after the push.
 */
function valueAtKey(bindings: KeyBinding[], fileName: string | null): unknown {
  let value: unknown;
  for (const { elementType, prop, tokens } of bindings) {
    let placeholder = placeholderFor(elementType, prop);
    if (fileName !== null && FILE_PROPS[elementType] === prop) placeholder = `${SITE_FILE_PATH_PREFIX}${fileName}`;
    if (fileName !== null && FILE_NAME_PROPS[elementType] === prop) placeholder = fileName;
    value = setAt(value, tokens.slice(1), placeholder);
  }
  return value;
}

/** The `-E <ecosystem> <slug>` every command carries, each word quoted as the shell needs. */
function commandTarget(ecosystemId: string, slug: string): string {
  return `-E ${shellWord(ecosystemId)} ${shellWord(slug)}`;
}

/** A part's name and line, in a visitor's words: what the part shows, never its element type. */
interface PartWords {
  name: string;
  line: string;
}

/**
 * The name and line of the part each element type draws, as a visitor would put it. The catalog
 * names element types for the person arranging the page ("Markdown", "File link"); a waiting
 * state speaks about what someone looking at the page would see there.
 */
const PART_WORDS: Readonly<Record<string, PartWords>> = {
  title: { name: 'Title', line: "the page's main title" },
  subtitle: { name: 'Subtitle', line: 'the line under the title' },
  description: { name: 'Description', line: 'a short paragraph of plain text' },
  heading: { name: 'Heading', line: 'a heading over part of the page' },
  markdown: { name: 'Page text', line: 'the body of the page, written in Markdown' },
  callout: { name: 'Note', line: 'a highlighted note' },
  code: { name: 'Code', line: 'a block of code, shown as typed' },
  list: { name: 'List', line: 'a list of short items' },
  divider: { name: 'Divider label', line: 'the label on a rule between parts of the page' },
  image: { name: 'Image', line: 'one picture on the page' },
  'file-link': { name: 'Attached file', line: 'one file visitors can download' },
  'link-list': { name: 'Links', line: 'a list of links under the text' },
  'stat-tile': { name: 'Figures', line: 'numbers shown large, each with a label' },
  table: { name: 'Table', line: 'rows of values under fixed columns' },
  'key-value': { name: 'Details', line: 'labelled values in two columns' },
  badge: { name: 'Label', line: 'a small tinted label' },
  timeline: { name: 'Timeline', line: 'events in time order' },
  chart: { name: 'Chart', line: 'a chart of numbers' },
  'progress-bar': { name: 'Progress', line: 'how much is done out of the total' },
  checklist: { name: 'Checklist', line: 'items marked done, active or pending' },
  'phase-card': { name: 'Phases', line: 'groups of steps, counted as they finish' },
  'status-pill': { name: 'Status', line: 'one status word, tinted by its value' },
  'log-stream': { name: 'Log', line: 'live lines, newest last' },
  steps: { name: 'Steps', line: 'numbered steps with the current one marked' },
  alert: { name: 'Alert', line: 'a warning or error banner' },
  card: { name: 'Card', line: 'a box around part of the page' },
  section: { name: 'Section', line: 'a heading over part of the page' },
  footer: { name: 'Footer', line: 'a line at the foot of the page' },
};

/** The words for a type without its own. */
const OTHER_PART: PartWords = { name: 'Part of the page', line: 'something the page shows' };

function partWords(type: string): PartWords {
  return PART_WORDS[type] ?? OTHER_PART;
}

/** One part of a site's page that reads data: a top-level data key, or a log stream. */
export interface SitePart {
  /** The part's own name, unique on the page: `data:<key>` or `log:<stream>`, as the Data topic
   *  names its rows. Two parts can start at one element (a chart that binds two keys), so the
   *  element's id cannot tell them apart. */
  ref: string;
  /** The first element that reads the part, in page order. */
  id: string;
  /** That element's type. */
  type: string;
  /** Every element that reads the part, in page order. */
  elementIds: string[];
  /** What a visitor sees there ("Page text"), never the element's type name. */
  name: string;
  /** A line on what it holds ("the body of the page, written in Markdown"). */
  line: string;
  /** The top-level data key it reads, or null for a log stream. */
  key: string | null;
  /** The log stream it shows, or null for a data part. */
  stream: string | null;
  /** The commands that push it, one per line, ready to copy as one block. */
  commands: string;
}

/** A Markdown key's data put: `--markdown` with a placeholder heredoc, so its text keeps its lines. */
function markdownPut(target: string, key: string): string {
  return [
    `adh sites data put ${target} ${shellWord(key)} --markdown <<'${HEREDOC_END}'`,
    ...MARKDOWN_PLACEHOLDER,
    HEREDOC_END,
  ].join('\n');
}

/** A data part's commands: an upload first when it shows a file, then the data put for its key. */
function dataPartCommands(target: string, key: string, bindings: KeyBinding[]): string {
  const first = bindings[0];
  if (first?.elementType === 'markdown' && first.tokens.length === 1) return markdownPut(target, key);
  const fileBinding = bindings.find((b) => FILE_PROPS[b.elementType] === b.prop);
  const fileName = fileBinding ? `${key}.${FILE_EXTENSIONS[fileBinding.elementType] ?? 'pdf'}` : null;
  const value = JSON.stringify(valueAtKey(bindings, fileName));
  const put = `adh sites data put ${target} ${shellWord(key)} ${singleQuoted(value)}`;
  if (fileName === null) return put;
  return [`adh sites files upload ${target} ${shellWord(`./${fileName}`)}`, put].join('\n');
}

/** A log part's command: append one line to its stream. */
function logPartCommands(target: string, stream: string): string {
  return `adh sites log append ${target} ${shellWord(stream)} "Started"`;
}

/**
 * The parts of a site's page that read data, in page order, each with the commands that push it:
 * one per top-level data key, at the first element that binds it, and one per log stream. Built
 * from the site alone (its ecosystem, slug and page), never from a template's sample data: a data
 * part's value is a placeholder shaped by the catalog's schema for each bound prop, and a part
 * that shows a file uploads `./<key>.<ext>` first and points at it.
 */
export function sitePartCommands({
  ecosystemId,
  slug,
  document,
}: {
  ecosystemId: string;
  slug: string;
  document: SiteDocument;
}): SitePart[] {
  const target = commandTarget(ecosystemId, slug);
  const keys = bindingsByKey(document);
  const parts: SitePart[] = [];
  const streams = new Map<string, SitePart>();
  for (const row of siteElementRows(document)) {
    const element = document.elements[row.id];
    if (!element) continue;
    if (element.type === 'log-stream') {
      // Its written stream, or the catalog's default (`main`) when it writes none.
      const stream = siteLogStreamOf(element);
      if (stream === null) continue;
      const known = streams.get(stream);
      if (known) {
        known.elementIds.push(row.id);
        continue;
      }
      const part: SitePart = {
        ref: `log:${stream}`,
        id: row.id,
        type: element.type,
        elementIds: [row.id],
        ...partWords(element.type),
        key: null,
        stream,
        commands: logPartCommands(target, stream),
      };
      streams.set(stream, part);
      parts.push(part);
      continue;
    }
    for (const [key, bindings] of keys) {
      if (bindings[0]?.elementId !== row.id) continue;
      parts.push({
        ref: `data:${key}`,
        id: row.id,
        type: element.type,
        elementIds: [...new Set(bindings.map((b) => b.elementId))],
        ...partWords(element.type),
        key,
        stream: null,
        commands: dataPartCommands(target, key, bindings),
      });
    }
  }
  return parts;
}

/** The part an element reads, or null when it reads none: what an empty element's block shows. */
export function sitePartOf(parts: readonly SitePart[], elementId: string): SitePart | null {
  return parts.find((part) => part.elementIds.includes(elementId)) ?? null;
}

/**
 * The parts an empty element is still waiting on: one per data key its missing props are bound to
 * (`pointers`, from the renderer's empty part), in that order. An element that binds two keys, one
 * pushed and one not, waits only on the one not pushed, so its block shows that key's commands.
 * When no pointer names one of its parts (a prop not bound, or a log stream), it falls back to
 * {@link sitePartOf}.
 */
export function siteEmptyPartsOf(
  parts: readonly SitePart[],
  empty: { id: string; pointers: readonly string[] },
): SitePart[] {
  const waiting: SitePart[] = [];
  for (const pointer of empty.pointers) {
    const key = siteDataKeyOf(pointer);
    if (key === null) continue;
    const part = parts.find((p) => p.key === key && p.elementIds.includes(empty.id));
    if (part && !waiting.includes(part)) waiting.push(part);
  }
  if (waiting.length > 0) return waiting;
  const part = sitePartOf(parts, empty.id);
  return part ? [part] : [];
}

/**
 * The commands that push a site its first data and log line: the first data part's commands and
 * the first log part's. A page that reads no data shows a `<key>` placeholder and `{}`;
 * `logAppend` is null when the page shows no log.
 */
export function sitePushCommands({
  ecosystemId,
  slug,
  document,
}: {
  ecosystemId: string;
  slug: string;
  document: SiteDocument;
}): { dataPut: string; logAppend: string | null } {
  const parts = sitePartCommands({ ecosystemId, slug, document });
  const data = parts.find((part) => part.key !== null);
  const log = parts.find((part) => part.stream !== null);
  return {
    dataPut: data?.commands ?? `adh sites data put ${commandTarget(ecosystemId, slug)} ${KEY_PLACEHOLDER} '{}'`,
    logAppend: log?.commands ?? null,
  };
}

/** The example file the CLI topic's upload command names. */
const UPLOAD_EXAMPLE_FILE = './report.pdf';

/** One command the CLI topic shows: what it does, and the command itself, ready to copy. */
export interface SiteCliCommand {
  /** Unique on the topic: `data:<key>`, `files:upload` or `log:<stream>`. */
  ref: string;
  /** What the command does, in a line ("Page text: writes the data key body"). */
  label: string;
  /** The command, one or more lines. */
  command: string;
}

/**
 * The `adh` commands the CLI topic shows for a site: one `adh sites data put` per data key the
 * page reads, in page order (a part that shows a file uploads it first, as its waiting block does);
 * one `adh sites files upload`; and one `adh sites log append` per log stream the page shows, only
 * when it shows one. Every command carries the site's own `-E <ecosystem> <slug>`.
 */
export function siteCliCommands({
  ecosystemId,
  slug,
  document,
}: {
  ecosystemId: string;
  slug: string;
  document: SiteDocument;
}): SiteCliCommand[] {
  const target = commandTarget(ecosystemId, slug);
  const parts = sitePartCommands({ ecosystemId, slug, document });
  const commands: SiteCliCommand[] = parts
    .filter((part) => part.key !== null)
    .map((part) => ({
      ref: part.ref,
      label: `${part.name}: writes the data key ${part.key}`,
      command: part.commands,
    }));
  commands.push({
    ref: 'files:upload',
    label: 'Uploads a file to the site, for an image or a file link to show',
    command: `adh sites files upload ${target} ${UPLOAD_EXAMPLE_FILE}`,
  });
  for (const part of parts) {
    if (part.stream === null) continue;
    commands.push({
      ref: part.ref,
      label: `${part.name}: appends a line to the log ${part.stream}`,
      command: part.commands,
    });
  }
  return commands;
}
