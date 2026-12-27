import { describe, it, expect } from 'vitest';
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// The sliding-session recipes say what the code does, and came first (sign-in-sticks
// phase 2, criterion 2.1; also 2.4.6 and 2.6.4). The recipes live in adhsdk's
// cookbook, outside this package: a host's vendored copy of the package has no
// cookbook and no adhsdk history, so each block skips itself there.

const PKG = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const REPO = resolve(PKG, '../../../..');
const SERVICE = join(REPO, 'cookbook/status/service');
const SERVER = 'packages/web/packages/status-server/';
const RECIPES = 'cookbook/status/service/';
// adhsdk main when the rebuilt phase 2 began: the phase's commits are the ones after it.
const PHASE_BASE = '72c1f2920';

const hasCookbook = existsSync(join(SERVICE, 'auth.md'));

function git(repo: string, ...args: string[]): string {
  return execFileSync('git', ['-C', repo, ...args], { encoding: 'utf8' });
}

function gitOk(repo: string, ...args: string[]): boolean {
  return spawnSync('git', ['-C', repo, ...args]).status === 0;
}

const inPhaseHistory =
  hasCookbook &&
  gitOk(REPO, 'cat-file', '-e', `${PHASE_BASE}^{commit}`) &&
  gitOk(REPO, 'merge-base', '--is-ancestor', PHASE_BASE, 'HEAD');

const read = (rel: string) => readFileSync(join(SERVICE, rel), 'utf8');
/** The text with its line breaks and runs of spaces folded to one space. */
const flat = (text: string) => text.replace(/\s+/g, ' ');
const row = (rel: string, id: string) => read(rel).split('\n').find((l) => l.includes(id)) ?? '';

function renewalRuleStated(text: string): boolean {
  const t = flat(text);
  return (
    t.includes('under 15 days') &&
    t.includes('30 days from now') &&
    t.includes('Max-Age=2592000') &&
    t.includes('token is unchanged')
  );
}

describe.skipIf(!hasCookbook)('2.1: the recipes state the sliding session', () => {
  it('2.1.1 auth.md states the renewal rule', () => {
    expect(renewalRuleStated(read('auth.md'))).toBe(true);
  });

  it('2.1.2 behavioral requirements state the renewal and that every use re-sets the cookie', () => {
    const text = read('auth/behavioral-requirements.md');
    expect(renewalRuleStated(text)).toBe(true);
    const t = flat(text);
    expect(t).toContain('**session-use-resets-cookie**');
    expect(t).toContain('renewed or not');
    expect(t).toContain('remaining server lifetime');
  });

  for (const part of ['auth/privacy.md', 'auth/compliance.md']) {
    it(`2.1.3/2.1.4 ${part} drops the fixed life with no refresh`, () => {
      const t = flat(read(part));
      expect(t).not.toContain('fixed 30-day');
      expect(t).not.toContain('refresh-rotation mechanism');
      expect(t).toContain('sliding 30-day session');
      expect(t).toContain('remaining');
    });
  }

  it('2.1.5 the vectors cover the renewal', () => {
    const r = row('auth/conformance-test-vectors.md', 'status-server-auth-041');
    expect(r).toContain('10 days');
    expect(r).toContain('Max-Age=2592000');
    expect(r).toContain('30 days from now');
    expect(flat(read('auth/conformance-test-vectors.md'))).toContain('session-sliding-renewal');
  });

  it('2.1.6 the vectors cover the use that does not renew', () => {
    const r = row('auth/conformance-test-vectors.md', 'status-server-auth-042');
    expect(r).toContain('20 days left');
    expect(r).toContain('`expires_at` unchanged');
    expect(r).toContain('Max-Age');
    expect(r).toContain('20 days');
    expect(r).not.toContain('no `Set-Cookie`');
  });

  it('2.1.7 middleware.md says how requireAuth re-sets the cookie', () => {
    const t = flat(read('middleware.md'));
    expect(t).toContain('**require-auth-resets-session-cookie**');
    expect(t).toContain('renewed or not');
    expect(t).toContain('setSessionCookie(c, session.token, config, sessionCookieMaxAge(session.expiresAt))');
  });

  it('2.1.8 middleware.md keeps the gate a port', () => {
    expect(flat(read('middleware.md'))).toContain(
      "a host's own gate that never reports one) MUST set no cookie and behaves exactly as before",
    );
  });

  for (const doc of ['auth.md', 'middleware.md']) {
    it(`2.1.9 ${doc} has no leftover fixed life or renewal-only cookie`, () => {
      // Only the current text counts: the Change History rows describe the past.
      const current = flat(read(doc)).split('## Change History')[0];
      for (const stale of ['renewedSession', 'fixed 30-day', 'Fixed `maxAge`', 'resets-renewed-cookie', 'no renewal due']) {
        expect(current, stale).not.toContain(stale);
      }
      expect(
        current.replace("a host's own gate that never reports one) MUST set no cookie", ''),
      ).not.toContain('MUST set no cookie');
    });
  }
});

