import { defineConfig } from 'vitest/config'

// `dir: 'src'` keeps the run to src/__tests__ — the two spec-drift gates. They read
// adh's /v1 spec: the tracked openapi.v1.json beside this file, or ADH_OPENAPI_SPEC
// when set. The exposure check
// also reads the legacy openapi.json beside it (or ADH_OPENAPI_LEGACY_SPEC). See
// src/__tests__/adh-spec.ts.
export default defineConfig({
  test: {
    environment: 'node',
    dir: 'src',
  },
})
