"use client";

import { useState } from "react";

import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { FieldGroup } from "@adh-sdk/ui/blocks";
import { bucketItemsApi, type NewItemPermission } from "@adh-sdk/data/security";
import { Button } from "@adh-sdk/ui/components/button";
import { formatCrud, parseCrud } from "@adh-sdk/ui/components/crud";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { List, ListItem } from "@adh-sdk/ui/components/list";
import { PermissionToggles } from "@adh-sdk/ui/components/permission-toggles";
import { revalidateNewItems, useNewItemPermission } from "./useNewItemPermission";

/** Where a permission that is not set on the row itself comes from. */
const FROM: Record<NewItemPermission["from"], string> = {
  bucket_type: "Set here",
  bucket: "From the bucket",
  parent: "From the bucket above",
  unset: "Not set: read only",
};

/**
 * What a bucket gives new items, and each of its types where one differs. What people put in the bucket
 * allows this or less, and items already there keep what they have. Whoever may change the bucket's
 * permissions sets it, to no more than they hold; anybody else reads it. Nothing is drawn for a bucket
 * that holds no items (an ecosystem somebody owns).
 */
export function NewItemsSection({
  bucketId,
  bucketTypes,
}: {
  bucketId: string;
  bucketTypes: { id: string; name: string }[];
}) {
  const bucket = useNewItemPermission(bucketId, null);
  if (bucket.value === null) return null;
  return (
    <FieldGroup title="New items">
      <p className="text-sm text-apt-text-muted">
        What a new item in this bucket allows the people on it, together with their grants. Whoever
        adds an item can allow less, never more. Items already there keep what they have.
      </p>
      <ErrorText error={bucket.error} />
      {bucket.value && (
        <List>
          <NewItemsRow name="Whole bucket" bucketId={bucketId} typeId={null} />
          {bucketTypes.map((t) => (
            <NewItemsRow key={t.id} name={t.name} bucketId={bucketId} typeId={t.id} />
          ))}
        </List>
      )}
    </FieldGroup>
  );
}

function NewItemsRow({
  name,
  bucketId,
  typeId,
}: {
  name: string;
  bucketId: string;
  typeId: string | null;
}) {
  const { value, reload, error: loadError } = useNewItemPermission(bucketId, typeId);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  if (!value) return loadError ? <ErrorText error={loadError} /> : null;
  const yours = parseCrud(value.yours);
  const may = yours.update;

  async function save(permission: string | null) {
    setBusy(true);
    setError(null);
    try {
      await bucketItemsApi.setNewItems(bucketId, typeId, permission);
    } catch (err) {
      reportUnexpectedAuthError(err, { feature: "bucket-access", step: "new-items" });
      setError(err instanceof Error ? err.message : "Failed to save.");
      setBusy(false);
      return;
    }
    // The save has landed: a failed re-read is the read's own error.
    await reload().catch(() => {});
    revalidateNewItems();
    setBusy(false);
  }

  return (
    <ListItem className="flex-wrap justify-between gap-3">
      <span className="flex min-w-0 flex-col">
        <span className="truncate text-sm text-apt-text">{name}</span>
        <span className="text-xs text-apt-text-muted">
          {value.own !== null ? (value.permission ? "Set here" : "Set here: nothing") : FROM[value.from]}
        </span>
      </span>
      <span className="flex items-center gap-2">
        <PermissionToggles
          label={`New items: ${name}`}
          value={parseCrud(value.permission)}
          // Nobody sets more than they hold themselves. Whoever may not set it sees it as it is.
          parent={may ? yours : undefined}
          disabled={!may || busy}
          onChange={(next) => void save(formatCrud(next))}
        />
        {may && value.own !== null && (
          <Button
            type="button"
            variant="ghost"
            size="sm"
            disabled={busy}
            onClick={() => void save(null)}
            aria-label={`Clear new items: ${name}`}
          >
            Clear
          </Button>
        )}
      </span>
      <ErrorText error={error ?? loadError} />
    </ListItem>
  );
}
