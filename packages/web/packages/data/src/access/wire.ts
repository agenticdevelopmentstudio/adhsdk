// Wire shapes of the backend /access surface (websites/backend/src/routes/access.ts —
// adh/docs/platform/workspace-roles-permissions.md). The unsuffixed interfaces are the camelCase
// domain shapes the UI consumes; the `*Wire` ones are the snake_case `/v1/access/*` JSON that
// `access.ts` maps them from.

/**
 * One feature area the BACKEND enforces, as `GET /access/features` reports it: the key grants
 * are recorded against, plus the display name for it. Both come from the server because both
 * are one fact — the server refines every submitted grant against its own registry, so a key
 * it does not hold is a save it rejects, and a name only it knows.
 */
export interface AccessFeatureRow {
  key: string;
  label: string;
}

export interface AccessGrantRow {
  feature: string;
  /**
   * Comma-letter subset of 'C,R,U,D,M' (M = manage access), and on a workspace's `personas` also 'X'
   * (Run: the persona's tokens, model roles and default skills, and its tools to read). The backend
   * refuses 'X' on any other feature and in a product's roles.
   */
  itemVerbs: string;
  /** Comma-letter subset of 'C,R,U,D'. */
  subitemVerbs: string;
}

export interface AccessRoleRow {
  id: string;
  slug: string;
  name: string;
  description: string;
  isSystem: boolean;
  /** '' | 'customer' | 'persona' — which member kind holds this role implicitly. */
  defaultFor: string;
  grants: AccessGrantRow[];
}

export interface AccessAssignmentRow {
  id: string;
  subjectKind: 'customer' | 'persona' | 'team';
  subjectId: string;
  /** '' = workspace-wide. */
  scopeFeature: string;
  scopeItemId: string;
  roleId: string;
  roleSlug?: string;
  roleName?: string;
  grantedBy?: string | null;
  grantedAt?: string;
  /** On one item's list: a person's name, or their handle when they have none. */
  subjectLabel?: string;
}

/**
 * Whether a person may run a persona, and why. What it rests on: `owner`, `administrator` (of the
 * organization that owns it), `direct` (a role given on this persona), `team` (a team's, on this
 * persona), `workspace` (a role for the whole workspace) or `default` (the role every member has). Or
 * what is missing: `left` (given Run, and not in the organization), `restricted` (their Run is for the
 * whole workspace, which does not reach a restricted persona) or `none`.
 */
export interface PersonaRunRow {
  runs: boolean;
  why:
    | 'owner'
    | 'administrator'
    | 'direct'
    | 'team'
    | 'workspace'
    | 'default'
    | 'left'
    | 'restricted'
    | 'none';
  /** The name of the role that gives them Run, or null when none does. */
  role: string | null;
}

export interface EffectiveAccessRow {
  itemVerbs: string;
  subitemVerbs: string;
  restricted: boolean;
  /** verb → provenance; sub-item verbs keyed 'sub:<verb>'. */
  decidedBy: Record<
    string,
    { kind: 'owner' | 'admin-role' | 'grant'; roleSlug?: string; via?: string; scopeItemId?: string }
  >;
  /**
   * Only on the answer for one persona and a person. The verbs say who was GIVEN Run; this says who may
   * run it. Absent from a backend that predates it.
   */
  run?: PersonaRunRow;
}

/**
 * Whose roles an access call manages: a hub workspace (by slug), or an owner-made ecosystem's
 * product roles (by id). The backend takes exactly one of the two as `?workspace=` or
 * `?ecosystem=`.
 */
export type AccessTarget = { workspace: string } | { ecosystem: string };

/** One person a role can be granted to, as `GET /access/subjects` lists an ecosystem's. */
export interface AccessSubjectRow {
  kind: 'customer';
  id: string;
  label: string;
  email: string | null;
  slug: string;
}

/** `/v1/access/roles` row (grants nest as `{feature, item_verbs, subitem_verbs}`). */
export interface AccessRoleWire {
  id: string;
  slug: string;
  name: string;
  description: string;
  is_system: boolean;
  default_for: string;
  grants: { feature: string; item_verbs: string; subitem_verbs: string }[];
}

/** `/v1/access/role_assignments` row. */
export interface AccessAssignmentWire {
  id: string;
  subject_kind: 'customer' | 'persona' | 'team';
  subject_id: string;
  scope_feature: string;
  scope_item_id: string;
  role_id: string;
  role_slug?: string;
  role_name?: string;
  granted_by?: string | null;
  granted_at?: string;
  subject_label?: string;
}

/** `/v1/access/effective_permissions` body. `decided_by` is a JSON bag and passes through. */
export interface EffectiveAccessWire {
  item_verbs: string;
  subitem_verbs: string;
  restricted: boolean;
  decided_by: EffectiveAccessRow['decidedBy'];
  run?: PersonaRunRow;
}
