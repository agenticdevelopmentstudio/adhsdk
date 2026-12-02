import { describe, expect, it } from 'vitest';
import { siteTemplates, type SiteDocument } from '@adh-sdk/site-renderer';
import { sitePushCommands } from '../site-push-commands';

const ECO = 'eco-123';

function template(key: string) {
  const found = siteTemplates.find((t) => t.key === key);
  if (!found) throw new Error(`no template ${key}`);
  return found;
}

describe('sitePushCommands', () => {
  it('writes the Run monitor template its first key and its log stream', () => {
    const run = template('run-monitor');
    const commands = sitePushCommands({
      ecosystemId: ECO,
      slug: 'narratives-run',
      document: run.document,
      sampleData: run.sampleData,
    });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 narratives-run status '"running"'`);
    expect(commands.logAppend).toBe('adh sites log append -E eco-123 narratives-run main "Started"');
  });

  it('writes the whole value at the key a deeper pointer starts with', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['tile'],
      elements: { tile: { type: 'stat-tile', props: { label: 'Tokens', value: { $data: '/stats/tokens/value' } } } },
    };
    const commands = sitePushCommands({
      ecosystemId: ECO,
      slug: 'dash',
      document: doc,
      sampleData: { stats: { tokens: { value: '1.84M' } } },
    });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 dash stats '{"tokens":{"value":"1.84M"}}'`);
  });

  it('writes {} when the sample has nothing at the key', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['bar'],
      elements: { bar: { type: 'progress-bar', props: { progress: { $data: '/progress' } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'custom', document: doc, sampleData: undefined });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 custom progress '{}'`);
    expect(commands.logAppend).toBeNull();
  });

  it('shows a key placeholder for a document with no binding', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['title'],
      elements: { title: { type: 'title', props: { text: 'Hello' } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'hello', document: doc, sampleData: {} });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 hello <key> '{}'`);
    expect(commands.logAppend).toBeNull();
  });

  it('takes the first binding in page order, inside containers too', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['card', 'later'],
      elements: {
        card: { type: 'card', props: {}, children: ['inner'] },
        inner: { type: 'badge', props: { text: { $data: '/first' } } },
        later: { type: 'badge', props: { text: { $data: '/second' } } },
      },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc, sampleData: { first: 'a', second: 'b' } });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 s first '"a"'`);
  });

  it("escapes a single quote in the JSON for a POSIX shell", () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['callout'],
      elements: { callout: { type: 'callout', props: { text: { $data: '/callout' } } } },
    };
    const commands = sitePushCommands({
      ecosystemId: ECO,
      slug: 'landing',
      document: doc,
      sampleData: { callout: "It's live" },
    });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 landing callout '"It'\\''s live"'`);
  });

  it('unescapes the pointer token for the key', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['b'],
      elements: { b: { type: 'badge', props: { text: { $data: '/a~0b/c' } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc, sampleData: { 'a~b': { c: 1 } } });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 s 'a~b' '{"c":1}'`);
  });

  it('uses the first log stream element in page order', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['section', 'log2'],
      elements: {
        section: { type: 'section', props: {}, children: ['log1'] },
        log1: { type: 'log-stream', props: { stream: 'build' } },
        log2: { type: 'log-stream', props: { stream: 'deploy' } },
      },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc, sampleData: {} });
    expect(commands.logAppend).toBe('adh sites log append -E eco-123 s build "Started"');
  });
});
