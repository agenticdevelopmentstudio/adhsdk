// The workspace change stream (workspace-changes.ts): each kind invalidates exactly its row of the
// table, with and without ecosystem ids; `all` and an unparseable payload invalidate every row;
// `extra` keys go with their kind; in fallback the interval does not invalidate and focus
// invalidates everything; and the pushed stale time is 30 minutes only for a live watch's own
// entries (its slug's keys, and the per-ecosystem keys of its default and hub ecosystems) fetched
// after its stream's latest `ready` while that stream is open, and 5 minutes for everything else.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, type QueryKey } from "@tanstack/react-query";

const token = vi.hoisted(() => ({ read: vi.fn(() => "tok") }));
vi.mock("@adh-sdk/auth/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth/client")>()),
  readAccessToken: token.read,
}));

import {
  invalidateWorkspaceChanges,
  parseWorkspaceChange,
  watchWorkspaceChanges,
  workspaceChangesUrl,
  WORKSPACE_CHANGE_KINDS,
  WORKSPACE_PUSHED_STALE_MS,
  type WorkspaceChangeKind,
} from "../workspace-changes";
import { TOOLKIT_STALE_MS } from "../query";
import { WORKSPACE_ROWS_QUERY_KEY, WORKSPACES_QUERY_KEY } from "../workspaces";
import { ORGANIZATIONS_QUERY_KEY } from "../organizations/organizations";
import { workspaceBootstrapKey } from "../workspace-bootstrap-seed";
import { workspaceDefaultEcosystemKey } from "../ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "../ecosystems/use-workspace-hub-ecosystem";
import { ecosystemFeatureKeys } from "../ecosystems/ecosystem-features";
import { resourceListQueryKey } from "../use-resource-list";
import { resourceItemQueryKey } from "../use-resource-item";

const T = "t1";
const SLUG = "acme";

// Every key the table can touch for `acme`, plus neighbours it must leave alone.
const KEYS = {
  workspaces: WORKSPACES_QUERY_KEY,
  rows: WORKSPACE_ROWS_QUERY_KEY,
  organizations: [...ORGANIZATIONS_QUERY_KEY, SLUG],
  bootstrap: workspaceBootstrapKey(T, SLUG),
  members: ["workspace-members", SLUG],
  roles: ["workspace-roles", SLUG],
  assignments: ["workspace-assignments", SLUG],
  itemAccess: resourceItemQueryKey(T, `workspace:${SLUG}:item-access:notes`, "n1"),
  effectiveAccess: resourceItemQueryKey(T, `workspace:${SLUG}:effective-access:notes:n1`, "customer:c1"),
  defaultEco: workspaceDefaultEcosystemKey(T, SLUG),
  hubEco: workspaceHubEcosystemKey(T, SLUG),
  ecoList: resourceListQueryKey(T, `/${SLUG}/ecosystems`),
  productsList: resourceListQueryKey(T, `/${SLUG}/products`),
  gamesList: resourceListQueryKey(T, `/${SLUG}/games`),
  provisioned1: ecosystemFeatureKeys.provisioned("eco-1"),
  availability1: ecosystemFeatureKeys.availability("eco-1"),
  provisioned2: ecosystemFeatureKeys.provisioned("eco-2"),
  flags1: ["ecosystem-feature-flags", "eco-1"],
  flags2: ["ecosystem-feature-flags", "eco-2"],
  // Never touched.
  catalog: ecosystemFeatureKeys.catalog,
  otherMembers: ["workspace-members", "other"],
  otherItemAccess: resourceItemQueryKey(T, "workspace:other:item-access:notes", "n1"),
  otherTenantList: resourceListQueryKey("t2", `/${SLUG}/ecosystems`),
  projectsList: resourceListQueryKey(T, `/${SLUG}/projects`),
  otherBootstrap: workspaceBootstrapKey(T, "other"),
} satisfies Record<string, QueryKey>;
type Name = keyof typeof KEYS;

const ALL_ROWS: Name[] = [
  "workspaces", "rows", "organizations", "bootstrap", "members", "roles", "assignments",
  "itemAccess", "effectiveAccess", "defaultEco", "hubEco", "ecoList", "productsList", "gamesList",
  "provisioned1", "availability1", "provisioned2", "flags1", "flags2",
];

function seeded(): QueryClient {
  const client = new QueryClient();
  for (const key of Object.values(KEYS)) client.setQueryData(key, { seeded: true });
  return client;
}

const invalidated = (client: QueryClient): Name[] =>
  (Object.keys(KEYS) as Name[]).filter((n) => client.getQueryState(KEYS[n])?.isInvalidated).sort();

