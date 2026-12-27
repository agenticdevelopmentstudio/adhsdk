"use client";

import type { BucketItem } from "@adh-sdk/data/security";
import { Field } from "@adh-sdk/ui/blocks";
import { Button } from "@adh-sdk/ui/components/button";
import { clampToParent, eitherAllows, formatCrud, parseCrud } from "@adh-sdk/ui/components/crud";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { PermissionToggles } from "@adh-sdk/ui/components/permission-toggles";
import type { NewItems } from "./useNewItemPermission";

/**
 * What an item in a bucket allows the people on it. Its owner, and nobody else, makes that less, or more up to
 * what new items get now; what it has already may stay.
 */
export function ItemPermission({
  item,
  name,
  most,
  disabled,
  onChange,
}: {
  item: BucketItem;
  /** What the row is called. */
  name: string;
  /** What new items get, as the backend's letters. */
  most: string;
  disabled?: boolean;
  onChange: (permission: string) => void;
}) {
  const has = parseCrud(item.permission);
  return (
    <PermissionToggles
      label={`What ${name} allows`}
      value={has}
      parent={item.mine ? eitherAllows(parseCrud(most), has) : undefined}
      hideBlocked={item.mine}
      disabled={!item.mine || disabled}
      onChange={(next) => onChange(formatCrud(next))}
    />
  );
}

/**
 * What an item being added allows: what new items get, or less. A letter new items do not get is not
 * offered. `value` null means "what new items get", so an item nobody narrowed takes it as it is when the
 * item is added.
 */
export function NewItemPermissionChoice({
  most,
  value,
  note,
  disabled,
  onChange,
}: {
  /** What new items get, as the backend's letters. */
  most: string;
  value: string | null;
  /** What else less than R means where the row is added. */
  note?: string;
  disabled?: boolean;
  onChange: (next: string) => void;
}) {
  const ceiling = parseCrud(most);
  const hint = most
    ? "Allow less if you like. With nothing on, only you see it here."
    : "This bucket gives new items nothing, so only you will see it here.";
  return (
    <Field group label="People on the bucket may" hint={note ? `${hint} ${note}` : hint}>
      <PermissionToggles
        label="What this item allows"
        value={value === null ? ceiling : clampToParent(parseCrud(value), ceiling)}
        parent={ceiling}
        hideBlocked
        disabled={disabled}
        onChange={(next) => onChange(formatCrud(next))}
      />
    </Field>
  );
}

/**
 * {@link NewItemPermissionChoice} in a form that makes a row and shares it: it says so while what new items get
 * is being read, and when that failed, and the form waits, since a row saved then would be made and not shared as
 * its owner chose. Save is held while `newItems.value` is undefined. Draws nothing where a bucket holds no items.
 */
export function NewItemPermissionField({
  newItems,
  ...choice
}: Omit<Parameters<typeof NewItemPermissionChoice>[0], "most"> & { newItems: NewItems }) {
  if (newItems.value === null) return null;
  if (newItems.value === undefined)
    return newItems.error ? (
      <div className="flex flex-wrap items-center gap-3">
        <ErrorText error={`Could not read what this bucket gives new items: ${newItems.error}`} />
        <Button
          type="button"
          variant="outline"
          size="sm"
          onClick={() => void newItems.reload().catch(() => {})}
        >
          Try again
        </Button>
      </div>
    ) : (
      <p className="text-sm text-apt-text-muted" role="status">
        Checking what this bucket gives new items…
      </p>
    );
  if (!newItems.value.yours.includes("C"))
    return (
      <p className="text-sm text-apt-text-muted">
        You can’t add to this bucket, so only you will see this.
      </p>
    );
  return <NewItemPermissionChoice most={newItems.value.permission} {...choice} />;
}
