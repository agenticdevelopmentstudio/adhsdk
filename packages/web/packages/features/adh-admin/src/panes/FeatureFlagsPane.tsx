"use client";

import {
  createElement,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type FormEvent,
  type ReactElement,
  type ReactNode,
} from "react";
import { useRouter } from "next/navigation";
import { Pencil, Plus, ToggleLeft, ToggleRight, Trash2 } from "lucide-react";
import {
  HUB_ECOSYSTEM_ID,
  OPERATOR_ECOSYSTEM_ID,
  useAdminFlags,
  useOperatorFlags,
  useCreateFlag,
  useCreateHubFlag,
  useUpdateFlag,
  useDeleteFlag,
  flagRef,
  type FeatureFlag,
  type FlagScope,
  type UpdateFlagBody,
} from "@adh-sdk/adh-admin-api/admin";
import {
  duplicateFlagKeyMessage,
  flagFormBlockedReason,
  isFlagFormDirty,
  FLAG_KEY_REQUIRED_MESSAGE,
} from "@adh-sdk/adh/settings-dialogs";
import { useAction } from "@adh-sdk/ui/hooks/useAction";
import { Badge } from "@adh-sdk/ui/components/badge";
import { Input } from "@adh-sdk/ui/components/input";
import { Button } from "@adh-sdk/ui/components/button";
import { Checkbox } from "@adh-sdk/ui/components/checkbox";
import { Label } from "@adh-sdk/ui/components/label";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from "@adh-sdk/ui/components/dialog";
import { DialogActions } from "@adh-sdk/ui/components/dialog-actions";
import { UnsavedChangesGuard } from "@adh-sdk/ui/components/unsaved-changes-guard";
import { Field } from "@adh-sdk/ui/blocks/field";
import { ProgressModal } from "@adh-sdk/ui/blocks";
import { FeatureTitle } from "@adh-sdk/resource";
import {
  EditableList,
  TypeToConfirmDialog,
  useBatchRun,
  useEditableList,
  type EditableListColumn,
} from "../components/editable-list";

/**
 * Feature flags — the site-wide on/off toggles, and the five things an admin does to a set of them.
 *
 * Everything that acts lives in the BAR. This page used to edit in place: every row carried its
 * own enabled checkbox, two click-to-type cells and a commit/delete control, which is the model
 * the shared list replaces — a row's own checkbox beside the selection checkbox is two ticks that
 * mean different things in one column, and "turn these six off" was six separate commits instead
 * of one selection and one button. Nothing is per-row now: New and Edit open the same dialog, and
 * Enable, Disable and Delete each run over the selection.
 *
 * ONE pane, two pages. Admin Configuration mounts it with `scope="system"` and Hub Configuration
 * with `scope="hub"`; each creates the flags of its own scope only. The read is the same merged
 * list on both sides, because a key is unique across the two scopes and the dialog has to refuse a
 * key the other side holds.
 *
 * Admin Configuration also lists the admin site's own flags (the Operators ecosystem's: its
 * sign-in methods), beside the system flags, each row written through its own table's route by
 * {@link flagRef}. Hub Configuration never lists or reads them. They are outside the key
 * uniqueness above: `auth-email` is an admin site flag and a system flag at once.
 */

/** The two pages the pane is mounted on. An admin site flag is a row of the system page, never a
 *  page of its own. */
type PaneScope = Exclude<FlagScope, "admin">;

/** Module-level so the runs below aren't handed a new key on every render. */
const FLAGS_KEY = ["admin", "flags"];

/** The word an operator has to type to delete flags. Deliberately not a key and not the count. */
const DELETE_WORD = "delete";

/**
 * A flag's row identity: its KEY. Not its id — a hub flag is listed with `id: 0` (it has no system
 * serial), so every hub row shared one id and the list selected, toggled and keyed them as one.
 * Keys are unique across the system and hub flags (see the Feature Flags section of `api/admin.ts`).
 * An admin site flag can share its key with a system flag listed beside it, so its id is prefixed.
 */
const flagRowId = (flag: FeatureFlag): string =>
  flag.scope === "admin" ? `admin:${flag.key}` : flag.key;