const run = (kinds: readonly WorkspaceChangeKind[], ecosystemIds: string[] = [], client = seeded()) => {
  invalidateWorkspaceChanges(client, kinds, { tenantId: T, slug: SLUG, ecosystemIds });
  return invalidated(client);
};

describe("workspaceChangeFilters — each kind is exactly its row", () => {
  it("workspace", () => {
    expect(run(["workspace"])).toEqual(["bootstrap", "organizations", "rows", "workspaces"]);
  });

  it("members", () => {
    expect(run(["members"])).toEqual(["assignments", "bootstrap", "members"]);
  });

  it("access", () => {
    expect(run(["access"])).toEqual(["assignments", "effectiveAccess", "itemAccess", "roles"]);
  });

  it("ecosystems", () => {
    expect(run(["ecosystems"])).toEqual(
      ["bootstrap", "defaultEco", "ecoList", "gamesList", "hubEco", "productsList"].sort(),
    );
  });

  it("features, with ids: only those ecosystems", () => {
    expect(run(["features"], ["eco-1"])).toEqual(["availability1", "bootstrap", "provisioned1"]);
  });

  it("features, without ids: every ecosystem, never the catalog", () => {
    expect(run(["features"])).toEqual(
      ["availability1", "bootstrap", "provisioned1", "provisioned2"].sort(),
    );
  });

  it("flags, with ids: only those ecosystems", () => {
    expect(run(["flags"], ["eco-2"])).toEqual(["flags2"]);
  });

  it("flags, without ids: every ecosystem", () => {
    expect(run(["flags"])).toEqual(["flags1", "flags2"]);
  });

  it("every kind together is every row, and nothing else", () => {
    expect(run(WORKSPACE_CHANGE_KINDS)).toEqual([...ALL_ROWS].sort());
  });
});

describe("parseWorkspaceChange", () => {
  it("reads kinds and ecosystem ids", () => {
    expect(parseWorkspaceChange('{"kinds":["features","flags"],"ecosystemIds":["eco-1"]}')).toEqual({
      kinds: ["features", "flags"],
      ecosystemIds: ["eco-1"],
    });
  });

  it("reads the v1 spec's spelling of the ids too", () => {
    expect(parseWorkspaceChange('{"kinds":["flags"],"ecosystem_ids":["eco-2"]}').ecosystemIds).toEqual(["eco-2"]);
  });

  it("drops unknown kinds", () => {
    expect(parseWorkspaceChange('{"kinds":["members","personas"]}')).toEqual({
      kinds: ["members"],
      ecosystemIds: [],
    });
  });

  it.each(['{"kinds":["all"]}', "not json", "null", '{"kinds":"members"}', "{}"])(
    "%s is every kind with no ids",
    (data) => {
      expect(parseWorkspaceChange(data)).toEqual({ kinds: [...WORKSPACE_CHANGE_KINDS], ecosystemIds: [] });
    },
  );
});

describe("extra", () => {
  it("is invalidated under its own kind only", () => {
    const client = seeded();
    const hubKey = ["workspace-ecosystems", SLUG];
    client.setQueryData(hubKey, []);
    const extra = { ecosystems: [hubKey] };
    invalidateWorkspaceChanges(client, ["members"], { tenantId: T, slug: SLUG, ecosystemIds: [] }, extra);
    expect(client.getQueryState(hubKey)?.isInvalidated).toBe(false);
    invalidateWorkspaceChanges(client, ["ecosystems"], { tenantId: T, slug: SLUG, ecosystemIds: [] }, extra);
    expect(client.getQueryState(hubKey)?.isInvalidated).toBe(true);
  });
});

// ── the watch ────────────────────────────────────────────────────────────────────────────────

class FakeEventSource {
  static readonly CONNECTING = 0;
  static readonly OPEN = 1;
  static readonly CLOSED = 2;
  static all: FakeEventSource[] = [];

  readyState = FakeEventSource.OPEN;
  onerror: (() => void) | null = null;
  listeners = new Map<string, EventListenerObject>();

  constructor(readonly url: string) {
    FakeEventSource.all.push(this);
  }

  addEventListener(name: string, l: EventListenerObject): void {
    this.listeners.set(name, l);
  }
  removeEventListener(name: string): void {
    this.listeners.delete(name);
  }
  close(): void {
    this.readyState = FakeEventSource.CLOSED;
  }
  emit(name: string, data: string): void {
    this.listeners.get(name)?.handleEvent(Object.assign(new Event(name), { data }));
  }
}

