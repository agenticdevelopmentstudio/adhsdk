"use client";

import { useCallback, useState } from "react";

import { useResourceList } from "@adh-sdk/data";
import { bucketItemsApi, type BucketItem } from "@adh-sdk/data/security";
import { Field, FieldGroup } from "@adh-sdk/ui/blocks";
import { Button } from "@adh-sdk/ui/components/button";
import {
  clampToParent,
  eitherAllows,
  formatCrud,
  parseCrud,
  type Crud,
} from "@adh-sdk/ui/components/crud";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { Input } from "@adh-sdk/ui/components/input";
import { List, ListItem } from "@adh-sdk/ui/components/list";
import { PermissionToggles } from "@adh-sdk/ui/components/permission-toggles";
import { Select } from "@adh-sdk/ui/components/select";
import { itemsKey, useNewItemPermission } from "./useNewItemPermission";

/**
 * What an item being added allows: what new items get, or less. A letter new items do not get is not
 * offered. `value` null means "what new items get", so an item nobody narrowed takes it as it is when the
 * item is added.
 */
export function NewItemPermissionChoice({
  most,
  value,
  disabled,
  onChange,
}: {
  /** What new items get, as the backend's letters. */
  most: string;
  value: string | null;
  disabled?: boolean;
  onChange: (next: string) => void;
}) {
  const ceiling = parseCrud(most);
  return (
    <Field
      label="People on the bucket may"
      hint={
        most
          ? "Allow less if you like. With nothing on, only you see it here."
          : "This bucket gives new items nothing, so only you will see it here."
      }
    >
      <PermissionToggles
        label="What this item allows"
        value={value === null ? ceiling : parseCrud(value)}
        parent={ceiling}
        hideBlocked
        disabled={disabled}
        onChange={(next: Crud) => onChange(formatCrud(next))}
      />
    </Field>
  );
}

/**
 * The items people have put in a bucket's type, each with what it allows. Its owner, and nobody else,
 * makes that less, or more up to what new items get now; whoever put it there, its owner, or somebody with D
 * takes it out, which leaves the row itself alone. And the caller puts rows of their own in. Draws nothing
 * where a bucket holds no items (an ecosystem somebody owns).
 */
export function BucketItemsPanel({
  bucketId,
  typeId,
  labelOf,
  candidates,
}: {
  bucketId: string;
  typeId: string;
  /** What a row is called, where the screen knows it; else its id is shown. */
  labelOf?: (rowId: string) => string | undefined;
  /** The caller's own rows to pick from. Without them a row is named by its id. */
  candidates?: { id: string; label: string }[];
}) {
  const newItems = useNewItemPermission(bucketId, typeId);
  const most = newItems.value?.permission ?? "";
  const holds = parseCrud(newItems.value?.yours ?? "");
  const load = useCallback(
    async () => (newItems.value && holds.read ? bucketItemsApi.list(bucketId, typeId) : []),
    // `yours` in place of `holds`, which is a new object on every render.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [bucketId, typeId, newItems.value === null, newItems.value?.yours],
  );
  const { items, reload, error: loadError } = useResourceList<BucketItem>(
    `${itemsKey(bucketId, typeId)}:${newItems.value?.yours ?? ""}`,
    load,
  );
  const [adding, setAdding] = useState("");
  const [allowing, setAllowing] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  if (!newItems.value) return newItems.error ? <ErrorText error={newItems.error} /> : null;

  async function run(change: () => Promise<unknown>) {
    setBusy(true);
    setError(null);
    try {
      await change();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to save.");
      setBusy(false);
      return false;
    }
    // The change has landed: a failed re-read is the list's own error.
    await reload().catch(() => {});
    setBusy(false);
    return true;
  }

  const name = (id: string) => labelOf?.(id) ?? id;
  const there = new Set((items ?? []).map((i) => i.id));
  const pickable = candidates?.filter((c) => !there.has(c.id));

  return (
    <FieldGroup title="Shared in this bucket">
      <ErrorText error={error ?? loadError} />
      {items === null ? (
        <p className="text-sm text-apt-text-muted">Loading…</p>
      ) : items.length === 0 ? (
        <EmptyState title="Nothing is shared here yet." />
      ) : (
        <List>
          {items.map((item) => {
            const has = parseCrud(item.permission);
            return (
              <ListItem key={item.id} className="flex-wrap justify-between gap-3">
                <span className="flex min-w-0 flex-col">
                  <span className="truncate text-sm text-apt-text">{name(item.id)}</span>
                  <span className="text-xs text-apt-text-muted">
                    {item.mine ? "Yours" : "Somebody else’s"}
                    {item.byKind ? ", shared with its kind" : ""}
                  </span>
                </span>
                <span className="flex items-center gap-2">
                  <PermissionToggles
                    label={`What ${name(item.id)} allows`}
                    value={has}
                    // Up to what new items get now; what it has already may stay.
                    parent={item.mine ? eitherAllows(parseCrud(most), has) : undefined}
                    hideBlocked={item.mine}
                    disabled={!item.mine || busy}
                    onChange={(next) =>
                      void run(() =>
                        bucketItemsApi.setPermission(bucketId, typeId, item.id, formatCrud(next)),
                      )
                    }
                  />
                  {(item.mine || item.placedByMe || holds.delete) && (
                    <Button
                      type="button"
                      variant="ghost"
                      size="sm"
                      disabled={busy}
                      onClick={() => void run(() => bucketItemsApi.takeOut(bucketId, typeId, item.id))}
                      aria-label={`Take ${name(item.id)} out of the bucket`}
                    >
                      Take out
                    </Button>
                  )}
                </span>
              </ListItem>
            );
          })}
        </List>
      )}

      {holds.create && (
        <div className="flex flex-wrap items-end gap-3">
          <Field label="Share one of yours">
            {pickable ? (
              <Select value={adding} disabled={busy} onChange={(e) => setAdding(e.target.value)}>
                <option value="">Select…</option>
                {pickable.map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.label}
                  </option>
                ))}
              </Select>
            ) : (
              <Input
                value={adding}
                placeholder="row id"
                maxLength={36}
                disabled={busy}
                onChange={(e) => setAdding(e.target.value)}
              />
            )}
          </Field>
          <NewItemPermissionChoice
            most={most}
            value={allowing === null ? null : formatCrud(clampToParent(parseCrud(allowing), parseCrud(most)))}
            disabled={busy}
            onChange={setAllowing}
          />
          <Button
            type="button"
            variant="outline"
            size="sm"
            disabled={busy || !adding.trim()}
            onClick={async () => {
              const done = await run(() =>
                bucketItemsApi.place(bucketId, typeId, adding.trim(), allowing ?? undefined),
              );
              if (!done) return;
              setAdding("");
              setAllowing(null);
            }}
          >
            Share
          </Button>
        </div>
      )}
    </FieldGroup>
  );
}
