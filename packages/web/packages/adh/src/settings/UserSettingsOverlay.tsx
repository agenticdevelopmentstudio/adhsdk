"use client";

import { useState, type ReactElement } from "react";

import {
  Dialog,
  DialogContent,
  DialogTitle,
} from "@adh-sdk/ui/components/dialog";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { UnsavedChangesAlert } from "@adh-sdk/ui/components/unsaved-changes-alert";
import { useExitGate } from "@adh-sdk/ui/hooks/useExitGate";
import { SettingsLayout } from "@adh-sdk/account";
import { SettingsDirtyProvider, useSettingsDirty } from "@adh-sdk/resource";
// The react-query runtime every panel below fetches through, mounted HERE rather than in
// settings-overlay.tsx for two independent reasons. (1) Bundle: that module is the
// always-loaded barrel, so a static `@adh-sdk/data/query` import there puts
// react-query in the eager graph of every page of ~45 sites, for a dialog a signed-out
// visitor cannot open — the same cost the lazy() split exists to avoid. This entry is the
// lazy chunk, so the import is paid on first open only. (2) Correctness: there it was a
// SIBLING of the app's children, not an ancestor, so ToolkitQueryProvider's
// already-mounted check (data/src/query/index.tsx) could never see a host's provider and
// every site that mounts one inside its own tree got a second client — the exact
// two-caches-one-subtree trap that check was added to close. Wrapping the overlay makes it
// a real ancestor of the panels and a real descendant of the host's shell provider.
import { ToolkitQueryProvider } from "@adh-sdk/data/query";
import { useSettingsTopics, visibleTopicId } from "./registry";
// Package path, not "./topics": this is the same specifier a Server Component outside this
// package must use to reach these exports without going through the "use client"-tainted
// settings/index barrel — using it here too keeps one documented route, in and out of the
// package. See topics.ts's and settings/index.ts's own header comments.
import { DEFAULT_SETTINGS_TOPIC, type SettingsTopicId } from "@adh-sdk/adh/settings/topics";

/**
 * The settings sections, ONCE: which section is chosen, which is shown, the unsaved-changes gate,
 * the guard against "navigating" to the section already shown, and the layout. Both surfaces
 * below are this and a frame around it: the dialog (UserSettingsOverlay) and the in-place view
 * (UserSettingsSections). It was two copies while the in-place view lived in the admin package,
 * and two copies of a gate are how two surfaces come to disagree about when to ask.
 *
 * Must be called under SettingsDirtyProvider and ToolkitQueryProvider: the registry's read of
 * which sections exist needs the client, and the gate needs the panels' dirty reports.
 *
 * `only` is the registry's allowlist (useSettingsTopics): absent, every section, as the dialog
 * shows them. Given, those sections alone, in the registry's order. The surface opens on the
 * default section while the rail holds it, else on the rail's first section: the first one the
 * registry BUILT, so neither the order the host wrote its list in nor a listed section the backend
 * hides (Support access with its switch off) can open it on a section the rail does not show.
 * A rail with nothing on it (an empty list, or a list whose every section the backend hides) is
 * never an empty pane either: the surface says so in one plain line instead of drawing the layout.
 */