beforeEach(() => {
  FakeEventSource.all = [];
  token.read.mockReturnValue("tok");
  vi.useFakeTimers();
  vi.stubGlobal("EventSource", FakeEventSource);
});

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

describe("watchWorkspaceChanges", () => {
  it("opens the slug's stream and invalidates what a `changed` event names", () => {
    const client = seeded();
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    const source = FakeEventSource.all[0]!;
    expect(source.url).toContain(workspaceChangesUrl(SLUG));
    expect(source.url).toContain("access_token=tok");

    source.emit("ready", "{}");
    expect(invalidated(client)).toEqual([]);

    source.emit("changed", '{"kinds":["flags"],"ecosystemIds":["eco-1"]}');
    expect(invalidated(client)).toEqual(["flags1"]);
    handle.close();
  });

  it("`all` invalidates every row", () => {
    const client = seeded();
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    FakeEventSource.all[0]!.emit("changed", '{"kinds":["all"]}');
    expect(invalidated(client)).toEqual([...ALL_ROWS].sort());
    handle.close();
  });

  it("in fallback the interval does not invalidate, and focus invalidates everything", () => {
    token.read.mockReturnValue("");
    const client = seeded();
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    expect(FakeEventSource.all).toHaveLength(0);
    vi.advanceTimersByTime(60_000);
    expect(invalidated(client)).toEqual([]);
    window.dispatchEvent(new Event("focus"));
    expect(invalidated(client)).toEqual([...ALL_ROWS].sort());
    handle.close();
  });

  it("a ready after a drop marks every row stale without refetching; the first ready does not", () => {
    const client = seeded();
    const spy = vi.spyOn(client, "invalidateQueries");
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    const source = FakeEventSource.all[0]!;
    source.emit("ready", "{}");
    expect(invalidated(client)).toEqual([]);
    // A second `ready` with no drop between is not a reconnect.
    source.emit("ready", "{}");
    expect(invalidated(client)).toEqual([]);

    source.readyState = FakeEventSource.CONNECTING;
    source.onerror?.();
    expect(invalidated(client)).toEqual([]);
    source.readyState = FakeEventSource.OPEN;
    source.emit("ready", "{}");
    expect(invalidated(client)).toEqual([...ALL_ROWS].sort());
    expect(spy).toHaveBeenCalled();
    for (const [filter] of spy.mock.calls) expect(filter).toMatchObject({ refetchType: "none" });
    handle.close();
  });

  it("keeps a gcTime pinned on the same prefix", () => {
    const client = new QueryClient();
    client.setQueryDefaults(["resource-list"], { gcTime: 123 });
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    expect(client.getQueryDefaults(KEYS.ecoList).gcTime).toBe(123);
    handle.close();
  });
});

// ── the pushed stale time ────────────────────────────────────────────────────────────────────

/** The `staleTime` `key`'s entry resolves to from the client's pinned defaults. */
function staleOf(client: QueryClient, key: QueryKey): number | "static" | undefined {
  const staleTime = client.getQueryDefaults(key).staleTime;
  if (typeof staleTime !== "function") return staleTime;
  const query = client.getQueryCache().find({ queryKey: key, exact: true });
  if (!query) throw new Error(`no entry for ${JSON.stringify(key)}`);
  return staleTime(query as never);
}

/** Store `data` under `key` as if fetched at `at`. */
function fetchedAt(
  client: QueryClient,
  key: QueryKey,
  at: number = Date.now(),
  data: unknown = { seeded: true },
): void {
  client.setQueryData(key, data, { updatedAt: at });
}

/** Cache `acme`'s default ecosystem as `eco-1` and its hub-data ecosystem as `eco-hub`. */
function resolveEcosystems(client: QueryClient, slug: string = SLUG): void {
  fetchedAt(client, workspaceDefaultEcosystemKey(T, slug), Date.now(), { id: "eco-1", canManage: true });
  fetchedAt(client, workspaceHubEcosystemKey(T, slug), Date.now(), "eco-hub");
}

