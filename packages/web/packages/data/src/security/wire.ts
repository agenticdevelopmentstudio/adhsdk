// Wire types for the security domain — package-local mirrors of the OpenAPI-generated
// request/response shapes the hub previously imported as `RequestBody`/`SuccessBody` from
// `@adh-sdk/adh-api-types` (for /auth/tokens and /bucket/{access-groups,buckets}/*). These
// carry full backend-schema fidelity (not just the fields today's call sites touch) so the
// toolkit stays decoupled from the hub's generated types without narrowing what a caller
// can rely on.

// --- API tokens (/v1/api_keys) -----------------------------------------------------------

export interface ApiTokenRow {
  id: string;
  name: string;
  /** Non-secret leading chars, for display */
  prefix: string;
  createdAt: string;
  expiresAt: string | null;
  lastUsedAt: string | null;
  /** REST path prefixes this token may reach (e.g. ["/content/markdown"], optional ":read"
   *  suffix, "*" = all). null = legacy curated-only. */
  scope?: string[] | null;
}

export interface ApiTokenCreatedRow extends ApiTokenRow {
  /** The raw token value — shown exactly once */
  token: string;
}

export interface MintTokenBody {
  name: string;
  expiresAt?: string | null;
  /** REST path prefixes the token may reach */
  scope?: string[];
}

// --- Bucket access lists (/v1/bucket_access_groups) --

export type MemberType = "user" | "organization" | "persona" | "app" | "token";
export type GrantTargetType = "bucket" | "bucket_type" | "row";

export interface AccessGroupRow {
  id: string;
  /** owning ecosystem */
  ecosystemId: string;
  bucketId: string;
  name: string;
  description: string;
  /** 'everyone' (seeded) or 'custom' */
  kind: string;
  metadata?: Record<string, unknown> | null;
  createdAt: string;
  updatedAt: string;
}

export interface AccessGroupMemberRow {
  id: string;
  ecosystemId: string;
  accessGroupId: string;
  memberType: MemberType;
  memberId: string;
  createdAt: string;
  updatedAt: string;
}

export interface AccessGrantRow {
  id: string;
  ecosystemId: string;
  accessGroupId: string;
  targetType: GrantTargetType;
  targetId: string;
  /** comma-separated CRUD subset, e.g. 'C,R,U,D' or '' (none) */
  crud: string;
  grantedBy?: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface AccessGroupDetailRow extends AccessGroupRow {
  members: AccessGroupMemberRow[];
  grants: AccessGrantRow[];
}

export interface AccessGroupListRow {
  accessGroups: AccessGroupRow[];
}

export interface AccessGroupCreateBody {
  name: string;
  description?: string;
}

export interface AccessGroupPatchBody {
  name?: string;
  description?: string;
}

export interface AccessGroupMemberAddBody {
  memberType: MemberType;
  memberId: string;
}

export interface AccessGrantPutBody {
  targetType: GrantTargetType;
  targetId: string;
  /** comma-separated CRUD subset (or '' for none) */
  crud: string;
}

// --- /v1 wire shapes (snake_case; `created`/`updated` are unix seconds) ---------------------
// tokens.ts and bucket-access.ts map these to the camelCase rows above.

export interface ApiTokenWire {
  object?: string;
  id: string;
  name: string;
  prefix: string;
  created: number;
  expires_at: string | null;
  last_used_at: string | null;
  scope?: string[] | null;
}

export interface ApiTokenCreatedWire extends ApiTokenWire {
  token: string;
}

export interface AccessGroupWire {
  object?: string;
  id: string;
  ecosystem_id: string;
  bucket_id: string;
  name: string;
  description: string;
  kind: string;
  metadata?: Record<string, unknown> | null;
  created: number;
  updated: number;
}

export interface AccessGroupMemberWire {
  object?: string;
  id: string;
  ecosystem_id: string;
  access_group_id: string;
  member_type: MemberType;
  member_id: string;
  created: number;
  updated: number;
}

export interface AccessGrantWire {
  object?: string;
  id: string;
  ecosystem_id: string;
  access_group_id: string;
  target_type: GrantTargetType;
  target_id: string;
  crud: string;
  granted_by?: string | null;
  created: number;
  updated: number;
}

export interface AccessGroupDetailWire extends AccessGroupWire {
  members: AccessGroupMemberWire[];
  grants: AccessGrantWire[];
}

// --- What people share through a bucket of the hub (/v1/data/{type}/items) ------------------

export interface NewItemPermissionWire {
  /** comma-separated CRUD subset, or '' for none */
  permission: string;
  from: "bucket_type" | "bucket" | "parent" | "unset";
  own: string | null;
  yours: string;
}

export interface BucketItemWire {
  object?: string;
  id: string;
  permission: string;
  mine: boolean;
  placed_by_me: boolean;
  by_kind: boolean;
  placed_at: string | null;
}
