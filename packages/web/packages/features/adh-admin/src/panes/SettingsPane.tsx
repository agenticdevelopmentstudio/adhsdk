"use client";

import type { ReactElement, ReactNode } from "react";
import { useSettingsOverlay } from "@adh-sdk/adh/settings";
import { FeatureTitle } from "@adh-sdk/resource";
import { Button } from "@adh-sdk/ui/components/button";

/**
 * Settings: the signed-in operator's own settings, the user workspace's page at /me/settings.
 *
 * The console's title bar and one button that opens the shared settings dialog, the same dialog
 * the header's gear opens (`useSettingsOverlay().openSettings`). The dialog itself is not
 * imported here: the host's shell mounts it, and this pane only asks for it to open.
 *
 * With no SettingsOverlayProvider above the pane there is no dialog to open, so the pane says so
 * instead of drawing a button that does nothing.
 */
export function SettingsPane({ help }: { help?: ReactNode } = {}): ReactElement {
  const overlay = useSettingsOverlay();
  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle title="Settings" help={help} />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col items-start gap-4 overflow-y-auto px-6 pb-6 pt-2">
        <p className="max-w-2xl text-sm text-apt-text-muted">
          Your appearance and other personal settings open in a dialog over this page.
        </p>
        {overlay ? (
          <Button onClick={overlay.openSettings}>Open settings</Button>
        ) : (
          <p className="text-sm text-apt-text-muted">Settings aren&apos;t available here.</p>
        )}
      </div>
    </div>
  );
}
