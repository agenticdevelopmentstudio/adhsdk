// The Done step's commands: how to push the new site its first data and its first log line with
// the adh CLI (adh-tools `tools/adh/scripts/sites/commands.py`). Both carry `-E <ecosystem>`,
// which the CLI requires unless `$ADH_ECOSYSTEM` is set.
//
// The commands come from the new site alone: its ecosystem, its slug and its document. The value
// they write is a placeholder shaped by the catalog's schema for the bound prop, never a
// template's `sampleData`: that is the gallery preview's demo content, the new site has no data
// yet, and a sample's text in the command reads as someone else's page.

import { catalogElement, isBinding, type SiteDocument } from '@adh-sdk/site-renderer';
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

/** The first binding in page order that names a key: its element type, its prop and its tokens. */
interface FirstBinding {
  elementType: string;
  prop: string;
  tokens: string[];
}

/**
 * The first binding in page order that writes under a data key. A pointer with an empty first
 * segment (`""` binds the whole data) names no key and is passed over.
 */
function firstBinding(document: SiteDocument): FirstBinding | null {
  for (const row of siteElementRows(document)) {
    const element = document.elements[row.id];
    if (!element) continue;
    for (const [prop, value] of Object.entries(element.props ?? {})) {
      if (!isBinding(value) || !value.$data.startsWith('/')) continue;
      const tokens = pointerTokens(value.$data);
      if ((tokens[0] ?? '').length > 0) return { elementType: element.type, prop, tokens };
    }
  }
  return null;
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
 * The whole value at the binding's key: the prop's placeholder, nested under the pointer's later
 * tokens. An index token makes an array with the value at that index and `null` before it, so
 * the pointer resolves to the value; any other token makes an object member.
 */
function valueAtKey({ elementType, prop, tokens }: FirstBinding): unknown {
  let value = placeholderFor(elementType, prop);
  for (let i = tokens.length - 1; i >= 1; i -= 1) {
    const token = tokens[i] ?? '';
    const index = arrayIndex(token);
    value = index === null ? { [token]: value } : [...Array<null>(index).fill(null), value];
  }
  return value;
}

/** The stream of the first log stream element in page order, or null when there is none. */
function firstLogStream(document: SiteDocument): string | null {
  for (const row of siteElementRows(document)) {
    if (row.type !== 'log-stream') continue;
    const stream = document.elements[row.id]?.props.stream;
    if (typeof stream === 'string' && stream.length > 0) return stream;
  }
  return null;
}

/**
 * The commands that push a site its first data and log line, built from the site alone.
 *
 * `dataPut` writes a placeholder at the first binding's key, shaped by the catalog's schema for
 * the bound prop (compact JSON, one line). A Markdown element bound to a whole key gets
 * `--markdown` with its text in a quoted heredoc, so the command holds real line breaks. A
 * document that binds nothing shows a `<key>` placeholder and `{}`. `logAppend` appends
 * "Started" to the first log stream element's stream, or is null when the page shows no log.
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
  const target = `-E ${shellWord(ecosystemId)} ${shellWord(slug)}`;
  const binding = firstBinding(document);
  let dataPut: string;
  if (binding === null) {
    dataPut = `adh sites data put ${target} ${KEY_PLACEHOLDER} '{}'`;
  } else {
    const key = shellWord(binding.tokens[0] ?? '');
    dataPut =
      binding.elementType === 'markdown' && binding.tokens.length === 1
        ? [
            `adh sites data put ${target} ${key} --markdown <<'${HEREDOC_END}'`,
            ...MARKDOWN_PLACEHOLDER,
            HEREDOC_END,
          ].join('\n')
        : `adh sites data put ${target} ${key} ${singleQuoted(JSON.stringify(valueAtKey(binding)))}`;
  }
  const stream = firstLogStream(document);
  const logAppend = stream === null ? null : `adh sites log append ${target} ${shellWord(stream)} "Started"`;
  return { dataPut, logAppend };
}
