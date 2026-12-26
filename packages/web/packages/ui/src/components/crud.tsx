// Generic C/R/U/D capability model — shared by every permission UI on the
// platform (application→schema grants, bucket access grants). The four
// capabilities as independent booleans, the most-restrictive defaults, and the
// parent-clamp that keeps a child from ever exceeding its parent.

/** The four CRUD capabilities, as independent booleans. */
export interface Crud {
  create: boolean;
  read: boolean;
  update: boolean;
  delete: boolean;
}

export const CRUD_KEYS = ["create", "read", "update", "delete"] as const;
export type CrudKey = (typeof CRUD_KEYS)[number];

/** The canonical single-letter label for each capability (C/R/U/D). */
export const CRUD_LETTER: Record<CrudKey, string> = {
  create: "C",
  read: "R",
  update: "U",
  delete: "D",
};

/** Most-restrictive default: no access at all. */
export function noAccess(): Crud {
  return { create: false, read: false, update: false, delete: false };
}

/** Read-only default. */
export function readOnly(): Crud {
  return { create: false, read: true, update: false, delete: false };
}

/** Everything either allows. */
export function eitherAllows(a: Crud, b: Crud): Crud {
  return {
    create: a.create || b.create,
    read: a.read || b.read,
    update: a.update || b.update,
    delete: a.delete || b.delete,
  };
}

// The backend stores a permission as a comma-separated subset of C,R,U,D, or "" for none.

/** The stored letters as booleans. */
export function parseCrud(crud: string): Crud {
  const set = new Set(
    crud
      .split(",")
      .map((part) => part.trim().toUpperCase())
      .filter(Boolean),
  );
  return {
    create: set.has("C"),
    read: set.has("R"),
    update: set.has("U"),
    delete: set.has("D"),
  };
}

/** The booleans as the stored letters. */
export function formatCrud(value: Crud): string {
  return CRUD_KEYS.filter((key) => value[key])
    .map((key) => CRUD_LETTER[key])
    .join(",");
}

/**
 * Clamp `child` so it can never be more permissive than `parent`: a capability
 * is allowed only if the parent also allows it.
 */
export function clampToParent(child: Crud, parent: Crud): Crud {
  return {
    create: child.create && parent.create,
    read: child.read && parent.read,
    update: child.update && parent.update,
    delete: child.delete && parent.delete,
  };
}
