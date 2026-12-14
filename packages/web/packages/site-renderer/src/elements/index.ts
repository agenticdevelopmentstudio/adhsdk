/**
 * Every element type's adapter, in one map the renderer looks types up in. It covers all thirty-one
 * catalog types; `__tests__/elements.test.tsx` holds it to the catalog snapshot.
 */
import { DATA_ADAPTERS } from './data';
import { LAYOUT_ADAPTERS } from './layout';
import { MEDIA_ADAPTERS } from './media';
import { TEXT_ADAPTERS } from './site-text';
import { STATUS_ADAPTERS } from './status';
import type { ElementAdapter } from './types';

/** Each catalog element type's adapter. */
export const ELEMENT_ADAPTERS: Readonly<Record<string, ElementAdapter>> = Object.freeze({
  ...TEXT_ADAPTERS,
  ...MEDIA_ADAPTERS,
  ...DATA_ADAPTERS,
  ...STATUS_ADAPTERS,
  ...LAYOUT_ADAPTERS,
});

export { SiteMarkdownText } from './site-text';
export type { ElementAdapter, ElementContext, RenderChildrenOptions, SiteLinkValue } from './types';
export { ElementShapeError } from './types';
