"use client";

// The new-site wizard's first step: the nine templates as tiles, each with a thumbnail, its name and
// its description. A template's thumbnail is a real render of its document with its sample data,
// scaled down, so it cannot drift from the template the way a drawn skeleton would. Custom, whose
// document is empty, shows a "+".
//
// The tiles are one radio group: Tab reaches the group, the arrow keys move the choice, and the
// chosen tile wears the accent border.

import type { ReactElement } from "react";
import { Plus } from "lucide-react";
import { SiteRenderer, siteTemplates, type SiteTemplate } from "@adh-sdk/site-renderer";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";

/** The key of the template that starts from an empty page and goes through Arrange. */
export const CUSTOM_SITE_TEMPLATE_KEY = "custom";

export interface SiteTemplateGalleryProps {
  /** The chosen template's key, or null before one is chosen. */
  selected: string | null;
  onSelect: (templateKey: string) => void;
}

/** The width the thumbnail's page is laid out at, before it is scaled down to fit the tile. */
const THUMB_PAGE_WIDTH = 640;
/** How far the page is scaled down: 640px drawn into a 256px frame. */
const THUMB_SCALE = 0.4;

export function SiteTemplateGallery({ selected, onSelect }: SiteTemplateGalleryProps): ReactElement {
  return (
    <RadioGroup
      aria-label="Starting point"
      value={selected}
      onValueChange={(value) => onSelect(String(value))}
      className="grid grid-cols-1 gap-3 sm:grid-cols-2 md:grid-cols-3"
    >
      {siteTemplates.map((template) => (
        <label
          key={template.key}
          className="flex cursor-pointer flex-col gap-1 rounded-xl border border-apt-border bg-apt-bg p-2.5 transition-colors hover:border-apt-text-dim has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-apt-gold/40 has-[[data-checked]]:border-apt-gold has-[[data-checked]]:bg-apt-surface-2"
        >
          <RadioGroupItem value={template.key} className="sr-only" />
          <TemplateThumb template={template} />
          <span className="mt-1 text-sm font-semibold text-apt-text">{template.name}</span>
          <span className="text-xs text-apt-text-muted">{template.description}</span>
        </label>
      ))}
    </RadioGroup>
  );
}

/** A template's page drawn small: inert, hidden from assistive tech, and never clickable. */
function TemplateThumb({ template }: { template: SiteTemplate }) {
  if (template.key === CUSTOM_SITE_TEMPLATE_KEY) {
    return (
      <div
        aria-hidden
        className="flex h-28 items-center justify-center rounded-lg border border-dashed border-apt-border bg-apt-surface text-apt-text-dim"
      >
        <Plus className="size-6" />
      </div>
    );
  }
  return (
    <div
      aria-hidden
      inert
      className="pointer-events-none relative h-28 overflow-hidden rounded-lg border border-apt-border bg-apt-surface"
    >
      <div
        className="absolute top-0 left-0 origin-top-left p-4"
        style={{ width: THUMB_PAGE_WIDTH, transform: `scale(${THUMB_SCALE})` }}
      >
        <SiteRenderer document={template.document} data={template.sampleData} site={template.sampleSite} />
      </div>
    </div>
  );
}