function useSettingsSections({ only }: { only?: readonly SettingsTopicId[] } = {}): {
  /** The sections and the alert the gate raises, for the caller to place in its frame: a flex
   *  column of bounded height, which the sections fill. */
  sections: ReactElement;
  /** Run `action` now, or behind the unsaved-changes alert while a panel is dirty. A frame with
   *  an exit of its own (the dialog's close) sends it through here, so there is one alert. */
  attemptExit: (action: () => void) => void;
  /** Go back to the section opened first (the default, with no list; else the rail's first). */
  showDefault: () => void;
} {
  // Less any section the backend says is not there (Support access while its switch is off), and
  // less any the host did not list; in the registry's order.
  const topics = useSettingsTopics({ only });
  // The section opened first, read off the BUILT rail, the one place it is decided: the default
  // while the rail holds it (always, with no list), else the rail's first section. Not the host's
  // list: `only[0]` may be a section the registry hides, and the rail ignores the list's order.
  // Computed each render, so a section the backend hides later moves the opening section with it.
  // The default stands in only for an empty rail, which draws the empty state, not the layout.
  const opening: string = topics.some((t) => t.id === DEFAULT_SETTINGS_TOPIC)
    ? DEFAULT_SETTINGS_TOPIC
    : (topics[0]?.id ?? DEFAULT_SETTINGS_TOPIC);
  // The section the user chose; `null` until they choose one, and again after showDefault, so
  // "the section opened first" is the live answer above rather than one frozen at first render.
  const [topic, setTopic] = useState<string | null>(null);
  // A section hidden after it was chosen (its read answered 404) falls back to the opening section
  // rather than leaving the surface on an empty pane.
  const shown = visibleTopicId(topics, topic ?? opening, opening);
  const { isAnyDirty } = useSettingsDirty();
  // A section switch, or the frame's own exit, that the user must confirm because some panel is
  // dirty: one held action and one alert for all of them.
  const { attemptExit, exitAlertProps } = useExitGate({ isDirty: isAnyDirty });

  return {
    attemptExit,
    showDefault: () => setTopic(null),
    sections: (
      <>
        <div className="flex min-h-0 flex-1 flex-col">
          {topics.length === 0 ? (
            // Nothing on the rail: an empty list, or every listed section hidden by the backend.
            // An empty rail beside an empty pane reads as broken, so say there is nothing here.
            <div className="p-6" data-testid="settings-sections-empty">
              <EmptyState title="No settings here." />
            </div>
          ) : (
            <SettingsLayout
              topics={topics}
              activeId={shown}
              // The active row is still a live <button> in SettingsLayout, so guard against
              // gating a navigation that would not move: without this, clicking the section you
              // are already on with edits pending raises the unsaved-changes alert, and
              // choosing Discard throws the edits away to arrive exactly where you were.
              onNavigate={(t) => {
                if (t.id === shown) return;
                attemptExit(() => setTopic(t.id));
              }}
            />
          )}
        </div>
        <UnsavedChangesAlert {...exitAlertProps} />
      </>
    ),
  };
}

/**
 * The User Settings master-detail (Account / Subscription / Profile) shown as a
 * centered overlay over whatever route is underneath — opened by the header's
 * settings gear. Identical UI to hub's /settings, but section switching is in-place
 * (controlled state, not routing) so the underlying route is preserved.
 */
export function UserSettingsOverlay({
  open,
  onOpenChange,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}): ReactElement {
  return (
    <ToolkitQueryProvider>
      <SettingsDirtyProvider>
        <UserSettingsDialog open={open} onOpenChange={onOpenChange} />
      </SettingsDirtyProvider>
    </ToolkitQueryProvider>
  );
}

/**
 * The same sections drawn IN PLACE: no dialog, no title bar, filling the flex column they are put
 * in. For a host whose settings are a pane of a page (the admin console's /me/settings). The
 * sections, their order, the one opened first and the unsaved-changes gate are the dialog's,
 * because they are the same code (useSettingsSections); the chosen section is state, not an
 * address, as it is there.
 *
 * `sections` is an optional allowlist, for a host whose user owns only some of the sections (the
 * admin console's operator has no hub account, so it lists Appearance alone). Given, the rail
 * holds those sections in the registry's order, opening on the default when the rail holds it
 * and on the rail's first section otherwise (never a listed section the backend hides), and the
 * support-grants read is skipped unless Support access is listed. Absent, it is every section, exactly as the dialog shows them.
 *
 * It brings the providers the dialog brings, so it works with nothing above it. Nesting under a
 * host's ToolkitQueryProvider adds no second cache: that provider hands back the one client
 * (see data/src/query/index.tsx, "NESTING IS A NO-OP, NOT A SECOND CLIENT").
 *
 * Leaving the surface with edits pending is the host's to guard, and it needs nothing for it:
 * with no rail host above, SettingsDirtyProvider mounts the browser-level UnsavedChangesGuard,
 * which answers `confirmNavigation()` for any chrome that asks before it navigates or signs out.
 *
 * Exported from this entry, the lazy one, for the reason given at the foot of this file: a host
 * loads it with `lazy(() => import("@adh-sdk/adh/settings/UserSettingsOverlay"))`.
 */
export function UserSettingsSections(
  { sections }: { sections?: readonly SettingsTopicId[] } = {},
): ReactElement {
  return (
    <ToolkitQueryProvider>
      <SettingsDirtyProvider>
        <SectionsInPlace only={sections} />
      </SettingsDirtyProvider>
    </ToolkitQueryProvider>
  );
}

