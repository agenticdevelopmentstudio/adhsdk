// Moving a row to another ecosystem: the backend's admin `POST /ecosystem/move`, served at
// `/api/ecosystem/move`. The data browser's Move action (in @adh-sdk/crud) never calls an admin
// route itself; a site that offers it passes `moveRowToEcosystem` to crud's `CrudMoveProvider`.
import { authedJson } from "./http";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

type MoveRequest = AdminRequestBody<"/ecosystem/move", "post">;
type MoveResponse = AdminSuccessBody<"/ecosystem/move", "post">;

/**
 * The same shape as @adh-sdk/crud's `CrudMover`, declared here because this package's tier does
 * not depend on crud's (and should not, for one type). TypeScript checks the two structurally, so
 * `moveRowToEcosystem` is accepted wherever a `CrudMover` is asked for.
 */
export type RowMover = (input: {
  schema: string;
  table: string;
  id: string;
  target: string;
  dryRun: boolean;
}) => Promise<{ moved: Record<string, number> }>;

/** Moves one row (and, for an aggregate root, its children) to `target`, or with `dryRun` reports what would move. */
export const moveRowToEcosystem: RowMover = async ({ schema, table, id, target, dryRun }) => {
  const body: MoveRequest = { schema, table, id, target, dryRun };
  const res = await authedJson<MoveResponse>("/api/ecosystem/move", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  // The document marks `moved` optional; an absent map means nothing moved.
  return { moved: res.moved ?? {} };
};
