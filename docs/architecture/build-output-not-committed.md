# Build output and generated code are not committed

adhsdk's git history holds source only. Build output and generated code are
produced on each machine and ignored by the root `.gitignore`, in the block
that starts "Generated code is never committed".

Derived from `b95e5fe87` ("chore: stop tracking build output and generated
code", PR #55). That commit removed 4,453 files from git (about 1.29M lines).
The files stayed on disk in every checkout that already had them.

Generated *content* later went back into git (`e9d11974a`): adh's help text
and adh-registry's `routes.<site>.generated.ts` files, whose inputs live in
other repos. Only generated *code* stays out. AGENTS.md, "Generated files",
holds the full rule.

## Why

adhsdk is embedded as a submodule in about 25 website repos and several apps.
Every copy carried the committed output twice: once in the checkout and again
in that repo's `.git/modules` history. Under `~/Development/projects/websites`,
that added up to most of an 18.2G total. Only about 56M of a 234M adhsdk copy
was hand-written code. The rest was the cookbook, generated clients, adh's
`dist/` and history. A submodule should be its code.

## What is ignored

| Path | Produced by |
|---|---|
| `packages/web/packages/adh/dist/` | adh's build (ignored like every other package's `dist/`) |
| `packages/terminal/src/apt_terminal/generated/` | openapi-python-client (`packages/terminal/scripts/generate.py`), from the tracked `adh-api-types/openapi.v1.json` |
| `packages/apple/AgenticDeveloperHubClient/{Sources,AuthSources}/Generated/` | `scripts/generate.py` (swift-openapi-generator) |
| `packages/web/packages/adh-api-types/src/schema.ts` | openapi-typescript (`gen_schema.py`), from the tracked spec |
| `packages/web/packages/crud/src/generated/`, `api-explorer/src/generated/` | the TS client generators, run by each package's `generate` script at the start of build, dev, lint and test |

Some files have "generated" or "schema" in their names but are hand-written
inputs or generated content, so they stay tracked:
`adh-registry/src/sites/routes.generated.ts` and the
`routes.<site>.generated.ts` files, `adh/src/help/content.generated.ts`,
`status-server/src/libsql/schema.ts`, `api-explorer/src/lib/schema.ts`, and
the `openapi*.json` specs.

`deployment/run-local-ci` lost its `adh-dist-drift` step. With no committed
dist, there is nothing to drift. `run_local_ci_lib.py` now holds only
`steps_to_run`.

## Known breakages (accepted)

The change was made knowing these break, to be fixed one at a time as they
come up (the generated-file breakage was fixed in `e9d11974a`):

- Websites that import `@adh/...` without the `development` export condition
  get `dist/`, which a fresh clone no longer has. The fix is to build adh
  first, or to transpile from `src` (Next `transpilePackages` plus the
  `development` condition).
- The TS clients are generated at build time from adhsdk's tracked copy of the
  /v1 spec (`e9d11974a`), so a site build no longer fails on a missing
  generated file.
- The Swift client must run `scripts/generate.py` before it builds. It stays
  an explicit step because the client's README says swift-openapi-generator's
  build plugin is unreliable in an XcodeGen project.

## Building outside the source tree

The output could also be built outside the source tree entirely, in a temp or
cache directory, with packages pointing there. That was discussed but not
built. Ignoring the in-tree output was the smallest change that solved the
size problem.
