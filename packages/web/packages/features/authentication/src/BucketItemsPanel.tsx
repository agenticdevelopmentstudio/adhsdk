"use client";

import { useState } from "react";

import { bucketItemsApi } from "@adh-sdk/data/security";
import { Field, FieldGroup } from "@adh-sdk/ui/blocks";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { Input } from "@adh-sdk/ui/components/input";
import { List, ListItem } from "@adh-sdk/ui/components/list";
import { Select } from "@adh-sdk/ui/components/select";
import { ItemPermission, NewItemPermissionChoice } from "./ItemPermission";
import { useBucketItems } from "./useNewItemPermission";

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
  const { newItems, most, holds, items, reload, error: loadError } = useBucketItems(bucketId, typeId);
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
        <EmptyState title={holds.read ? "Nothing is shared here yet." : "You share nothing here yet."} />
      ) : (
        <List>
          {items.map((item) => (
            <ListItem key={item.id} className="flex-wrap justify-between gap-3">
              <span className="flex min-w-0 flex-col">
                <span className="truncate text-sm text-apt-text">{name(item.id)}</span>
                <span className="text-xs text-apt-text-muted">
                  {item.mine ? "Yours" : "Somebody else’s"}
                  {item.byKind ? ", shared with its kind" : ""}
                </span>
              </span>
              <span className="flex items-center gap-2">
                <ItemPermission
                  item={item}
                  name={name(item.id)}
                  most={most}
                  disabled={busy}
                  onChange={(permission) =>
                    void run(() => bucketItemsApi.setPermission(bucketId, typeId, item.id, permission))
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
          ))}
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
            value={allowing}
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
