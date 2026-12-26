// What people share through a bucket of the hub: the items put in one of its types, what each
// allows, and what the bucket gives new ones. In every other ecosystem a type covers its whole
// table and there are no items: the backend answers 409 `no_items_here`, which is `null` here.
//
//   GET/POST/DELETE /api/v1/buckets/{bucket}/new_item_permission            what new items get
//   GET/POST/DELETE /api/v1/data/{type}/new_item_permission?bucket=         the same for one type
//   GET             /api/v1/data/{type}/items?bucket=                       the items the caller sees
//   POST/DELETE     /api/v1/data/{type}/items/{row}                         put a row in, take it out
//   POST            /api/v1/data/{type}/items/{row}/permission              what an item allows
//
// Every rule is the backend's: an item allows no more than new items get, and its owner alone
// changes it.

import { authedJson, authedRequest, isConflict, listAllV1 } from "../http";
import { enc } from "../client-helpers";
import type { BucketItemWire, NewItemPermissionWire } from "./wire";

/** What a bucket, or one type of it, gives new items: comma-separated letters of C,R,U,D. */
export interface NewItemPermission {
  permission: string;
  /** Where it is set: the type, its bucket, a bucket above, or nowhere (read only). */
  from: "bucket_type" | "bucket" | "parent" | "unset";
  /** What is set on the very bucket or type asked about; null when nothing is. */
  own: string | null;
  /** What the caller holds there. With U they may set it, to no more than this. */
  yours: string;
}

/** A row in a bucket type. `id` is the row's own. */
export interface BucketItem {
  id: string;
  permission: string;
  /** The caller's own row, whose permission they alone change. */
  mine: boolean;
  placedByMe: boolean;
  /** There because the bucket's holder shares this kind of their own content. */
  byKind: boolean;
  placedAt: string | null;
}

const toItem = (w: BucketItemWire): BucketItem => ({
  id: w.id,
  permission: w.permission,
  mine: w.mine,
  placedByMe: w.placed_by_me,
  byKind: w.by_kind,
  placedAt: w.placed_at,
});
const toPermission = (w: NewItemPermissionWire): NewItemPermission => ({
  permission: w.permission,
  from: w.from,
  own: w.own,
  yours: w.yours,
});

const typeUrl = (typeId: string) => `/api/v1/data/${enc(typeId)}`;
const newItemsUrl = (bucketId: string, typeId: string | null) =>
  typeId === null
    ? `/api/v1/buckets/${enc(bucketId)}/new_item_permission`
    : `${typeUrl(typeId)}/new_item_permission`;
const inBucket = (bucketId: string) => `?bucket=${enc(bucketId)}`;

export const bucketItemsApi = {
  /** What new items get in a bucket, or with `typeId` in one type of it; null where a bucket holds
   *  no items (an ecosystem somebody owns). */
  async newItems(bucketId: string, typeId: string | null = null): Promise<NewItemPermission | null> {
    try {
      return toPermission(
        await authedJson<NewItemPermissionWire>(
          newItemsUrl(bucketId, typeId) + (typeId === null ? "" : inBucket(bucketId)),
        ),
      );
    } catch (err) {
      if (isConflict(err)) return null;
      throw err;
    }
  },

  /** Set it, or with `null` take it off, so that the bucket's or the one above decides. */
  async setNewItems(bucketId: string, typeId: string | null, permission: string | null): Promise<void> {
    const url = newItemsUrl(bucketId, typeId);
    if (permission === null) {
      await authedRequest(url + (typeId === null ? "" : inBucket(bucketId)), { method: "DELETE" });
      return;
    }
    await authedRequest(url, {
      method: "POST",
      body: JSON.stringify({ permission, ...(typeId === null ? {} : { bucket: bucketId }) }),
    });
  },

  async list(bucketId: string, typeId: string): Promise<BucketItem[]> {
    const rows = await listAllV1<BucketItemWire>(`${typeUrl(typeId)}/items${inBucket(bucketId)}`);
    return rows.map(toItem);
  },

  /** Put a row of the caller's own in. Without `permission` it gets what new items get. */
  async place(
    bucketId: string,
    typeId: string,
    rowId: string,
    permission?: string,
  ): Promise<BucketItem> {
    return toItem(
      await authedJson<BucketItemWire>(`${typeUrl(typeId)}/items/${enc(rowId)}`, {
        method: "POST",
        body: JSON.stringify({
          bucket: bucketId,
          ...(permission === undefined ? {} : { permission }),
        }),
      }),
    );
  },

  async setPermission(
    bucketId: string,
    typeId: string,
    rowId: string,
    permission: string,
  ): Promise<BucketItem> {
    return toItem(
      await authedJson<BucketItemWire>(`${typeUrl(typeId)}/items/${enc(rowId)}/permission`, {
        method: "POST",
        body: JSON.stringify({ bucket: bucketId, permission }),
      }),
    );
  },

  /** Take a row out of the bucket. The row itself is left alone. */
  async takeOut(bucketId: string, typeId: string, rowId: string): Promise<void> {
    await authedRequest(`${typeUrl(typeId)}/items/${enc(rowId)}${inBucket(bucketId)}`, {
      method: "DELETE",
    });
  },
};
