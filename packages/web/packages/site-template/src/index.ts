// The server barrel. Nothing exported here carries `'use client'` — `SiteChrome` and
// `SiteBitbag` do, and ship from `./client` (src/client-barrel.ts), for the reason the
// landing kit's own barrel gives: one client module re-exported here hoists its directive
// onto the whole bundle and turns every band of a site's copy into a Client Component.
// tools/check_template_directives.py asserts it on the build.
export { LandingFrame } from './landing-frame'
export { FrameBand } from './frame-band'
export { frameShot } from './frame-shot'
export { FrameFooter } from './footer'
export { FrameMark } from './frame-mark'
export { Words, wordsMarkdown } from './words'
export { FrameZoomGuard } from './frame-zoom'
export { frameInlineScripts } from './frame-inline-scripts'
export { FrameNotFound, frameNotFoundMetadata } from './not-found'
export {
  frameHomeMetadata,
  frameMetadata,
  frameViewport,
  frameRobots,
  frameSitemap,
  frameSiteUrl,
} from './frame-metadata'
export { frameJsonLd, frameLlmsTxt, frameLandingMarkdown } from './frame-agent'
export type {
  BandLook,
  CopyText,
  FamilyCopy,
  FamilyMember,
  FrameCopy,
  FrameConfig,
  FrameSitemapRoute,
  HeroShotLook,
  SiteFamily,
  SlotMap,
} from './types'
// A site briefs bitbag through its `bitbag` slot, and a site depends on the template and never
// names bitbag itself (package.json's `//dependencies`), so the brief's type is passed on here.
export type { BitbagVoice } from '@adh-sdk/bitbag'