/** The words the Table column shows on Admin Configuration's page: whose flag a row is. */
const TABLE_LABEL: Record<FlagScope, string> = {
  system: "System",
  admin: "Admin site",
  hub: "Hub",
};

/**
 * A flag's name wherever the pane names rows rather than lists them: a row's accessible name, the
 * Delete confirmation, and the Delete and Enable/Disable runs' progress labels. The system page
 * lists an admin site flag beside a system flag of the same key (`auth-email`), so an admin site
 * row carries the Table column's word for it; a bare key would name two rows at once.
 */
function flagLabel(flag: FeatureFlag): string {
  return flag.scope === "admin" ? `${flag.key} (${TABLE_LABEL.admin.toLowerCase()})` : flag.key;
}

/** The two words the State column sorts and filters by. */
function stateLabel(flag: FeatureFlag): string {
  return flag.enabled ? "Enabled" : "Disabled";
}

/** What an operator reads on each side. The scope is the pane's prop, never a control. */
const SCOPE_COPY: Record<PaneScope, { blurb: string; columnWidthsKey: string; emptyLabel: string }> = {
  system: {
    blurb:
      "System flags, which every site reads, and the admin site's own flags, which choose how operators sign in. The hub's own flags are in Hub Configuration.",
    // Unchanged from before the split, so an operator's saved column widths carry over.
    columnWidthsKey: "admin-feature-flags",
    emptyLabel: "No system or admin site flags yet.",
  },
  hub: {
    blurb:
      "The hub's own flags, read by the hub's apps. System flags, which every site reads, are in Admin Configuration.",
    columnWidthsKey: "hub-feature-flags",
    emptyLabel: "No hub flags yet.",
  },
};

/** The dialog's description, by the scope of the flag it creates or edits. */
const DIALOG_DESCRIPTION: Record<FlagScope, string> = {
  system: "A system flag: every site reads the same value.",
  hub: "A flag of the hub's own. Its key cannot be changed once it is created.",
  admin:
    "A flag of the admin site's own, read by its sign-in page. Its key cannot be changed, and the last sign-in method cannot be turned off.",
};

/**
 * The query the API button seeds. On Hub Configuration it is the read of the hub's flags and no
 * others. On Admin Configuration it is the system read only: the page's admin site rows come from
 * a second read, the Operators ecosystem's (`useOperatorFlags`), which the button holds no room
 * for, so the page names that read beside it ({@link AdminSiteReadNote}). A
 * function, not a table beside SCOPE_COPY, so the hub id is read when a pane renders rather than
 * when this module loads (FlagDialog's test mocks `@adh-sdk/adh-admin-api/admin` down to the hooks it calls).
 */
function apiQueryOf(scope: PaneScope): Record<string, string> {
  return scope === "hub" ? { ecosystem: HUB_ECOSYSTEM_ID } : { current: "true", scope: "system" };
}

/**
 * Where Admin Configuration's admin site rows are read from. The API button takes one endpoint
 * and shows the system read, which never returns these rows, so the page says which read does:
 * `useOperatorFlags`'s `GET /v1/feature_flags?ecosystem=<Operators ecosystem>`. Rendered, not a
 * module constant, for the same reason as {@link apiQueryOf}.
 */
function AdminSiteReadNote(): ReactElement {
  return (
    <p className="-mt-4 mb-6 max-w-2xl text-xs text-apt-text-muted">
      The API button shows the system read. The admin site's rows are read from{" "}
      <span className="font-mono">GET /v1/feature_flags?ecosystem={OPERATOR_ECOSYSTEM_ID}</span>.
    </p>
  );
}