function SectionsInPlace({ only }: { only?: readonly SettingsTopicId[] }): ReactElement {
  const { sections } = useSettingsSections({ only });
  return (
    <div className="flex h-full min-h-0 flex-1 flex-col" data-testid="settings-sections">
      {sections}
    </div>
  );
}

function UserSettingsDialog({
  open,
  onOpenChange,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}): ReactElement {
  const { sections, attemptExit, showDefault } = useSettingsSections();
  // Every open starts on the default section, as it did when the whole subtree remounted per
  // open. Adjusted during render (React's documented "reset state when a prop changes"
  // pattern) rather than in an effect: an effect runs after paint, so the reopen would show
  // one frame of the previously-viewed section, and resetting on CLOSE instead would swap the
  // visible panel out from under the dialog's exit transition.
  const [openedWith, setOpenedWith] = useState(open);
  if (open !== openedWith) {
    setOpenedWith(open);
    if (open) showDefault();
  }

  // Escape / backdrop / the close button all route through here.
  function handleOpenChange(next: boolean): void {
    if (next) {
      onOpenChange(true);
      return;
    }
    attemptExit(() => onOpenChange(false));
  }

  return (
    <Dialog open={open} onOpenChange={handleOpenChange}>
      {/* A phone gets the whole screen: the shared dialog's `sheetOnPhone`, below Tailwind's
          `sm`. The desktop footprint's 1rem margin and `vh` height left the bottom of the
          dialog — and the Save bar in it — under iOS Safari's toolbar, since `vh` there is
          measured with the toolbar hidden; the sheet is `dvh`, the height actually visible,
          and it insets itself (and its ×) clear of the notch and the home indicator.
          From `sm` up, a large fixed footprint (capped to the viewport on small screens) so
          the dialog stays the same size across sections — switching panels never resizes it;
          each panel scrolls internally instead. Tall enough to show all subscription plans
          without scrolling on a typical desktop; still caps to the viewport on shorter screens.
          `sm:` classes, NOT an inline style (which this used to be, with its own copy of the
          phone sheet behind a JS `(max-width: 639px)` query): a style beats every class at
          every width, so it overrode the shared dialog wholesale. The `sm:` variants also beat
          the dialog's own narrow `w-[calc(100%-2rem)] max-w-md` by variant order in the
          stylesheet, not by how tailwind-merge happens to resolve the pair. */}
      <DialogContent
        sheetOnPhone
        className="flex flex-col gap-0 overflow-hidden p-0 sm:h-[min(56rem,calc(100dvh-2rem))] sm:max-h-[calc(100dvh-2rem)] sm:w-[min(72rem,calc(100vw-2rem))] sm:max-w-[min(72rem,calc(100vw-2rem))]"
      >
        <DialogTitle className="shrink-0 border-b border-apt-border px-6 py-3 font-mono text-sm tracking-wide text-apt-gold">
          User Settings
        </DialogTitle>
        {sections}
      </DialogContent>
    </Dialog>
  );
}

// This entry is the registry's ONE public route, and it is deliberately the lazy one.
// registry.tsx — and the ~3,000 LOC of panels it assembles — is reachable only from here:
// tsup bundles an entry's whole reachable graph regardless of what a downstream consumer
// ends up using, so an `export … from "./registry"` in settings/index.ts would bake every
// panel into the barrel every site's SettingsOverlayProvider always loads.
//
// settings/index.ts used to re-export these names FROM here, which sounds free and is not:
// a static re-export in an always-loaded barrel re-anchors this whole chunk in the eager
// graph of every consuming build, undoing the split (measured — see the comment in
// settings/index.ts). So the barrel no longer names them, and a host that renders the
// settings rail as a routed page rather than as the overlay — hub's /settings, the only one —
// imports "@adh-sdk/adh/settings/UserSettingsOverlay" itself. That host pays for the
// panel graph on the route whose entire purpose is the panel graph; nobody else pays at all.
// UserSettingsSections above is here for the same reason, and its one host (the admin
// console's Settings pane) reaches it through a lazy() import of this entry.
export { buildSettingsTopics, SettingsTab, useSettingsTopics, visibleTopicId } from "./registry";
export type { Topic } from "@adh-sdk/account";
