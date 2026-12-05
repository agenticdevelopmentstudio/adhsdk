"use client";

import { useState, type ReactElement } from "react";
import { SettingsLayout } from "@adh-sdk/account";
// The settings registry's one public route (see that entry's closing comment): every settings
// panel hangs off it, which is why this whole file is a chunk SettingsPane loads lazily.
import { useSettingsTopics, visibleTopicId } from "@adh-sdk/adh/settings/UserSettingsOverlay";
import { DEFAULT_SETTINGS_TOPIC } from "@adh-sdk/adh/settings/topics";
import { ToolkitQueryProvider } from "@adh-sdk/data/query";
import { SettingsDirtyProvider, useSettingsDirty } from "@adh-sdk/resource";
import { UnsavedChangesAlert } from "@adh-sdk/ui/components/unsaved-changes-alert";
import { useExitGate } from "@adh-sdk/ui/hooks/useExitGate";

/**
 * The User Settings master-detail the header's dialog showed, drawn IN PLACE: no dialog, filling
 * the pane it is given. The sections, their order and the one opened first are the dialog's, read
 * from the same registry (`useSettingsTopics`) and the same default, so the two surfaces cannot
 * list different things. As in the dialog, the chosen section is state, not an address.
 *
 * It is assembled here and not beside the dialog because it joins two tiers: the registry is
 * `@adh-sdk/adh`'s and the layout is `@adh-sdk/account`'s, and only a feature package may import
 * both.
 *
 * Leaving the pane with edits pending is the host's to guard, and it needs nothing for it: with
 * no rail host above (the admin console has none), SettingsDirtyProvider mounts the browser-level
 * UnsavedChangesGuard, which answers `confirmNavigation()` for any chrome that asks before it
 * navigates or signs out.
 */
export function SettingsSections(): ReactElement {
  return (
    <ToolkitQueryProvider>
      <SettingsDirtyProvider>
        <SectionsInPlace />
      </SettingsDirtyProvider>
    </ToolkitQueryProvider>
  );
}

function SectionsInPlace(): ReactElement {
  const [topic, setTopic] = useState<string>(DEFAULT_SETTINGS_TOPIC);
  // Less any section the backend says is not there, and falling back to the default when the
  // chosen one goes: the dialog's two rules, from the dialog's two functions.
  const topics = useSettingsTopics();
  const shown = visibleTopicId(topics, topic);
  const { isAnyDirty } = useSettingsDirty();
  // A section switch with a panel dirty waits behind the unsaved-changes alert.
  const { attemptExit, exitAlertProps } = useExitGate({ isDirty: isAnyDirty });

  return (
    <div className="flex h-full min-h-0 flex-1 flex-col" data-testid="admin-settings-sections">
      <SettingsLayout
        topics={topics}
        activeId={shown}
        // The active row is still a live button: choosing the section already shown must not
        // raise the alert, or Discard would throw the edits away to arrive where it started.
        onNavigate={(t) => {
          if (t.id === shown) return;
          attemptExit(() => setTopic(t.id));
        }}
      />
      <UnsavedChangesAlert {...exitAlertProps} />
    </div>
  );
}