describe("the pushed stale time", () => {
  const extraOf = (slug: string) => ["workspace-ecosystems", slug];
  const PUSHED: Name[] = ["members", "roles", "assignments", "flags1", "provisioned1", "ecoList"];

  it("is 30 minutes for entries fetched after the first ready, and 5 minutes after close", () => {
    const client = new QueryClient();
    const extraKey = extraOf(SLUG);
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client, extra: { ecosystems: [extraKey] } });
    FakeEventSource.all[0]!.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    resolveEcosystems(client);
    expect(staleOf(client, KEYS.defaultEco)).toBe(WORKSPACE_PUSHED_STALE_MS);
    expect(staleOf(client, KEYS.hubEco)).toBe(WORKSPACE_PUSHED_STALE_MS);
    for (const key of [...PUSHED.map((n) => KEYS[n]), extraKey]) {
      fetchedAt(client, key);
      expect(staleOf(client, key)).toBe(WORKSPACE_PUSHED_STALE_MS);
    }
    // Not pinned: the bootstrap keeps its own 30 s, the projects list is not pushed, and the
    // tenant-wide lists hold other workspaces this stream says nothing about.
    for (const key of [KEYS.bootstrap, KEYS.projectsList, KEYS.workspaces, KEYS.rows, KEYS.organizations]) {
      expect(client.getQueryDefaults(key).staleTime).toBeUndefined();
    }

    handle.close();
    handle.close(); // twice is harmless
    for (const key of [KEYS.members, KEYS.flags1, extraKey]) {
      expect(staleOf(client, key)).toBe(TOOLKIT_STALE_MS);
    }
  });

  it("owns a per-ecosystem key only for the workspace's own default and hub ecosystems", () => {
    const client = new QueryClient();
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    FakeEventSource.all[0]!.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    const hubFlags = ["ecosystem-feature-flags", "eco-hub"];
    const hubFeatures = ecosystemFeatureKeys.availability("eco-hub");
    for (const key of [KEYS.flags1, KEYS.provisioned1, KEYS.flags2, KEYS.provisioned2, hubFlags, hubFeatures]) {
      fetchedAt(client, key);
    }
    // Before the workspace's ecosystems are known, nothing per-ecosystem is owned.
    expect(staleOf(client, KEYS.flags1)).toBe(TOOLKIT_STALE_MS);

    resolveEcosystems(client);
    for (const key of [KEYS.flags1, KEYS.provisioned1, hubFlags, hubFeatures]) {
      expect(staleOf(client, key)).toBe(WORKSPACE_PUSHED_STALE_MS);
    }
    // `eco-2` belongs to some other workspace: its changes go to that workspace's stream.
    expect(staleOf(client, KEYS.flags2)).toBe(TOOLKIT_STALE_MS);
    expect(staleOf(client, KEYS.provisioned2)).toBe(TOOLKIT_STALE_MS);
    handle.close();
  });

  it("is 5 minutes for data restored or fetched before the watch's first ready", () => {
    const client = new QueryClient();
    const extraKey = extraOf(SLUG);
    // Restored from IndexedDB: fetched ten minutes ago, while no stream was open.
    fetchedAt(client, extraKey, Date.now() - 10 * 60 * 1000);
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client, extra: { ecosystems: [extraKey] } });
    // Fetched while the watch is open but before the stream said `ready`.
    fetchedAt(client, KEYS.members);
    expect(staleOf(client, extraKey)).toBe(TOOLKIT_STALE_MS);
    expect(staleOf(client, KEYS.members)).toBe(TOOLKIT_STALE_MS);

    vi.advanceTimersByTime(1_000);
    FakeEventSource.all[0]!.emit("ready", "{}");
    expect(staleOf(client, extraKey)).toBe(TOOLKIT_STALE_MS);
    expect(staleOf(client, KEYS.members)).toBe(TOOLKIT_STALE_MS);

    // Refetched after `ready`: now kept current by push.
    vi.advanceTimersByTime(1_000);
    fetchedAt(client, extraKey);
    fetchedAt(client, KEYS.members);
    expect(staleOf(client, extraKey)).toBe(WORKSPACE_PUSHED_STALE_MS);
    expect(staleOf(client, KEYS.members)).toBe(WORKSPACE_PUSHED_STALE_MS);
    handle.close();
  });

  it("drops to 5 minutes while the stream reconnects, and starts again at the next ready", () => {
    const client = new QueryClient();
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    const source = FakeEventSource.all[0]!;
    source.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    fetchedAt(client, KEYS.defaultEco);
    // A second `ready` with no drop between does not move the window.
    vi.advanceTimersByTime(1_000);
    source.emit("ready", "{}");
    expect(staleOf(client, KEYS.defaultEco)).toBe(WORKSPACE_PUSHED_STALE_MS);

    // The server closes the stream and the browser reconnects: nothing is pushed meanwhile.
    source.readyState = FakeEventSource.CONNECTING;
    source.onerror?.();
    expect(staleOf(client, KEYS.defaultEco)).toBe(TOOLKIT_STALE_MS);

    // Back: the entry was fetched before this `ready`, so it keeps five minutes until refetched.
    vi.advanceTimersByTime(1_000);
    source.readyState = FakeEventSource.OPEN;
    source.emit("ready", "{}");
    expect(staleOf(client, KEYS.defaultEco)).toBe(TOOLKIT_STALE_MS);
    vi.advanceTimersByTime(1_000);
    fetchedAt(client, KEYS.defaultEco);
    expect(staleOf(client, KEYS.defaultEco)).toBe(WORKSPACE_PUSHED_STALE_MS);
    handle.close();
  });

  it("is 5 minutes while the stream is in the fallback", () => {
    const client = new QueryClient();
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    const source = FakeEventSource.all[0]!;
    source.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    fetchedAt(client, KEYS.members);
    expect(staleOf(client, KEYS.members)).toBe(WORKSPACE_PUSHED_STALE_MS);
    // A 401 on reconnect, or a server error: the stream reaches CLOSED and the watch polls.
    source.readyState = FakeEventSource.CLOSED;
    source.onerror?.();
    expect(staleOf(client, KEYS.members)).toBe(TOOLKIT_STALE_MS);
    handle.close();
  });

  it("falls back to 5 minutes for a workspace the user has left", () => {
    const client = new QueryClient();
    const OTHER = "other";
    const left = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client, extra: { ecosystems: [extraOf(SLUG)] } });
    FakeEventSource.all[0]!.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    resolveEcosystems(client);
    const leftKeys = [extraOf(SLUG), KEYS.members, KEYS.defaultEco, KEYS.ecoList, KEYS.flags1];
    for (const key of leftKeys) fetchedAt(client, key);
    left.close();

    const current = watchWorkspaceChanges({
      tenantId: T,
      slug: OTHER,
      client,
      extra: { ecosystems: [extraOf(OTHER)] },
    });
    FakeEventSource.all[1]!.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    const currentKeys = [
      extraOf(OTHER),
      KEYS.otherMembers,
      workspaceDefaultEcosystemKey(T, OTHER),
      resourceListQueryKey(T, `/${OTHER}/ecosystems`),
    ];
    for (const key of currentKeys) fetchedAt(client, key);

    // Still pinned (the pin is never removed), but no live watch owns them any more.
    for (const key of leftKeys) expect(staleOf(client, key)).toBe(TOOLKIT_STALE_MS);
    // The second watch's pins did not overwrite the first's, and its own entries are pushed.
    for (const key of currentKeys) expect(staleOf(client, key)).toBe(WORKSPACE_PUSHED_STALE_MS);
    current.close();
  });

  it("falls back to what the host had pinned on the prefix, not to 5 minutes", () => {
    const client = new QueryClient();
    const extraKey = extraOf(SLUG);
    client.setQueryDefaults(["workspace-ecosystems"], { staleTime: 60_000 });
    client.setQueryDefaults(KEYS.roles, { staleTime: (query) => (query.queryKey[1] === SLUG ? 7_000 : 0) });
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client, extra: { ecosystems: [extraKey] } });
    fetchedAt(client, extraKey);
    fetchedAt(client, KEYS.roles);
    // No `ready` yet: what the entries resolved to before the pin, a function called with the query.
    expect(staleOf(client, extraKey)).toBe(60_000);
    expect(staleOf(client, KEYS.roles)).toBe(7_000);

    FakeEventSource.all[0]!.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    fetchedAt(client, extraKey);
    expect(staleOf(client, extraKey)).toBe(WORKSPACE_PUSHED_STALE_MS);

    // Closed, and reopened: the second pin does not record our own function as the prior.
    handle.close();
    expect(staleOf(client, extraKey)).toBe(60_000);
    const again = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client, extra: { ecosystems: [extraKey] } });
    expect(staleOf(client, extraKey)).toBe(60_000);
    again.close();
  });

  it("falls back to the client's own default staleTime", () => {
    const client = new QueryClient({ defaultOptions: { queries: { staleTime: 0 } } });
    const handle = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    fetchedAt(client, KEYS.members);
    expect(staleOf(client, KEYS.members)).toBe(0);
    handle.close();
  });

  it("stays 30 minutes until the last watcher of a workspace closes", () => {
    const client = new QueryClient();
    const first = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    const second = watchWorkspaceChanges({ tenantId: T, slug: SLUG, client });
    FakeEventSource.all[0]!.emit("ready", "{}");
    FakeEventSource.all[1]!.emit("ready", "{}");
    vi.advanceTimersByTime(1_000);
    fetchedAt(client, KEYS.members);
    first.close();
    expect(staleOf(client, KEYS.members)).toBe(WORKSPACE_PUSHED_STALE_MS);
    second.close();
    expect(staleOf(client, KEYS.members)).toBe(TOOLKIT_STALE_MS);
  });
});
