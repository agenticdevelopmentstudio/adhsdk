# AGENTS.md

Orientation for agents (and humans) working in this repo.

## Purpose

A set of reusable per-platform packages: the shared web libraries under
`packages/web/packages/` (`ui`, `chat`, `editing`, `markdown`, `search`,
`themes`, and more, listed below) beside the adh app platform and its feature
packages, a workspace of Xcode projects for Apple, and a Python package for
Terminal (the `apt` CLI). Android and Windows are port plans in
`docs/planning/ports/`, with no code yet. A second, private SDK repo was merged
in with its history (`docs/planning/merge-adhsdk.md`), so its Apple, web and
cookbook content lives here too.

Persona-chat wiring is one capability among them, not the toolkit's
identity: the `chat` package's `PersonaChatBackend` wires apps to the
[agentic registry](https://github.com/mfullerton-archive/agenticregistry) and
[my-agentic-storage](https://github.com/mfullerton-archive/my-agentic-storage).

Each platform folder under `packages/` is the **root of its native build
system** — its conventional manifest file lives there.

## Layout

| Platform | Folder | Manifest | Status |
|---|---|---|---|
| Web (TS) | `packages/web/` | `package.json` (pnpm workspace) | active |
| Apple | `packages/apple/` | `AgenticDeveloperHubSDK.xcworkspace` + one `project.yml` (XcodeGen) per project | active |
| Terminal (Python) | `packages/terminal/` | `pyproject.toml` | active |
| Local (Python) | `packages/local/` | `pyproject.toml` | active |
| Android | `packages/android/` | (Gradle, planned) | [port plan](docs/planning/ports/android-coordinator.md) |
| Windows | `packages/windows/` | (`.csproj`, planned) | [port plan](docs/planning/ports/windows-coordinator.md) |
| Demo site | `websites/demo/` | `package.json` | active |
| Reference site | `websites/site/` | `package.json` (Next.js) | active |

### Apple

XcodeGen-backed Xcode projects wired together by
`packages/apple/AgenticDeveloperHubSDK.xcworkspace`:

- `packages/apple/AgenticDeveloperHubSDK/` — one project holding both the
  multi-platform core and UI frameworks (`AgenticDeveloperHubSDK`, built for
  macOS, iOS, watchOS, tvOS and visionOS; `AgenticDeveloperHubSDKUI`, for macOS
  and iOS) and the macOS-first product frameworks (`AgenticDeveloperHubSDKCore`,
  `AgenticDeveloperHubSDKMacOS`, `AIPluginKit`, the Hub, HTDV, Markdown, Sync
  and Database frameworks, …) with their test bundles. It references
  `AgenticDeveloperHubClient` by its in-repo path.
- `packages/apple/AgenticDeveloperHubClient/` — the hub client framework.
- `packages/apple/AgenticDeveloperHubSDKApp/` — host app (`AgenticDeveloperHubSDKApp.app`).
- `packages/apple/AIPlugins/` — the `.aiplugin` bundles (`ClaudeAPI`,
  `ClaudeLocal`, `Google`, `OpenAI`, `OpenAICompatible`), which link
  `AIPluginKit` without embedding it.
- `packages/apple/SampleSuite/` — a sample application suite: a host app, two
  helper apps and a daemon, built twice (plain and sandboxed).
- `packages/apple/SemanticSearchCommand/` — the `semantic-search` command-line
  tool, a thin executable around the SDK project's
  `AgenticDeveloperHubSDKSemanticSearchCLI` framework, and `build.py`, which
  builds it and gathers it with the frameworks it loads.

`AvatarAnimationEngine/` and `SampleApp/` are standalone projects outside the
workspace.

### Web

The web platform is one pnpm workspace; its libraries live under
`packages/web/packages/`. The shared libraries:

- `@adh-sdk/analytics`
- `@adh-sdk/avatar`
- `@adh-sdk/chat`
- `@adh-sdk/chrome`
- `@adh-sdk/controls`
- `@adh-sdk/editing`
- `@adh-sdk/landing`
- `@adh-sdk/markdown`
- `@adh-sdk/model`
- `@adh-sdk/popover`
- `@adh-sdk/registry-profile`
- `@adh-sdk/registry-types`
- `@adh-sdk/search`
- `@adh-sdk/textlens`
- `@adh-sdk/themes`
- `@adh-sdk/ui`
- `@adh-sdk/viewport`

Beside them, still under the `@adh-sdk/*` scope they shipped with:
the adh app platform (`adh`, `adh-ui`, `auth`, `data`, `resource`, `crud`,
`api-explorer`, `messaging`, `persona`, and the rest) and one package per
product area under `packages/web/packages/features/`.

`websites/site/` is the reference consumer. It sits **outside** the pnpm
workspace and uses `file:` refs so its wiring matches what external apps will
use.

## Where to look first

- Planning, milestones, open architectural decisions →
  [`docs/planning/planning.md`](docs/planning/planning.md)
- Repo conventions, build commands, ground rules →
  [`.claude/CLAUDE.md`](.claude/CLAUDE.md)
- The cookbook spec corpus (a format 3 cookbook project, its settings in
  `cookbook/cookbook.json`, read with `cookbook-project config show` and
  checked with `cookbook-project check`; the legacy `recipes/` specs now live
  here too) → [`cookbook/`](cookbook/), indexed by
  [`cookbook/index.json`](cookbook/index.json)
- Repo layout pattern (this design) → [`docs/project/repo-pattern.md`](docs/project/repo-pattern.md)
- Consumer flow (git submodule path, web and Apple) →
  [`docs/web/consuming-as-submodule.md`](docs/web/consuming-as-submodule.md)
- Apple toolkit code review checklist →
  [`docs/project/toolkit-checklist.md`](docs/project/toolkit-checklist.md)
- Web platform docs (adoption, migration, Next.js consumer) → [`docs/web/`](docs/web/)
- Local Python package (`apt_local`: SQLite helper and record store), its
  design and decisions → [`docs/architecture/apt-local.md`](docs/architecture/apt-local.md)
- The `semantic-search` command and its Python client, their design and
  decisions → [`docs/architecture/semantic-search-command.md`](docs/architecture/semantic-search-command.md)

## Build entry points

- One-shot bootstrap (Apple xcodegen + web install and build): `./install.sh`
  (it does not regenerate `SampleSuite`; run `xcodegen generate` there)
- Web build / test: `cd packages/web && pnpm build` / `pnpm test`
- Terminal: `cd packages/terminal && pip install -e .` then `pytest`
- Local (`apt_local`, standard library only, nothing to install): `cd packages/local && PYTHONPATH=src python3 -m unittest discover -s tests`
- Apple: `open packages/apple/AgenticDeveloperHubSDK.xcworkspace`
  (`xcodebuild` commands in `.claude/CLAUDE.md`)
- `semantic-search` command: `python3 packages/apple/SemanticSearchCommand/build.py --out DIR --derived-data DIR`
- Demo site: `cd websites/demo && python3 scripts/build.py` (or
  `websites/run.sh` for local dev, on http://localhost:6006/chat)
- Reference site: `cd websites/site && npm run dev`

## Generated files

adhsdk splits generated files into two kinds, and the split is deliberate.

**Generated code is never committed.** Dozens of repos carry adhsdk as a
submodule, so each committed generated file is copied onto every developer's
disk once per checkout, and the web API code alone is about 90,000 lines.
Each one is rebuilt from an input this repo tracks, by the build that compiles
it:

| File | Generator | Run by |
|---|---|---|
| `packages/web/packages/api-explorer/src/generated/endpoints.generated.ts` | `adh-api-types/tools/gen_endpoints.py` | api-explorer's `pnpm run generate` |
| `packages/web/packages/crud/src/generated/table-metadata.ts` | `adh-api-types/tools/gen_table_metadata.py` | crud's `pnpm run generate` |
| `packages/web/packages/adh-api-types/src/schema.ts` | `adh-api-types/tools/gen_schema.py` (openapi-typescript) | adh-api-types' `pnpm run generate` |
| `packages/web/packages/adh-admin-api/src/schema.ts` | `adh-api-types/tools/gen_schema.py --out` (openapi-typescript), from the package's tracked `openapi.admin.json` | adh-admin-api's `pnpm run generate` |
| `packages/apple/AgenticDeveloperHubClient/Sources/Generated/`, `AuthSources/Generated/` | `AgenticDeveloperHubClient/scripts/generate.py` | by hand: `python3 scripts/generate.py` in `AgenticDeveloperHubClient/`, before the first Apple build of a checkout and after the spec changes |
| `packages/terminal/src/apt_terminal/generated/` | `packages/terminal/scripts/generate.py` | by hand: `python3 scripts/generate.py --spec ../web/packages/adh-api-types/openapi.v1.json` in `packages/terminal/`, before using a checkout and after the spec changes |

The four web packages run `generate` at the start of `build`, `dev`, `lint`
and `test`, so a site's build (`site-template/tools/build-site.py`, which
builds each linked package and its workspace dependencies) generates them
before tsup compiles. Their input is adhsdk's copy of adh's /v1 spec,
`packages/web/packages/adh-api-types/openapi.v1.json`, inside the web workspace
so no library package reaches outside it. The exception is adh-admin-api, whose
input is its own tracked copy of the backend's admin document,
`packages/web/packages/adh-admin-api/openapi.admin.json`, refreshed the same way
(see that package's `AGENTS.md`). The Apple and terminal generators read
the /v1 copy. That copy is committed: it is an input, not output. When adhbackend's spec changes, copy
its `src/adh/openapi.v1.json` over it and commit that. Never commit the
generated output in its place.

**Generated content is committed.** Its inputs live in other repos, which a
site's Vercel build does not have, and the files are small:

- `packages/web/packages/adh/src/help/content.generated.ts`, from adhcontent's
  help text, by `adh/tools/gen-help-content.py` (`--check` reports drift)
- `packages/web/packages/adh-registry/src/sites/routes.<site>.generated.ts`,
  one per site, each written by that site's repo
  (`<websites-root>/tools/gen-site-routes.py --region <site>`)

Regenerate those where their inputs are and commit the result.

A new generated file follows the same rule: code that can be rebuilt from a
tracked input goes in `.gitignore` and gets a `generate` step in the package
that compiles it; content whose input lives elsewhere is committed. If a site
build fails with `Could not resolve "../generated/..."`, the fix is a missing
`generate` step, never committing the output.

## Conventions you should know

- The repo root has **no `package.json`** and no loose build configs.
  Tooling that needs one should `cd` into the relevant platform folder.
- Library packages may only depend on other packages within the same
  platform — never on ad-hoc paths outside their workspace.
- `project.yml` is the source of truth for every Apple Xcode project.
  Hand-edits to `project.pbxproj` are lost on the next regeneration; run
  `xcodegen` (or `cc-xcgen`) after editing `project.yml`.
- `learntruefacts` is the dogfood site for the web SDK. Features should
  demonstrate themselves there before being considered done.
