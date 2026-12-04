import { describe, expect, it } from 'vitest';
import { siteReadsData, siteTemplates, type SiteDocument } from '@adh-sdk/site-renderer';
import { sitePartCommands, sitePartOf, sitePushCommands } from '../site-push-commands';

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

  // Review fix f6: the whole command is pinned for every template, so sample data of any type or
  // depth (a nested string, a number, a short word) cannot reach it unnoticed.
  it("writes each template placeholders only, never its sample data", () => {
    const tile = '{"value":"<text>","detail":"<text>"}';
    const expected: Record<string, string> = {
      progress: `progress '{"done":0,"total":0}'`,
      checklist: `progress '{"done":0,"total":0}'`,
      'run-monitor': `status '"<text>"'`,
      'status-page': `alert '{"text":"<text>","title":"<text>"}'`,
      dashboard: `stats '{"tokens":${tile},"cost":${tile},"failed":${tile},"eta":${tile}}'`,
      'docs-page': "content --markdown <<'EOF'\n# <heading>\n\n<your Markdown>\nEOF",
      changelog: `entries '[{"time":"<text>","text":"<text>"}]'`,
      'landing-page': `callout '"<text>"'`,
      custom: `<key> '{}'`,
    };
    expect(siteTemplates.map((t) => t.key).sort()).toEqual(Object.keys(expected).sort());
    for (const t of siteTemplates) {
      const { dataPut, logAppend } = sitePushCommands({ ecosystemId: ECO, slug: 's', document: t.document });
      expect(dataPut).toBe(`adh sites data put -E eco-123 s ${expected[t.key]}`);
      expect(dataPut).not.toContain('\\n');
      if (logAppend !== null) expect(logAppend).toMatch(/^adh sites log append -E eco-123 s [\w-]+ "Started"$/);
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

  // Review fix f1: the value lands at the index the pointer names, and only a real index is one.
  it('puts the placeholder at the index the pointer names, and reads a leading zero as a member', () => {
    const bound = (pointer: string): SiteDocument => ({
      schemaVersion: 1,
      root: ['b'],
      elements: { b: { type: 'badge', props: { text: { $data: pointer } } } },
    });
    const put = (pointer: string) => sitePushCommands({ ecosystemId: ECO, slug: 's', document: bound(pointer) }).dataPut;
    expect(put('/items/3')).toBe(`adh sites data put -E eco-123 s items '[null,null,null,"<text>"]'`);
    expect(put('/years/01')).toBe(`adh sites data put -E eco-123 s years '{"01":"<text>"}'`);
    expect(put('/rows/100000')).toBe(`adh sites data put -E eco-123 s rows '{"100000":"<text>"}'`);
  });

  it("shapes the placeholder by the prop's schema", () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['bar'],
      elements: { bar: { type: 'progress-bar', props: { progress: { $data: '/progress' } } } },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 'custom', document: doc });
    expect(commands.dataPut).toBe(`adh sites data put -E eco-123 custom progress '{"done":0,"total":0}'`);
    expect(commands.logAppend).toBeNull();
  });

  // Review fix f2: the placeholder shows the shape the schema asks for, not a bare `{}` or `[]`.
  it('shows required members, one array item, the first enum value and the first choice', () => {
    const put = (type: string, prop: string) =>
      sitePushCommands({
        ecosystemId: ECO,
        slug: 's',
        document: { schemaVersion: 1, root: ['e'], elements: { e: { type, props: { [prop]: { $data: '/k' } } } } },
      }).dataPut.replace('adh sites data put -E eco-123 s k ', '');
    expect(put('checklist', 'items')).toBe(`'[{"text":"<text>","status":"done"}]'`);
    expect(put('chart', 'series')).toBe(`'[{"name":"<text>","values":[0]}]'`);
    expect(put('badge', 'tone')).toBe(`'"neutral"'`);
    expect(put('key-value', 'items')).toBe(`'{"<key>":"<text>"}'`);
    expect(put('stat-tile', 'value')).toBe(`'"<text>"'`);
    expect(put('list', 'items')).toBe(`'["<text>"]'`);
  });

  // Review fix f3: the command writes the whole value at the key, so it carries every binding
  // under that key, not the first one alone.
  it('carries a placeholder for every binding under the first key', () => {
    const put = (key: string) =>
      sitePushCommands({ ecosystemId: ECO, slug: 's', document: template(key).document }).dataPut;
    expect(put('status-page')).toBe(
      `adh sites data put -E eco-123 s alert '{"text":"<text>","title":"<text>"}'`,
    );
    const tile = '{"value":"<text>","detail":"<text>"}';
    expect(put('dashboard')).toBe(
      `adh sites data put -E eco-123 s stats '{"tokens":${tile},"cost":${tile},"failed":${tile},"eta":${tile}}'`,
    );
  });

  it('keeps the first binding at a place and leaves out a later one that needs another shape there', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['a', 'b', 'c', 'd'],
      elements: {
        a: { type: 'badge', props: { text: { $data: '/rows/1/name' } } },
        b: { type: 'badge', props: { text: { $data: '/rows/0/name' } } },
        c: { type: 'badge', props: { text: { $data: '/rows/label' } } },
        d: { type: 'badge', props: { text: { $data: '/rows/1' } } },
      },
    };
    const commands = sitePushCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(commands.dataPut).toBe(
      `adh sites data put -E eco-123 s rows '[{"name":"<text>"},{"name":"<text>"}]'`,
    );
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

