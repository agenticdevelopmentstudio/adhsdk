// The Done step's commands: how to push the new site its first data and its first log line with
// the adh CLI (adh-tools `tools/adh/scripts/sites/commands.py`). Both carry `-E <ecosystem>`,
// which the CLI requires unless `$ADH_ECOSYSTEM` is set.

import { isBinding, type SiteDocument } from '@adh-sdk/site-renderer';
import { siteElementRows } from './site-document-edit';

/** A word a POSIX shell takes as is: no quoting needed. */
const PLAIN_WORD = /^[A-Za-z0-9_./:@%+=-]+$/;

/** The placeholder the data command shows when the document binds nothing. */
const KEY_PLACEHOLDER = '<key>';

/** A value in single quotes for a POSIX shell, each `'` closed, escaped and reopened. */
function singleQuoted(value: string): string {
  return `'${value.replace(/'/g, `'\\''`)}'`;
}

/** A word as a shell reads it: as is when plain, else single-quoted. */
function shellWord(value: string): string {
  return PLAIN_WORD.test(value) ? value : singleQuoted(value);
}

/**
 * The data key the first binding in page order writes to: its pointer's first segment, unescaped.
 * A pointer with an empty first segment (`""` binds the whole data) names no key and is passed over.
 */
function firstDataKey(document: SiteDocument): string | null {
  for (const row of siteElementRows(document)) {
    for (const value of Object.values(document.elements[row.id]?.props ?? {})) {
      if (!isBinding(value) || !value.$data.startsWith('/')) continue;
      const token = value.$data.slice(1).split('/')[0] ?? '';
      const key = token.replace(/~1/g, '/').replace(/~0/g, '~');
      if (key.length > 0) return key;
    }
  }
  return null;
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
 * The commands that push a site its first data and log line. `dataPut` writes the sample value
 * at the first binding's key (compact JSON, `{}` when the sample has none there), or shows a
 * `<key>` placeholder when the document binds nothing. `logAppend` appends "Started" to the first
 * log stream element's stream, or is null when the page shows no log.
 */
export function sitePushCommands({
  ecosystemId,
  slug,
  document,
  sampleData,
}: {
  ecosystemId: string;
  slug: string;
  document: SiteDocument;
  sampleData: Record<string, unknown> | undefined;
}): { dataPut: string; logAppend: string | null } {
  const target = `-E ${shellWord(ecosystemId)} ${shellWord(slug)}`;
  const key = firstDataKey(document);
  const sample = key !== null && sampleData && Object.hasOwn(sampleData, key) ? sampleData[key] : undefined;
  const json = sample === undefined ? '{}' : JSON.stringify(sample);
  const dataPut = `adh sites data put ${target} ${key === null ? KEY_PLACEHOLDER : shellWord(key)} ${singleQuoted(json)}`;
  const stream = firstLogStream(document);
  const logAppend = stream === null ? null : `adh sites log append ${target} ${shellWord(stream)} "Started"`;
  return { dataPut, logAppend };
}
