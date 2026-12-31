// `/v1/special_interests` — a persona's one or two deep interests.
//
// Routes: /api/v1/special_interests (list/create), /api/v1/special_interests/{id}
//         (post/delete).
//
// The list MUST be filtered by persona: an unfiltered call returns every interest in scope, across
// ALL the personas there.
//
// `workspace` says whose rows those are, as it does for `api.personas`: the workspace's, whoever
// declared them. Without it the backend answers only the ones the caller declared, so an
// administrator would not see (404 on an edit or a removal) what a persona's maker did, nor its
// maker what an administrator did.
import { authedJson, authedRequest, listAllV1, withV1Query } from "../http";
import { enc } from "../client-helpers";
import { specialInterestFromWire } from "./mappers";
import type { SpecialInterestRow, V1SpecialInterest } from "./wire";

const BASE = "/api/v1/special_interests";

/** Create body. `personaId` takes the persona's rdid (`persona.<owner>.<name>`) or its uuid —
 *  the backend resolves either. `slug` is a single rdid segment: [a-z0-9-], no dots. */
export interface SpecialInterestBody {
  personaId: string;
  slug: string;
  general: string;
  topical?: string | null;
  specific?: string | null;
  stances?: string | null;
  position?: number;
}

/** Update body: everything except the two fields the server owns. `personaId` is immutable
 *  (moving an interest would orphan its provisioned bucket) and `bucketId` is server-assigned. */
export type SpecialInterestPatch = Partial<Omit<SpecialInterestBody, "personaId">>;

/** The workspace that owns the persona; see the top of this file. */
export interface SpecialInterestScope {
  workspace?: string;
}

const itemUrl = (id: string, opts?: SpecialInterestScope): string =>
  withV1Query(`${BASE}/${enc(id)}`, { workspace: opts?.workspace });

export const specialInterestsApi = {
  list: (personaId: string, opts?: SpecialInterestScope) =>
    listAllV1<V1SpecialInterest>(
      withV1Query(BASE, { persona_id: personaId, workspace: opts?.workspace }),
    ).then((rows) => rows.map(specialInterestFromWire)),
  create: (body: SpecialInterestBody, opts?: SpecialInterestScope) =>
    authedJson<V1SpecialInterest>(withV1Query(BASE, { workspace: opts?.workspace }), {
      method: "POST",
      body: JSON.stringify({
        persona_id: body.personaId,
        slug: body.slug,
        general: body.general,
        topical: body.topical,
        specific: body.specific,
        stances: body.stances,
        position: body.position,
      }),
    }).then(specialInterestFromWire),
  update: (id: string, patch: SpecialInterestPatch, opts?: SpecialInterestScope) => {
    // Build the body from the editable fields only: a real personaId change is a 400 and
    // bucketId is server-assigned, so even a caller that passes them through (they are not in
    // the type) cannot send them. Failing here silently is better than a confusing 400 the
    // user cannot act on.
    return authedJson<V1SpecialInterest>(itemUrl(id, opts), {
      method: "POST",
      body: JSON.stringify({
        slug: patch.slug,
        general: patch.general,
        topical: patch.topical,
        specific: patch.specific,
        stances: patch.stances,
        position: patch.position,
      }),
    }).then(specialInterestFromWire);
  },
  delete: (id: string, opts?: SpecialInterestScope) =>
    authedRequest(itemUrl(id, opts), { method: "DELETE" }),
};

export type { SpecialInterestRow } from "./wire";
