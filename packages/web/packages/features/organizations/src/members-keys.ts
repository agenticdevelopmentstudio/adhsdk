// The Members roster's three cache keys, built in one place so `MembersPanel` and the workspace
// change stream read the same names. `@adh-sdk/data`'s `WORKSPACE_CHANGE_FEATURE_KEYS` names the
// first element of each as a string (data may not import a feature package), and
// ./members-keys.test.ts pins those strings to these builders. (dry)

/** The org's people roster. `slug` is absent while the panel has no workspace yet. */
export function workspaceMembersQueryKey(
  slug: string | undefined,
): readonly ["workspace-members", string | undefined] {
  return ["workspace-members", slug] as const;
}

/** The workspace's role vocabulary. */
export function workspaceRolesQueryKey(
  slug: string | undefined,
): readonly ["workspace-roles", string | undefined] {
  return ["workspace-roles", slug] as const;
}

/** The workspace-wide role assignments (admin-gated). */
export function workspaceAssignmentsQueryKey(
  slug: string | undefined,
): readonly ["workspace-assignments", string | undefined] {
  return ["workspace-assignments", slug] as const;
}
