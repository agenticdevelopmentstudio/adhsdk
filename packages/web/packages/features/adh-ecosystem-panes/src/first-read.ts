// The Applications and Users panes' first reads — their cache keys and loaders — in one place, so
// each pane and its idle warmer read the same definition and cannot drift apart. (dry)
//
// The hub mounts both as topics of the workspace's DEFAULT ecosystem ("applications", and
// "invitations" for the Users roster), behind the topic gate that reads the ecosystem's product
// site. So each warmer warms that site first — ecosystem-config's `warmProductSite` — then the
// pane's list, both on the bootstrap's default ecosystem id. No id: nothing to warm.
//
// Storage has no warmer here: its group never auto-selects a member, so the only read before a
// click is the hub ecosystem lookup the workspace bootstrap already seeds.

import { prefetchResourceList, type WorkspaceWarmer } from "@adh-sdk/data";
import { warmProductSite } from "@adh-sdk/ecosystem-config";
import {
  applicationsPrototypeApi,
  type PrototypeApplication,
} from "./api/applications-prototype";
import { ecosystemUsersApi, type EcosystemUser } from "./api/customers";

/** The cache key of one ecosystem's applications. */
export function applicationsCacheKey(ecosystemId: string | undefined): string {
  return `ecosystem:${ecosystemId ?? ""}:applications`;
}

/** One ecosystem's applications (with their schema grants): the list the pane reads. */
export function loadApplications(ecosystemId: string | undefined): Promise<PrototypeApplication[]> {
  return applicationsPrototypeApi.list(ecosystemId);
}

/** The cache key of one ecosystem's users. */
export function ecosystemUsersCacheKey(ecosystemId: string | undefined): string {
  return `ecosystem:${ecosystemId ?? ""}:users`;
}

/** One ecosystem's users: the list the pane reads. */
export function loadEcosystemUsers(ecosystemId: string | undefined): Promise<EcosystemUser[]> {
  return ecosystemUsersApi.list(ecosystemId);
}

/** Warm the product site, then — still on the default ecosystem — one list. Never throws. */
function topicListWarmer<T>(
  cacheKey: (ecosystemId: string) => string,
  load: (ecosystemId: string) => Promise<T[]>,
): WorkspaceWarmer {
  return async (ctx) => {
    const ecosystemId = ctx.defaultEcosystemId;
    if (!ecosystemId) return;
    await warmProductSite(ctx);
    await prefetchResourceList(ctx.client, ctx.tenantId, cacheKey(ecosystemId), () =>
      load(ecosystemId),
    );
  };
}

/** The Applications topic. */
export const warmApplications = topicListWarmer(applicationsCacheKey, loadApplications);

/** The Users roster — the hub's "invitations" topic. */
export const warmEcosystemUsers = topicListWarmer(ecosystemUsersCacheKey, loadEcosystemUsers);
