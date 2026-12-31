"use client";

import { useCallback } from "react";
import { useResourceItemQuery } from "@adh-sdk/data";
import { organizationsApi } from "@adh-sdk/data/organizations";
import { api, type Persona } from "@adh-sdk/data/personas";

type Owner = Pick<Persona, "ownerKind" | "ownerId">;

/**
 * The workspace of whoever owns `persona`, as the persona's own row says: what its special interests are listed,
 * made, edited and removed in. The interests belong with the persona and not with the screen it is opened from:
 * some hosts mount the editor with no workspace, and without one the backend answers only the interests the
 * caller declared, so an administrator would not see what the persona's maker did.
 *
 * `settled` is false while the slug is on its way. Settled with no slug, the read is the caller's own, as it is
 * for a persona not saved yet and where the owner's workspace cannot be told.
 */
export function useOwnerWorkspace(persona: Owner | null): { slug?: string; settled: boolean } {
  const kind = persona?.ownerKind;
  const id = persona?.ownerId;
  const load = useCallback(async () => {
    if (kind === "organization") return { slug: (await organizationsApi.resolve(id!)).slug };
    const me = await api.me();
    return { slug: me.id === id ? (me.slug ?? undefined) : undefined };
  }, [kind, id]);
  const { item, isSettled } = useResourceItemQuery<{ slug?: string }>(
    "persona-owner-workspace",
    kind && id ? `${kind}:${id}` : null,
    load,
    { reportErrors: false },
  );
  return { slug: item?.slug, settled: isSettled };
}