export function FeatureFlagsPane({
  scope,
  help,
}: {
  scope: PaneScope;
  help?: ReactNode;
}): ReactElement {
  const router = useRouter();
  const flags = useAdminFlags();
  const data = flags.data;
  // The admin site's flags, on Admin Configuration's page only: the hub's page never asks for them.
  const listsAdminFlags = scope === "system";
  const adminFlags = useOperatorFlags(listsAdminFlags);
  const isLoading = flags.isLoading || (listsAdminFlags && adminFlags.isLoading);
  const error = flags.error ?? (listsAdminFlags ? adminFlags.error : null);
  const copy = SCOPE_COPY[scope];
  // This side's rows. An equality, so a row carrying neither scope is listed by neither pane; the
  // system page adds the admin site's rows once both reads are in.
  const rows = useMemo(() => {
    const own = data?.filter((flag) => flag.scope === scope);
    if (!listsAdminFlags || own === undefined) return own;
    return adminFlags.data === undefined ? undefined : [...own, ...adminFlags.data];
  }, [data, scope, listsAdminFlags, adminFlags.data]);
  const updateFlag = useUpdateFlag();
  const deleteFlag = useDeleteFlag();

  /**
   * The dialog's target and whether it is showing. The target OUTLIVES a close: the dialog stays
   * mounted under the same key, so a draft typed and then cancelled is still there when the same row
   * (or New) is reopened. `generation` moves only on a successful save, which is what clears a draft.
   */
  const [dialog, setDialog] = useState<{ flag: FeatureFlag | null; open: boolean; generation: number }>(
    { flag: null, open: false, generation: 0 },
  );
  const openDialog = (flag: FeatureFlag | null) =>
    setDialog((d) => ({ flag, open: true, generation: d.generation }));
  const [dialogDirty, setDialogDirty] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);

  const toggleRun = useBatchRun({ invalidateKey: FLAGS_KEY, successMessage: "saved" });
  const deleteRun = useBatchRun({ invalidateKey: FLAGS_KEY, successMessage: "deleted" });

  const columns = useMemo<EditableListColumn<FeatureFlag>[]>(
    () => [
      ...(listsAdminFlags
        ? [
            {
              key: "table",
              header: "Table",
              width: "8rem",
              // Whose flag a row is, so `auth-email` the system flag and `auth-email` the admin
              // site's sign-in method are two rows an operator can tell apart.
              value: (flag: FeatureFlag) => TABLE_LABEL[flag.scope],
              searchable: false,
              render: (flag: FeatureFlag) => (
                <span className="text-sm text-apt-text-muted">{TABLE_LABEL[flag.scope]}</span>
              ),
            },
          ]
        : []),
      {
        key: "key",
        header: "Key",
        // No fixed width: the table measures this column and locks it to its widest cell, so the
        // longest key always shows in full. A hard-coded width can't do that — keys grow, and
        // `mono` is a THEME font, so the same 20 characters are a different number of pixels in
        // each theme.
        value: (flag) => flag.key,
        render: (flag) => <span className="font-mono text-sm text-apt-text">{flag.key}</span>,
      },
      {
        key: "description",
        header: "Description",
        // minmax(0,1fr): takes the remaining width but may shrink, so a long description
        // truncates rather than pushing the State column off the end.
        width: "minmax(0,1fr)",
        value: (flag) => flag.description ?? "",
        render: (flag) => (
          <span className="block truncate text-sm text-apt-text-muted" title={flag.description}>
            {flag.description || "—"}
          </span>
        ),
      },
      {
        key: "enabled",
        header: "State",
        width: "7rem",
        // Sorted by the WORDS, so the column sorts into two blocks rather than by a boolean nobody
        // can read. NOT searched: the box says "Key or description", and a state word matched
        // inside it ("enabled", "disabled") turned a search for one key fragment into every row
        // in that state. The State facet is the filter for state.
        value: stateLabel,
        searchable: false,
        render: (flag) => (
          <Badge variant={flag.enabled ? "success" : "neutral"}>{stateLabel(flag)}</Badge>
        ),
      },
    ],
    [listsAdminFlags],
  );

  const facets = useMemo(
    () => [
      { id: "state", label: "State", valuesOf: (flag: FeatureFlag) => [stateLabel(flag)] },
      ...(listsAdminFlags
        ? [{ id: "table", label: "Table", valuesOf: (flag: FeatureFlag) => [TABLE_LABEL[flag.scope]] }]
        : []),
    ],
    [listsAdminFlags],
  );

  const list = useEditableList<FeatureFlag>({
    rows,
    getRowId: flagRowId,
    columns,
    facets,
    initialSort: { key: "key", dir: "asc" },
  });

  const selected = list.selectedRows;
  // From the UNFILTERED read, not the list's rows: a key is unique across both scopes, so the
  // dialog has to refuse one the other side holds, which this side's rows never show. The admin
  // site's keys are not in it: they are their own table's, and may repeat a system key.
  const allKeys = useMemo(() => (data ?? []).map((f) => f.key), [data]);

  /**
   * Set `enabled` across the selection, skipping the rows that already hold that value.
   *
   * Skipping is not an optimisation: a run reporting that it "saved" nine flags when it changed
   * two states a number the operator cannot act on, and each no-op PUT is a real write to a table
   * every app on the site reads.
   */
  const setEnabled = (enabled: boolean) => {
    const changing = selected.filter((flag) => flag.enabled !== enabled);
    // Each item carries its own write address: a system flag goes to its serial id, a hub or admin
    // site flag to its ecosystem's route by key. One item per selected row, so one write per flag.
    // A write the backend refuses (the admin site's last sign-in method) halts the run on the
    // backend's message, and the run's re-read leaves the row as it is in the table: still on.
    const refs = new Map(changing.map((flag) => [flagRowId(flag), flagRef(flag)] as const));
    void toggleRun.run(
      changing.map((flag) => ({ id: flagRowId(flag), label: flagLabel(flag) })),
      (item) => updateFlag.mutateAsync({ ref: refs.get(item.id)!, changes: { enabled } }),
    );
  };

  /** Would this button change anything? A button that can only write no-ops is a dead button. */
  const wouldChange = (enabled: boolean) => selected.some((flag) => flag.enabled !== enabled);

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle
        title="Feature Flags"
        api={{ method: "GET", path: "/v1/feature_flags", pathValues: {}, queryValues: apiQueryOf(scope), title: "Feature flags API" }}
        help={help}
      />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col overflow-y-auto px-6 pb-8 pt-2">
        <p className="mb-6 max-w-2xl text-sm text-apt-text-muted">
          {copy.blurb}
        </p>
        {listsAdminFlags && <AdminSiteReadNote />}

        <EditableList<FeatureFlag>
          list={list}
          ariaLabel="Feature flags"
          loading={isLoading}
          error={error}
          errorTitle="Couldn't load feature flags"
          columnWidthsKey={copy.columnWidthsKey}
          // An admin site flag can share its key with a system flag, so its row says whose it is.
          describeRow={flagLabel}
          searchPlaceholder="Key or description"
          emptyLabel={copy.emptyLabel}
          emptyFilteredLabel="No flags match these filters."
          actions={
            <>
              <Button size="sm" variant="ghost" onClick={() => openDialog(null)}>
                <Plus data-icon="inline-start" />
                New Feature Flag
              </Button>
              {/* Edit takes exactly one row, and says so by being dead for any other count: the
                  dialog shows one key and one description, and there is no honest way to point it at
                  four. Every action that DOES generalise across a selection is a button of its
                  own. */}
              <Button
                size="sm"
                variant="ghost"
                disabled={selected.length !== 1}
                onClick={() => openDialog(selected[0]!)}
              >
                <Pencil data-icon="inline-start" />
                Edit
              </Button>
              <Button
                size="sm"
                variant="ghost"
                disabled={!wouldChange(true)}
                onClick={() => setEnabled(true)}
              >
                <ToggleRight data-icon="inline-start" />
                Enable
              </Button>
              <Button
                size="sm"
                variant="ghost"
                disabled={!wouldChange(false)}
                onClick={() => setEnabled(false)}
              >
                <ToggleLeft data-icon="inline-start" />
                Disable
              </Button>
              <Button
                size="sm"
                variant="destructive-ghost"
                disabled={selected.length === 0}
                onClick={() => setConfirmDelete(true)}
              >
                <Trash2 data-icon="inline-start" />
                Delete
              </Button>
            </>
          }
        />

        {/* ── Delete ─────────────────────────────────────────────────────────
            Typed, not clicked. A flag is read by every app on the site, so deleting one changes code
            paths nobody on this page can see. The word is typed once for the whole selection, and
            the keys are named in the description because those are what have to be read. */}
        <TypeToConfirmDialog
          open={confirmDelete}
          title={selected.length === 1 ? "Delete this flag?" : `Delete ${selected.length} flags?`}
          description={
            <>
              Permanently deletes{" "}
              <span className="font-mono text-apt-text">{selected.map(flagLabel).join(", ")}</span>
              . Anything still reading a deleted flag falls back to its own default.
            </>
          }
          confirmValue={DELETE_WORD}
          valueNoun="word"
          confirmLabel="Delete"
          onCancel={() => setConfirmDelete(false)}
          onConfirm={() => {
            setConfirmDelete(false);
            const refs = new Map(selected.map((flag) => [flagRowId(flag), flagRef(flag)] as const));
            void deleteRun.run(
              selected.map((flag) => ({ id: flagRowId(flag), label: flagLabel(flag) })),
              (item) => deleteFlag.mutateAsync(refs.get(item.id)!),
            );
          }}
        />

        <ProgressModal
          open={deleteRun.state.running || deleteRun.state.finished}
          title="Deleting flags"
          description="Each flag is deleted on its own; a failure leaves the earlier deletions in place."
          total={deleteRun.state.total}
          done={deleteRun.state.done}
          currentLabel={deleteRun.state.currentLabel}
          error={deleteRun.state.error}
          results={deleteRun.state.results}
          finished={deleteRun.state.finished}
          onContinue={deleteRun.continueRun}
          onStop={deleteRun.stop}
          onClose={() => {
            deleteRun.reset();
            list.clearSelection();
          }}
        />

        <ProgressModal
          open={toggleRun.state.running || toggleRun.state.finished}
          title="Saving flags"
          description="A flag already in the requested state is left alone."
          total={toggleRun.state.total}
          done={toggleRun.state.done}
          currentLabel={toggleRun.state.currentLabel}
          error={toggleRun.state.error}
          results={toggleRun.state.results}
          finished={toggleRun.state.finished}
          onContinue={toggleRun.continueRun}
          onStop={toggleRun.stop}
          onClose={() => toggleRun.reset()}
        />

        {/* Leaving the page loses a half-typed flag — the only draft this page still holds now that
            the rows themselves are no longer editable. Same-origin hops navigate client-side. */}
        <UnsavedChangesGuard when={dialogDirty} onNavigate={(href) => router.push(href)} />

        <FlagDialog
          // Keyed by the row it is pointed at (kept while closed) and the save generation, so aiming
          // the dialog at a different flag, or saving, rebuilds its state; closing and reopening the
          // same target keeps the draft.
          key={`${dialog.flag ? `edit:${flagRowId(dialog.flag)}` : "new"}#${dialog.generation}`}
          open={dialog.open}
          scope={scope}
          flag={dialog.flag}
          existingKeys={allKeys}
          onClose={() => setDialog((d) => ({ ...d, open: false }))}
          onSaved={({ previousKey, key }) => {
            setDialog((d) => ({ flag: null, open: false, generation: d.generation + 1 }));
            // A row's identity is its key, so a rename is a new row id. Edit opens only on a
            // one-row selection — this row — so carry that selection to the new key rather than let
            // the list prune it as a row that vanished.
            if (previousKey !== null && previousKey !== key) {
              list.setSelectedIds((prev) => {
                const next = new Set(prev);
                next.delete(previousKey);
                next.add(key);
                return next;
              });
            }
          }}
          onDirtyChange={setDialogDirty}
        />
      </div>
    </div>
  );
}

