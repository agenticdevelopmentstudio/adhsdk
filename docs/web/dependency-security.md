# Dependency security: floors, patches and pins

How the toolkit clears Dependabot alerts, and what has to stay true when the
next batch arrives. The pass of 2026-11-02 took the repo from 274 open alerts
to 1 (toolkit PR #36, squashed as `81d81c930`).

## Where the alerts come from

Three manifests carry them:

| Manifest | Tool | How it is fixed |
|---|---|---|
| `packages/web/pnpm-lock.yaml` | pnpm 9 workspace | direct bumps, plus security floors in overrides |
| `websites/demo/package-lock.json` | npm | direct bumps, plus npm `overrides` |
| `packages/terminal/pyproject.toml` | pip | bump the generator, then regenerate the client |

Check a lockfile against the open alerts before you push, not after. The
alert ranges are in `gh api repos/agenticdevelopmentstudio/adhsdk/dependabot/alerts`.
Each alert's `vulnerable_version_range` can be compared with the versions the
lockfile resolves.

## Security floors in the web workspace

Most alerts are transitive. They are cleared with overrides that set a minimum
version (`"postcss": "^8.5.23"`, `"undici@7": "^7.30.1"`), never an exact pin.

- **They live in two places.** `package.json` `pnpm.overrides` is read by pnpm 9.
  `pnpm-workspace.yaml` `overrides:` is read by pnpm 10 and later. Keep the two
  identical, along with `patchedDependencies`.
- **Scope a floor to one major** (`body-parser@2`, `js-yaml@3`, `next@15`)
  when an older major is still legitimately in the tree. An unscoped floor
  would pull that consumer across a breaking change.
- **Drop an entry** once every dependent resolves above it without help. Floors
  that outlive their reason hide the real version tree.
- **`cross-spawn@7: ^7.1.0`** clears GHSA-ghv9-86vm-4v8m (command injection
  on Windows when spawning batch files). It is scoped to major 7 because 6.x
  has its own patched line (6.0.7), so an unscoped floor would drag a 6.x
  consumer across a major. The demo site's npm `overrides` carry the same
  floor, unscoped, because only 7.x is in its tree.
- **`ws@8: ^8.23.0`** clears GHSA-37g9-w4hg-h9qr (memory exhaustion
  from unbounded pong replies). ws arrives only through
  `@libsql/isomorphic-ws` (`^8.13.0`), so the floor is scoped to major 8.
- **`glob@>=13 <14.0.6: ^14.0.6`** (was `glob@>=9 <14.0.2: ^14.0.2`) clears
  GHSA-qxr8-q827-836c (`ignore` patterns skip the brace-expansion limit),
  which covers 13.0.5 through 14.0.5. It is the one floor that crosses a
  major on purpose: glob 13 has no patched release, so
  `@bundled-es-modules/glob`'s `^13.0.6` can only be cleared by lifting it
  onto 14, the line it already resolved to. The range starts at 13 so that
  a glob 9 to 12 consumer arriving later keeps its own major, as the rule
  above asks.
- **`@hono/node-server` needs no override** for GHSA-jpvv-r467-5p4w and
  GHSA-qv5m-9pm6-hqp3. status-server's devDependency asks for
  `^2.1.6`, and `@modelcontextprotocol/sdk` (`^1.19.9 || ^2.0.5`) dedupes onto
  the same copy in this workspace. The peer range is raised to `^2.1.6` too:
  hosts bring their own adapter, and `./mcp` runs on the host's copy, so a
  host whose lockfile still holds 2.0.x–2.1.5 gets a peer warning instead of
  a silent vulnerable install. A host clears it by asking for `^2.1.6` itself.

## The minimatch 11 patch

The floor `minimatch: ^11.0.8` (raised from `^11.0.1` for GHSA-cf2h-pxjq-68xw,
GHSA-hqmv-qgp3-jx75 and GHSA-c859-jr93-m5j4; every 10.x release is inside the
last one's range) breaks `@redocly/openapi-core` 1.34.20.
minimatch 11's CommonJS build exports only a named `minimatch`, but redocly
calls `require("minimatch")` as a function. The fix is a pnpm patch,
`patches/@redocly__openapi-core@1.34.20.patch`, which changes `lib/utils.js` to
destructure the named export.

- The patch is keyed to that exact redocly version. When openapi-typescript
  moves redocly forward, the patch stops applying. Re-create it with
  `pnpm patch`, or drop it if the new redocly imports minimatch correctly.
- To check the patch, call redocly's header matcher (`readFileFromUrl` with
  a `headers` matcher). It is the code path that calls minimatch. Generating
  types with openapi-typescript does not reach it. Last checked on
  2026-12-02 against minimatch 11.0.10: `readFileFromUrl` against a local
  server sent the header for a matching `matches` glob and left it off for a
  non-matching one.

glob 14 also keeps the `./raw` subpath that `@bundled-es-modules/glob`
re-exports, so the glob floor is safe for style-dictionary. The themes token
build confirms it: `pnpm --filter ./packages/themes run build:tokens` should
leave `packages/web/packages/themes/src` unchanged.

## status-server: exact pins, and the hosts that follow them

`packages/web/packages/status-server` pins hono, zod and `@hono/zod-openapi` **exactly** in
its devDependencies. The committed `openapi.json` is generated from them and
checked byte for byte, both here and in each host that vendors status-server.
Bumping either package therefore changes the spec. zod 4.6, for example,
writes nullable fields as `"type": ["string","null"]` instead of
`anyOf`, which is the same schema in a different shape.

When you bump them:

1. Change the pins and the peer ranges (`^4.13.11`, `^4.6.6`).
2. Run `pnpm build`, then
   `pnpm --filter ./packages/status-server run openapi:dump`, and commit the
   new `openapi.json`.
3. In each host, move hono and zod to the same versions, advance the toolkit
   submodule and re-vendor. The status site
   (the statussite repo, PR #22, `2ca36d63`) follows the order in its
   `.claude/CLAUDE.md` and finishes with `check-vendor-fresh.py`.

Advancing a host's submodule can also pull in packages it has never vendored.
In this pass, adh's telemetry imported `@adh-sdk/analytics`, so
the status site had to add it to `WEB_PACKAGES`. `check-vendor-fresh` exits 5
when this happens.

## Next.js

Next runs on two majors in this workspace, on purpose. The seven packages
that build against Next 16 (adh, adh-next-config, adh-registry, api-explorer,
crud, site-template and status-web) and the site-template skeleton pin it to
one exact version: 16.4.5 as of the 2026-12-02 pass, which moved the seven
devDependencies up from 16.4.3 to meet the skeleton. The other packages
(auth, data, resource and every package under `features/`) keep `next: ^15.1.0`
devDependencies; adh's vitest alias relies on that second copy, so do not
move them with the pin. The "Next is pinned" section of
`packages/web/packages/site-template/README.md` says how to move it. The test
`assemble_site_test.py` asserts the version, so it must change alongside the
pin. Next 15 stays where it is: the demo site asks for `^15.5.29`, and the
feature packages' `^15.1.0` devDependencies are lifted by the `next@15: ^15.5.29`
floor.

## The terminal client

`packages/terminal` generates its API client with `openapi-python-client`.
To bump the generator, first regenerate from the **same spec as the last run**,
so the diff contains only the generator's own changes. That spec is the
`src/adh/openapi.v1.json` in adhbackend (`scripts/generate.py --spec`) that
was current when `src/apt_terminal/generated/` was last generated (it is
gitignored). Pulling in a newer spec at
the same time would mix the two diffs.

Starting with 0.29, generated models use `from __future__ import annotations`,
so an attrs `field.type` is source text, not a type. `crud.py`'s `field_type`
evaluates that text in the model's own module before `coerce_enums` checks
for an enum.

## What remains open

- **deepmerge 4.3.1** (low). It has no fixed release, so there is nothing to
  move to. Re-check it when a patched version ships.
