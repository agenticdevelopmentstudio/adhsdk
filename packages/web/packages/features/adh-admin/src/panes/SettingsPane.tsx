"use client";

import { lazy, Suspense, type ReactElement, type ReactNode } from "react";
import { DetailHeaderActions } from "@adh-sdk/resource";
import { useHasDetailHeader } from "@adh-sdk/ui/blocks";
import { Spinner } from "@adh-sdk/ui/components/spinner";

// The settings sections, in place: `@adh-sdk/adh`'s own, the very code its settings dialog is
// drawn from, so this pane and that dialog cannot list different sections or gate edits
// differently. Every settings panel hangs off that entry, so it is loaded when this pane first
// shows (the way SecurityPane loads the account workspace) and kept out of the barrel every admin
// page reads. tsup keeps `@adh-sdk/*` external, so the import() survives for the host to split.
const UserSettingsSections = lazy(() =>
  import("@adh-sdk/adh/settings/UserSettingsOverlay").then((m) => ({
    default: m.UserSettingsSections,
  })),
);

/**
 * The user workspace's Settings pane: the signed-in operator's own settings, in place. It is
 * what the header's settings dialog showed (the same sections from the same registry, opening on
 * the same one), drawn in the detail pane; nothing here opens the dialog. The sections bring
 * their own "Settings" heading and list, so this pane adds no title of its own.
 *
 * `help` is the topic's help, shown the way every other pane shows its own: the "?" of the
 * console's detail header. The other panes hand it to a FeatureTitle; this one hands it straight to
 * the header (DetailHeaderActions), because a FeatureTitle would draw a second "Settings" heading
 * above the sections' own. It claims no API slot: each section names its own endpoint.
 */
export function SettingsPane({ help }: { help?: ReactNode } = {}): ReactElement {
  // With a stack's detail header above (the console), the "?" is drawn up there and nothing is
  // drawn here. On a bare page it is drawn in place, so it gets a row of its own, right-aligned
  // where a title bar would put it. No help, no row: the pane does not draw a dead "?".
  const hosted = useHasDetailHeader();
  const helpAction = help ? <DetailHeaderActions showApi={false} help={help} /> : null;
  return (
    <div className="flex h-full min-h-0 min-w-0 flex-1 flex-col" data-testid="admin-settings-pane">
      {hosted
        ? helpAction
        : helpAction && (
            <div className="flex shrink-0 justify-end px-6 pt-4" data-testid="admin-settings-help">
              {helpAction}
            </div>
          )}
      <Suspense
        fallback={
          <div className="flex flex-1 items-center justify-center py-12">
            <Spinner />
          </div>
        }
      >
        {/* Inside the boundary, so it is in the document only once the sections are. */}
        <div className="flex h-full min-h-0 flex-1 flex-col" data-testid="admin-settings-sections">
          <UserSettingsSections />
        </div>
      </Suspense>
    </div>
  );
}
