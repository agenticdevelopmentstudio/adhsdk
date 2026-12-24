// Local wire types for the Organizations + workspace-members clients — the backend row and
// request-body shapes those clients read/send (see ecosystems/wire.ts for the pattern: these
// replace the hub's generated `SuccessBody<…>` / `RequestBody<…>` from
// `@adh-sdk/adh-api-types`, adh product vocabulary a generic data client must not take
// on). Transcribed from the `RegistryOrganization` / `RegistryProvisionedOrganization` /
// `WorkspaceMember` component schemas the backend's openapi.json documents for
// `/organization/organizations*` and `/workspaces/{slug}/members`.
// Type-only file.

/** An organization as the resolve/rename routes return it. `rdid` is present only on the
 *  POST create response — a plain GET/PATCH omits it, which is why it is optional here. */
export interface Organization {
  id: string;
  slug: string;
  name: string;
  description?: string | null;
  /** org.<slug> — present on the POST create response; absent on plain GET/PATCH. */
  rdid?: string;
}

/**
 * One row of the WORKSPACE-SCOPED list (`GET /organization/organizations?workspace=`).
 *
 * No owner pair. The row's `(ownerKind, ownerId)` was on this type and on the wire, and nothing
 * read it: the QUESTION it answered — why is this org in the list — is already answered by which
 * workspace you asked, and the two ids it shipped (a customer id, or another org's id) are
 * identifiers for principals the caller may not be able to see at all. A list row is a name to
 * click; it does not need to carry the internals of the row's ownership to be one.
 */
export interface OrganizationListRow {
  id: string;
  slug: string;
  name: string;
  description?: string | null;
}

/** POST body. Only slug + name: everything else about the org is provisioned server-side. */
export interface OrganizationCreateInput {
  slug: string;
  name: string;
}

/** The 201 body — the org plus the ownership chain the create PROVISIONED for it. */
export interface OrganizationProvisioned {
  organization: Organization;
  namespace: {
    id: string;
    ownerKind: "customer" | "organization" | "persona" | "ecosystem";
    ownerId: string;
    slug: string | null;
    name: string | null;
    rdid: string | null;
  };
  /** The provisioned admin team id. */
  teamId: string;
  ecosystem: { id: string; slug: string; rdid: string };
}

/** PATCH body — at least one of the three. `slug` is site-admin only (it re-mints the org's
 *  global rdid tree); name/description need an admin of the organization. */
export interface OrganizationRenameInput {
  name?: string;
  slug?: string;
  description?: string;
}

/** The PATCH 200 body — the same `RegistryOrganization` the resolve returns. Named separately
 *  because call sites read as "what a rename gave back", and the two could diverge upstream. */
export type OrganizationRenamed = Organization;

/** One row of an organization workspace's roster: somebody on one of its teams, or a holder of its
 *  Admin role, who need be on none (the row says nothing of a team either way). `email`/`displayName` are null for a member
 *  outside the caller's ecosystem (an RLS-bounded read, same as team rosters). */
export interface WorkspaceMember {
  userId: string;
  email?: string | null;
  displayName?: string | null;
  /** Administers the organization: holds its Admin role (directly or through one of its teams),
   *  owns it, or administers an organization that owns it. Not a role on a team. */
  isAdmin: boolean;
  /** Earliest membership across the org's teams; for a holder of its Admin role who is on none of
   *  them, when they were given the role. */
  addedAt: string;
}

export interface WorkspaceMembersResponse {
  members: WorkspaceMember[];
}

// ── /v1 wire shapes (snake_case) — organizations.ts / members.ts map these to the above ──────

/** `/v1/organizations` row and the resolve/update/restore bodies. */
export interface OrganizationWire {
  object?: string;
  id: string;
  slug: string;
  name: string;
  description?: string | null;
  rdid?: string;
}

/** `POST /v1/organizations` 201 body. */
export interface OrganizationProvisionedWire {
  organization: OrganizationWire;
  namespace: {
    id: string;
    owner_kind: OrganizationProvisioned["namespace"]["ownerKind"];
    owner_id: string;
    slug: string | null;
    name: string | null;
    rdid: string | null;
  };
  team_id: string;
  ecosystem: { id: string; slug: string; rdid: string };
}

/** `/v1/workspaces/{id}/members` row. */
export interface WorkspaceMemberWire {
  object?: string;
  user_id: string;
  email?: string | null;
  display_name?: string | null;
  is_admin: boolean;
  added_at: string;
}