/** One side's page as a standalone pane: the pane pinned to that scope. */
function pinnedToScope(scope: PaneScope, name: string): (props: { help?: ReactNode }) => ReactElement {
  const Pane = ({ help }: { help?: ReactNode }): ReactElement =>
    createElement(FeatureFlagsPane, { scope, help });
  Pane.displayName = name;
  return Pane;
}

/** Admin Configuration's Feature Flags: the system flags and the admin site's own. */
export const AdminFeatureFlagsPane = pinnedToScope("system", "AdminFeatureFlagsPane");

/** Hub Configuration's Feature Flags: the hub ecosystem's own flags. */
export const HubFeatureFlagsPane = pinnedToScope("hub", "HubFeatureFlagsPane");

// Exported (not just used locally) so a test can render it in isolation and `vi.mock` the
// `useCreateFlag`/`useCreateHubFlag`/`useUpdateFlag` module boundary — see `FlagDialog.test.tsx`.
export function FlagDialog({
  open,
  scope,
  flag,
  existingKeys,
  onClose,
  onSaved,
  onDirtyChange,
}: {
  open: boolean;
  /**
   * The scope a NEW flag is created in: the mounting pane's own. Not something the dialog shows or
   * lets an operator set. An edit ignores it and writes through the row's own scope (`flagRef`).
   */
  scope: PaneScope;
  /** The row being edited, or `null` to create one. */
  flag: FeatureFlag | null;
  /** Every key of BOTH scopes (a key is unique across them) — the edited row's own is dropped below. */
  existingKeys: string[];
  onClose: () => void;
  /**
   * Called after a successful save, before `onClose`: the page discards the saved draft and, for a
   * rename, re-points the selection. `previousKey` is `null` for a create.
   */
  onSaved?: (saved: { previousKey: string | null; key: string }) => void;
  /** Reports whether the form holds unsaved input, so the page's guard covers it. */
  onDirtyChange: (dirty: boolean) => void;
}) {
  const createSystemFlag = useCreateFlag();
  const createHubFlag = useCreateHubFlag();
  // Both hooks are called (hooks can't be conditional); the pane's scope picks the one that writes.
  const createFlag = scope === "hub" ? createHubFlag : createSystemFlag;
  const updateFlag = useUpdateFlag();
  const save = useAction();

  const initial = useMemo(
    () => ({
      key: flag?.key ?? "",
      description: flag?.description ?? "",
      enabled: flag?.enabled ?? false,
    }),
    [flag],
  );

  const [key, setKey] = useState(initial.key);
  const [description, setDescription] = useState(initial.description);
  const [enabled, setEnabled] = useState(initial.enabled);
  const formRef = useRef<HTMLFormElement>(null);
  // Focus when the input ATTACHES (dialog open) — the autoFocus prop is banned by
  // jsx-a11y/no-autofocus; a stable callback ref never re-steals focus on re-render.
  const focusOnAttach = useCallback((el: HTMLInputElement | null) => {
    el?.focus();
  }, []);
  // A hub or admin site flag lives in an ecosystem's table, whose route keeps the key immutable —
  // so its key input is locked, exactly as the per-ecosystem pane's edit dialog locks it.
  const keyLocked = flag?.scope === "hub" || flag?.scope === "admin";

  // Every key EXCEPT this row's own: a flag is not a collision with itself, and counting it would
  // grey Save out on an untouched form and blame a name the operator never typed.
  const otherKeys = useMemo(
    () => existingKeys.filter((k) => k !== flag?.key),
    [existingKeys, flag],
  );

  const form = { key, description, enabled };
  const dirty = isFlagFormDirty(form, initial);
  // Reported whether or not the dialog is OPEN. Closing keeps the draft, so a shut dialog holding
  // unsaved input is exactly the case the navigation guard exists for — gating on `open` would let
  // the operator walk away from typed values the moment they pressed Cancel.
  useEffect(() => onDirtyChange(dirty), [dirty, onDirtyChange]);
  // Why Save can't fire (null = nothing blocking). `editingMode` in the shared gate means "the key
  // is FIXED, so there is nothing to check", which describes hub's edit dialog, where the key
  // input is disabled. THIS dialog keeps the key editable in both modes — renaming a system flag
  // is something the admin page has always been able to do — so the blank and collision checks
  // apply throughout, against the OTHER rows' keys.
  // A locked key is the hub dialog's case: nothing to check, so `editingMode` follows the lock.
  const blockedReason = flagFormBlockedReason(form, {
    editingMode: keyLocked,
    existingKeys: otherKeys,
  });
  const canSave = dirty && blockedReason === null;

  // Closing keeps the typed draft (the page keeps this dialog mounted under the same key while it is
  // shut), so reopening the same row restores it; only a successful save clears it (`onSaved`, which
  // moves the page's key). Blocked mid-save.
  function close() {
    if (save.busy) return;
    onClose();
  }

  function handleSubmit(e: FormEvent) {
    e.preventDefault();
    void save.run(async () => {
      // Both throws are captured by useAction. They mirror `blockedReason` exactly (same source),
      // so the sentence beside the disabled Save is the one a click would have produced.
      const trimmedKey = key.trim();
      if (!trimmedKey) throw new Error(FLAG_KEY_REQUIRED_MESSAGE);
      if (otherKeys.includes(trimmedKey)) throw new Error(duplicateFlagKeyMessage(trimmedKey));

      if (flag) {
        // Only what CHANGED. The PUT is a patch, so sending every field would write back a
        // description someone else edited while this dialog sat open.
        const changes: UpdateFlagBody = {};
        if (trimmedKey !== initial.key) changes.key = trimmedKey;
        if (description.trim() !== initial.description.trim()) {
          changes.description = description.trim();
        }
        if (enabled !== initial.enabled) changes.enabled = enabled;
        await updateFlag.mutateAsync({ ref: flagRef(flag), changes });
      } else {
        await createFlag.mutateAsync({
          key: trimmedKey,
          enabled,
          description: description.trim() || undefined,
        });
      }
      onSaved?.({ previousKey: flag?.key ?? null, key: trimmedKey });
      onClose();
    });
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && close()}>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{flag ? "Edit feature flag" : "New feature flag"}</DialogTitle>
          <DialogDescription>
            {DIALOG_DESCRIPTION[flag?.scope ?? scope]}
          </DialogDescription>
        </DialogHeader>
        <form ref={formRef} onSubmit={handleSubmit} className="flex flex-col gap-4">
          <Field label="Feature flag" error={save.error}>
            <Input
              placeholder="e.g. ui-dark-mode"
              value={key}
              onChange={(e) => setKey(e.target.value)}
              className="font-mono"
              disabled={keyLocked}
              // A disabled input can't take focus, so a hub flag's dialog focuses Description.
              ref={keyLocked ? undefined : focusOnAttach}
            />
          </Field>
          <Field label="Description">
            <Input
              placeholder="What does this flag gate? (optional)"
              ref={keyLocked ? focusOnAttach : undefined}
              value={description}
              onChange={(e) => setDescription(e.target.value)}
            />
          </Field>
          <Label htmlFor="flag-dialog-enabled" className="font-normal">
            <Checkbox
              id="flag-dialog-enabled"
              checked={enabled}
              onCheckedChange={(checked) => setEnabled(checked === true)}
            />{" "}
            Enabled
          </Label>
          {/* Why Save is grey — shown from the FIRST frame, not gated on `dirty`. A create opens
              already blocked, on a requirement ("a key is required") that is precisely what the
              user came here to supply, so stating it up front is instruction rather than scolding;
              without it the dialog opens on a dead Save with nothing explaining it. Suppressed
              while `save.error` is showing so the two never argue. */}
          {!save.error && blockedReason && (
            <p className="text-sm text-apt-text-muted" role="status">
              {blockedReason}
            </p>
          )}
          {/* A submit button is what lets Enter submit a multi-input form; hidden because the
              visible confirm lives in DialogActions and calls form.requestSubmit(). Both paths run
              handleSubmit. It must carry the same disabled state as the visible confirm — being
              the form's implicit default button, Enter in any text field submits THIS button
              regardless of `hidden`/`display:none`; only `disabled` stops it. That includes
              `save.busy`: DialogActions drops the visible confirm while saving, leaving THIS the
              only reachable submit path, so without the busy term Enter mid-save fires a second
              write. */}
          <button
            type="submit"
            className="hidden"
            aria-hidden
            tabIndex={-1}
            disabled={!canSave || save.busy}
          />
        </form>
        <DialogActions
          cancelLabel="Cancel"
          onCancel={close}
          confirmLabel="Save"
          onConfirm={() => formRef.current?.requestSubmit()}
          busy={save.busy}
          confirmDisabled={!canSave}
          focusOnMount={false}
        />
      </DialogContent>
    </Dialog>
  );
}
