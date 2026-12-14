"use client";

// The one "Open Site" button every site topic's bar carries: it opens the site's public address in
// a new tab. Disabled while the address is not known yet, so it never opens a half-built address.

import { ExternalLink } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";

export interface OpenSiteButtonProps {
  /** The site's full public address; null while it is not known. */
  url: string | null;
  /** The button's text: `Open Site` unless a caller (the wizard's Done step) names it its own way. */
  label?: string;
  className?: string;
}

/** Open the site's public address in a new tab. */
export function OpenSiteButton({ url, label = "Open Site", className }: OpenSiteButtonProps) {
  return (
    <Button
      variant="outline"
      size="sm"
      className={className}
      disabled={url === null}
      onClick={() => {
        if (url) openSite(url);
      }}
    >
      <ExternalLink data-icon="inline-start" aria-hidden />
      {label}
    </Button>
  );
}

/** Open a site's public address in a new tab, with no handle back to the hub. */
export function openSite(url: string): void {
  window.open(url, "_blank", "noopener");
}