describe('sitePartCommands', () => {
  // adh-sites-111: parts in page order, named for what a visitor sees, never by element type.
  it('names a Markdown body and a log in page order, each with its commands', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['body', 'log'],
      elements: {
        body: { type: 'markdown', props: { text: { $data: '/body' } } },
        log: { type: 'log-stream', props: { stream: 'main' } },
      },
    };
    const parts = sitePartCommands({ ecosystemId: ECO, slug: 'notes', document: doc });
    expect(parts.map((p) => [p.name, p.line, p.key, p.stream])).toEqual([
      ['Page text', 'the body of the page, written in Markdown', 'body', null],
      ['Log', 'live lines, newest last', null, 'main'],
    ]);
    expect(parts[0]!.commands).toBe(
      ["adh sites data put -E eco-123 notes body --markdown <<'EOF'", '# <heading>', '', '<your Markdown>', 'EOF'].join(
        '\n',
      ),
    );
    expect(parts[1]!.commands).toBe('adh sites log append -E eco-123 notes main "Started"');
    for (const part of parts) expect(part.name).not.toMatch(/markdown|log-stream/i);
  });

  it('uploads a file first, then points the part at it', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['report'],
      elements: { report: { type: 'file-link', props: { file: { $data: '/report/file' }, label: { $data: '/report/label' } } } },
    };
    const [part] = sitePartCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(part!.name).toBe('Attached file');
    const [upload, put] = part!.commands.split('\n');
    expect(upload).toBe('adh sites files upload -E eco-123 s ./report.pdf');
    expect(put).toMatch(/^adh sites data put -E eco-123 s report '/);
    expect(put).toContain('report.pdf');
  });

  it('gives one part per key and per stream, listing every element that reads it', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['a', 'b', 'l1', 'l2'],
      elements: {
        a: { type: 'badge', props: { text: { $data: '/stats/a' } } },
        b: { type: 'badge', props: { text: { $data: '/stats/b' } } },
        l1: { type: 'log-stream', props: { stream: 'main' } },
        l2: { type: 'log-stream', props: { stream: 'main' } },
      },
    };
    const parts = sitePartCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(parts.map((p) => p.elementIds)).toEqual([
      ['a', 'b'],
      ['l1', 'l2'],
    ]);
    expect(sitePartOf(parts, 'b')?.key).toBe('stats');
    expect(sitePartOf(parts, 'l2')?.stream).toBe('main');
    expect(sitePartOf(parts, 'nope')).toBeNull();
  });

  it('gives each part its own ref, even when one element starts two parts', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['c', 'l'],
      elements: {
        c: { type: 'chart', props: { labels: { $data: '/labels' }, series: { $data: '/series' } } },
        l: { type: 'log-stream', props: { stream: 'main' } },
      },
    };
    const parts = sitePartCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(parts.map((p) => [p.id, p.ref])).toEqual([
      ['c', 'data:labels'],
      ['c', 'data:series'],
      ['l', 'log:main'],
    ]);
  });

  it('has no part for a page that reads nothing', () => {
    const doc: SiteDocument = {
      schemaVersion: 1,
      root: ['t'],
      elements: { t: { type: 'title', props: { text: 'Hello' } } },
    };
    expect(sitePartCommands({ ecosystemId: ECO, slug: 's', document: doc })).toEqual([]);
  });

  it('gives a log stream with no stream written its default, main, as the element shows', () => {
    const doc: SiteDocument = { schemaVersion: 1, root: ['l'], elements: { l: { type: 'log-stream', props: {} } } };
    const parts = sitePartCommands({ ecosystemId: ECO, slug: 's', document: doc });
    expect(parts.map((p) => p.ref)).toEqual(['log:main']);
    expect(parts[0]!.commands).toContain(' main "Started"');
  });

  it('has parts exactly when the renderer says the page reads data', () => {
    const docs: SiteDocument[] = [
      // The whole data: no key a push writes, so neither reads nor parts.
      { schemaVersion: 1, root: ['m'], elements: { m: { type: 'markdown', props: { content: { $data: '' } } } } },
      { schemaVersion: 1, root: ['l'], elements: { l: { type: 'log-stream', props: {} } } },
      { schemaVersion: 1, root: ['l'], elements: { l: { type: 'log-stream', props: { stream: '' } } } },
      { schemaVersion: 1, root: ['m'], elements: { m: { type: 'markdown', props: { content: { $data: '/body' } } } } },
    ];
    for (const document of docs) {
      const parts = sitePartCommands({ ecosystemId: ECO, slug: 's', document });
      expect(parts.length > 0).toBe(siteReadsData(document));
    }
  });
});
