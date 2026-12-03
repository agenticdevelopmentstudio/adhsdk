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
  it('writes the Run monitor template a placeholder at its first key, and its log stream', () => {
    const run = template('run-monitor');
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'narratives-run', document: run.document });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 narratives-run status '"<text>"'`);
    expect(commands.logAppend).toBe('adh sites log append -E eco-123 narratives-run main "Started"');
  });

  it("never carries a template's sample data", () => {
    for (const t of siteTemplates) {
      const { dataPut, logAppend } = sitePushCommands({ ecosystemId: ECO, slug: 's', document: t.document });
      for (const value of Object.values(t.sampleData)) {
        if (typeof value === 'string' && value.length > 8) {
          expect(dataPut).not.toContain(value);
          expect(logAppend ?? '').not.toContain(value);
        }
      }
      expect(dataPut).not.toContain('\\n');
    }
  });

  it('writes a Markdown key as a heredoc with real line breaks', () => {
    const docs = template('docs-page');
    const { dataPut } = sitePushCommands({ ecosystemId: ECO, slug: 'notes', document: docs.document });
    expect(dataPut).toBe(
      ["adh sites data put -E eco-123 notes content --markdown <<'EOF'", '# <heading>', '', '<your Markdown>', 'EOF'].join(
        '\n',
      ),
    );
  });

  it('nests the placeholder under the pointer a deeper binding names', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['tile'],
      elements: { tile: { type: 'badge', props: { text: { $data: '/stats/tokens/value' } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'dash', document: doc });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 dash stats '{"tokens":{"value":"<text>"}}'`);
  });

  it('writes an array for an index in the pointer', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['b'],
      elements: { b: { type: 'badge', props: { text: { $data: '/items/0' } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 s items '["<text>"]'`);
  });

  it("shapes the placeholder by the prop's schema type", () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['bar'],
      elements: { bar: { type: 'progress-bar', props: { progress: { $data: '/progress' } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'custom', document: doc });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 custom progress '{}'`);
    expect(commands.logAppend).toBeNull();
  });

  it('shows a key placeholder for a document with no binding', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['title'],
      elements: { title: { type: 'title', props: { text: 'Hello' } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'hello', document: doc });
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
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 s first '"<text>"'`);
  });

  it('unescapes the pointer tokens and quotes the key for a POSIX shell', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['b'],
      elements: { b: { type: 'badge', props: { text: { $data: "/it's~0here/c~1d" } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 s 'it'\\''s~here' '{"c/d":"<text>"}'`);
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
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(commands.logAppend).toBe('adh sites log append -E eco-123 s build "Started"');
  });
});
