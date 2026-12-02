# Session: getting the status page glow fix onto the deployed status site

- **Date:** 2026-11-28
- **Session:** `eddb6a60-448e-4217-8f2a-3c11311656d1`
- **Branch:** `status-web-client-only-test-paths` (merged as `99aab437d`)

## Orientation

The fixed OK indicator glow (`3a8dfe7b0`, see
[the glow session](2026-11-28-status-page-ok-indicator-fixed-glow.md)) did not
appear on the deployed status site. The statussite repo had moved its adhsdk
submodule pointer in a commit that changed nothing else. Railway watches only the
site's vendored trees (`/websites/main/{web,src}/vendor`, relative to the statussite
repo's root, which is how Railway's watch paths are written), so it skipped that
commit with "No deployment needed - watched paths not modified". It still posted
a green commit status, and every shipr check passed. Most of the session's work
happened outside this repo:

- statussite re-vendored from this commit and gained a byte-for-byte gate;
- shipr 34.2.0 now reads Railway's commit statuses so `shipr verify` reports a skip as red.

adhsdk's only change was one test fix, needed so the vendored copy's tests could
pass.

## Decisions

- **The three "module is marked client-only" hook tests resolve their source
  against `__dirname`, not `process.cwd()`.** These are `use-integrations`,
  `use-refresh-all` and `use-response-history`. Why: statussite runs the vendored
  copy's tests from its web app, where `src/hooks/...` relative to the cwd does
  not exist, so all three failed with ENOENT. `use-history` and
  `use-deploy-projects` already did it this way. This is the general rule: a test
  that reads a sibling file must resolve it from the test's own directory,
  because a consumer may run it from elsewhere.
- **A submodule bump alone never redeploys a site that vendors adhsdk.** The
  vendored bytes are what the deploy platform watches. Re-vendor, and commit the
  vendored tree, every time the pointer moves. statussite's
  `check-vendor-fresh.py --commits` is its shipr test phase. It now fails any
  commit whose vendored tree is not exactly what its manifest records from the
  adhsdk commit the pointer names.

## Considered and rejected

- **Adding `/websites/external` (statussite's submodule directory) to Railway's watch paths.** That would make a
  pointer-only commit build, but the build would still ship the old vendored
  bytes, because the site installs from the vendored tree and not from the
  submodule. The deploy would look fixed without being fixed.

## Open threads

- The route shares (`packages/web/packages/adh-registry/src/sites/routes.<site>.generated.ts`)
  are written by each site's own repo. statussite's build reuses whatever copy is
  on disk and names each one. Nothing yet regenerates them in a fresh checkout.
  How they should be produced has not been decided.

## Pointers

- adhsdk commit: `99aab437d` (`packages/web/packages/status-web/src/hooks/*.dom.test.tsx`).
- statussite: the re-vendor branch `revendor-adhsdk-glow`, and `statussite/tools/shared_vendor.py`
  (`vendored_drift`, `check_source_commits`).
- shipr 34.2.0: the `served` platform verb, Railway's `statuses.py` and `shipr verify`.
