"use client";

import { useCallback } from "react";
import { revalidateResources, useResourceList } from "@adh-sdk/data";
import { bucketItemsApi, type NewItemPermission } from "@adh-sdk/data/security";

const newItemsKey = (bucketId: string, typeId: string | null) =>
  `bucket:${bucketId}:new-items:${typeId ?? ""}`;
export const itemsKey = (bucketId: string, typeId: string) => `bucket:${bucketId}:items:${typeId}`;

/** Read again what new items get, everywhere it shows: a type takes it from its bucket, and a bucket from the
 *  one above. */
export function revalidateNewItems() {
  revalidateResources((key) => /^bucket:.*:new-items:/.test(key));
}

/** Read again the items of one type, after a row was put in it by another door. */
export function revalidateBucketItems(bucketId: string, typeId: string) {
  revalidateResources((key) => key.startsWith(itemsKey(bucketId, typeId)));
}

/**
 * What a bucket, or one type of it, gives new items. `value` is undefined while it is read, and null
 * where a bucket holds no items (an ecosystem somebody owns, whose types cover their tables), so a
 * screen draws nothing about items there. With no `bucketId` it is null, and nothing is asked.
 */
export function useNewItemPermission(bucketId: string, typeId: string | null) {
  const load = useCallback(async () => {
    if (!bucketId) return [];
    const said = await bucketItemsApi.newItems(bucketId, typeId);
    return said ? [{ id: "new-items", ...said }] : [];
  }, [bucketId, typeId]);
  const { items, reload, error } = useResourceList<NewItemPermission & { id: string }>(
    newItemsKey(bucketId, typeId),
    load,
  );
  const value: NewItemPermission | null | undefined = items === null ? undefined : (items[0] ?? null);
  return { value, reload, error };
}
