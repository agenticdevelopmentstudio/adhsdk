"use client";

import { lazy, Suspense, type ReactElement } from "react";
import { Spinner } from "@adh-sdk/ui/components/spinner";

// The settings sections: every settings panel hangs off them, so they are a chunk of their own,
// loaded when this pane first shows (the way SecurityPane loads the account workspace) and kept
// out of the barrel every admin page reads.
const SettingsSections = lazy(() =>
  import("./SettingsSections").then((m) => ({ default: m.SettingsSections })),
);

/**
 * The user workspace's Settings pane: the signed-in operator's own settings, in place. It is
 * what the header's settings dialog showed (the same sections from the same registry, opening on
 * the same one), drawn in the detail pane; nothing here opens the dialog. The sections bring
 * their own "Settings" heading and list, so this pane adds no title of its own.
 */
export function SettingsPane(): ReactElement {
  return (
    <div className="flex h-full min-h-0 min-w-0 flex-1 flex-col" data-testid="admin-settings-pane">
      <Suspense
        fallback={
          <div className="flex flex-1 items-center justify-center py-12">
            <Spinner />
          </div>
        }
      >
        <SettingsSections />
      </Suspense>
    </div>
  );
}
