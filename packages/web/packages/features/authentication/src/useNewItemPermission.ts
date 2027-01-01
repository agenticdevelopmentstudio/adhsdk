"use client";

import { useCallback } from "react";
import { revalidateResources, useResourceList } from "@adh-sdk/data";
import { bucketItemsApi, type BucketItem, type NewItemPermission } from "@adh-sdk/data/security";
import { parseCrud } from "@adh-sdk/ui/components/crud";

const newItemsKey = (bucketId: string, typeId: string | null) =>
  `bucket:${bucketId}:new-items:${typeId ?? ""}`;
const itemsKey = (bucketId: string, typeId: string) => `bucket:${bucketId}:items:${typeId}`;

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
export type NewItems = ReturnType<typeof useNewItemPermission>;

/**
 * The items of one type as the caller sees them, with what new ones get. `items` is null while they are read,
 * and none where the bucket holds no items or the caller holds nothing there. Somebody who may not read them (no R)
 * gets their own and the ones they placed, to close or take out. `holds` is what the caller holds there.
 */
export function useBucketItems(bucketId: string, typeId: string) {
  const newItems = useNewItemPermission(bucketId, typeId);
  const yours = newItems.value?.yours ?? "";
  const load = useCallback(
    async () => (yours ? bucketItemsApi.list(bucketId, typeId) : []),
    [bucketId, typeId, yours],
  );
  const { items, reload, error } = useResourceList<BucketItem>(
    `${itemsKey(bucketId, typeId)}:${yours}`,
    load,
  );
  return { newItems, most: newItems.value?.permission ?? "", holds: parseCrud(yours), items, reload, error };
}
