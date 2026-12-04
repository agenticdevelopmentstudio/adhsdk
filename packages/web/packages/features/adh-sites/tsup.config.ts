import { featureTsup } from '../tsup.preset'

// Two entries. The barrel is `use client` and tsup hoists that directive over its chunk, so the
// loading states (`./loading`) get an entry of their own: a host draws them as the fallback while
// it code-splits the barrel, and a Server Component can draw them too.
export default featureTsup(['src/index.ts', 'src/loading.tsx'])