/** True when the first commit after `base` touching the recipes is a strict ancestor
 *  of the first one touching the status server (none touching the server: true). */
function recipePrecedesCode(repo: string, base: string, head = 'HEAD'): boolean {
  const first = (path: string) =>
    git(repo, 'log', '--reverse', '--format=%H', `${base}..${head}`, '--', path).split(/\s+/).filter(Boolean)[0];
  const code = first(SERVER);
  if (!code) return true;
  const recipe = first(RECIPES);
  if (!recipe || recipe === code) return false;
  return gitOk(repo, 'merge-base', '--is-ancestor', recipe, code);
}

/** A repo with a base commit, then one commit per list of paths it touches. */
function withFixtureRepo(commits: string[][], fn: (repo: string, base: string) => void): void {
  const repo = mkdtempSync(join(tmpdir(), 'recipe-order-'));
  try {
    git(repo, 'init', '-q');
    git(repo, 'config', 'user.email', 't@t');
    git(repo, 'config', 'user.name', 't');
    git(repo, 'config', 'commit.gpgsign', 'false');
    writeFileSync(join(repo, 'README'), 'base');
    git(repo, 'add', 'README');
    git(repo, 'commit', '-qm', 'base');
    const base = git(repo, 'rev-parse', 'HEAD').trim();
    commits.forEach((paths, n) => {
      for (const rel of paths) {
        const dir = join(repo, rel);
        mkdirSync(dir, { recursive: true });
        writeFileSync(join(dir, `f${n}.txt`), String(n));
        git(repo, 'add', join(rel, `f${n}.txt`));
      }
      git(repo, 'commit', '-qm', `c${n}`);
    });
    fn(repo, base);
  } finally {
    rmSync(repo, { recursive: true, force: true });
  }
}

describe('2.1.10/2.1.11: the recipe commit precedes the code', () => {
  it.skipIf(!inPhaseHistory)('2.1.10 the recipe commit is an ancestor of the first server commit', () => {
    expect(recipePrecedesCode(REPO, PHASE_BASE)).toBe(true);
  });

  it('2.1.10 recipe then code passes', () => {
    withFixtureRepo([[RECIPES], [SERVER]], (repo, base) => expect(recipePrecedesCode(repo, base)).toBe(true));
  });

  const late: [string, string[][]][] = [
    ['recipe after the code', [[SERVER], [RECIPES]]],
    ['one commit holding both', [[RECIPES, SERVER]]],
    ['no recipe commit at all', [[SERVER]]],
  ];
  for (const [name, commits] of late) {
    it(`2.1.11 fails the ordering: ${name}`, () => {
      withFixtureRepo(commits, (repo, base) => expect(recipePrecedesCode(repo, base)).toBe(false));
    });
  }
});

describe('2.4.6 and 2.6.4', () => {
  it.skipIf(!inPhaseHistory)('2.4.6 test/auth-gate.test.ts is unchanged by the phase but for requireAuth\'s required config', () => {
    // Phase 4 (review finding F3) made requireAuth's cookie config required, so the one
    // call there gains it; every other line, and so every test's behaviour, is as before.
    const rel = `${SERVER}test/auth-gate.test.ts`;
    const before = git(REPO, 'show', `${PHASE_BASE}:${rel}`);
    const now = readFileSync(join(REPO, rel), 'utf8');
    expect(now).toBe(before.replace('requireAuth(gate)', 'requireAuth(gate, { cookieSecure: true })'));
  });

  for (const name of ['session-renewal.int.test.ts', 'session-cookie.test.ts', 'session-renewal-due.test.ts', 'session-recipes.test.ts']) {
    it(`2.6.4 ${name} has no focused or skipped test`, () => {
      const text = readFileSync(join(PKG, 'test', name), 'utf8');
      // Built from parts so this file's own pattern text does not match itself.
      const dot = ['only', 'skip', 'todo'].join('|');
      expect(text).not.toMatch(new RegExp(`\\b(it|describe|test)\\.(${dot})\\(`));
      expect(text).not.toMatch(/\b(xit|xdescribe|fit|fdescribe)\(/);
    });
  }
});
