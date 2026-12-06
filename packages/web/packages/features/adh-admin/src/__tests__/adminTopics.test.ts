import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import {
  ADMIN_PANES,
  ADMIN_SPLIT_PANES,
  adminPaneOf,
  HUB_CONFIG_PANES,
  type AdminPaneTopicId,
} from "../adminPanes";
import * as adminTopics from "../adminTopics";
import {
  ADMIN_TOPICS,
  ADMIN_WORKSPACES,
  adminTopicHref,
  adminTopicKey,
  isAdminActionTopic,
  adminTopicOfPath,
  adminTopicsIn,
  adminWorkspaceOfPath,
  HUB_CONFIG_OVERVIEW,
  HUB_CONFIG_SUBTOPICS,
  type AdminPageTopic,
  type AdminWorkspaceId,
} from "../adminTopics";
import { INVITATION_TOPICS } from "../panes/InvitationsPane";

// The two checks the table's tests rest on, as functions, so a test can hand each a bad list and
// see it say no (cases 1.1.17 and 1.1.18). A check that could not fail would prove nothing.

/** Whether the labels are in alphabetical order. Case-insensitive, so "AI Nodes" sorts before
 *  "Audit" the way a reader expects. */
const isAlphabetical = (labels: readonly string[]): boolean =>
  labels.every((l, i) => {
    const prev = labels[i - 1];
    return prev === undefined || prev.localeCompare(l, "en", { sensitivity: "base" }) <= 0;
  });

const WORKSPACE_IDS: readonly string[] = ["user", "admin", "hub"];

/** Whether every row names one workspace: a single id out of the three, not a list and not
 *  nothing. Takes loose rows so a test can hand it a row the type would refuse. */
const everyTopicNamesAWorkspace = (topics: readonly object[]): boolean =>
  topics.every((t) => {
    const workspace = (t as { workspace?: unknown }).workspace;
    return typeof workspace === "string" && WORKSPACE_IDS.includes(workspace);
  });

// The mockup's placement, written out: the labels each workspace lists, in order.
const USER_LABELS = ["Security", "Settings", "Sign out"];
const ADMIN_LABELS = [
  "Authentication",
  "Feature Flags",
  "Operator Access",
  "Operators",
  "Reserved Identifiers",
  "Server Bags",
];
const HUB_LABELS = [
  "AI Nodes",
  "AI Providers",
  "Audit",
  "Authentication",
  "Backend Settings",
  "Breakdown",
  "Costs",
  "Customer Data Access",
  "Feature Flags",
  "Feedback",
  "Invitations",
  "Messaging",
  "Processing Configs",
  "Server Bags",
  "Usage Limits",
  "Usage Overview",
  "Users",
];

// Every row as "<workspace>/<id>": the whole table, so a row moved, added or dropped shows.
const MOCKUP_ROWS = [
  "user/security",
  "user/settings",
  "user/sign-out",
  "admin/authentication",
  "admin/feature-flags",
  "admin/operator-access",
  "admin/operators",
  "admin/reserved-identifiers",
  "admin/server-bags",
  "hub/ai-nodes",
  "hub/llm-providers",
  "hub/audit",
  "hub/authentication",
  "hub/hub-config",
  "hub/breakdown",
  "hub/costs",
  "hub/customer-data",
  "hub/feature-flags",
  "hub/feedback",
  "hub/invitations",
  "hub/messaging",
  "hub/processing-configs",
  "hub/server-bags",
  "hub/usage",
  "hub/usage-overview",
  "hub/users",
];

const labelsIn = (workspace: AdminWorkspaceId): string[] => adminTopicsIn(workspace).map((t) => t.label);
const idsIn = (workspace: AdminWorkspaceId): string[] => adminTopicsIn(workspace).map((t) => t.id);
/** One workspace's labels in the order ADMIN_TOPICS is WRITTEN in. Not through adminTopicsIn,
 *  which sorts what it returns: a check of its result would pass on any written order. */
const writtenLabelsIn = (workspace: AdminWorkspaceId): string[] =>
  ADMIN_TOPICS.filter((t) => t.workspace === workspace).map((t) => t.label);

describe("ADMIN_WORKSPACES", () => {
  it("lists the user, admin and hub workspaces, in the menu's order", () => {
    expect(ADMIN_WORKSPACES).toEqual([
      { id: "user", label: "You", base: "/me" },
      { id: "admin", label: "Admin Configuration", base: "/admin" },
      { id: "hub", label: "Hub Configuration", base: "/hub" },
    ]);
  });

  it("reads the workspace off a path's first segment", () => {
    expect(adminWorkspaceOfPath("/me")?.id).toBe("user");
    expect(adminWorkspaceOfPath("/me/security")?.id).toBe("user");
    expect(adminWorkspaceOfPath("/admin")?.id).toBe("admin");
    expect(adminWorkspaceOfPath("/admin/operators")?.id).toBe("admin");
    expect(adminWorkspaceOfPath("/hub")?.id).toBe("hub");
    expect(adminWorkspaceOfPath("/hub/users")?.id).toBe("hub");
    expect(adminWorkspaceOfPath("/hub/hub-config/jobs")?.id).toBe("hub");
  });

  it("gives no workspace to a path under none", () => {
    expect(adminWorkspaceOfPath("/")).toBeNull();
    expect(adminWorkspaceOfPath("/hubcap")).toBeNull();
    expect(adminWorkspaceOfPath("/administrators")).toBeNull();
    expect(adminWorkspaceOfPath("/users")).toBeNull();
  });

  it("puts a page row's address under its workspace's base", () => {
    // The filter is the narrowing a host writes: adminTopicHref takes a page row only.
    const hrefs = ADMIN_TOPICS.filter((t) => !isAdminActionTopic(t)).map(adminTopicHref);
    expect(hrefs).toContain("/me/security");
    expect(hrefs).toContain("/admin/operators");
    expect(hrefs).toContain("/hub/users");
    // The split topics: the same id, an address per workspace.
    expect(hrefs).toContain("/admin/authentication");
    expect(hrefs).toContain("/hub/authentication");
    // No two page rows share an address, and none of them is Sign out's.
    expect(new Set(hrefs).size).toBe(ADMIN_TOPICS.length - 1);
    expect(hrefs).not.toContain("/me/sign-out");
  });

  it("gives every row a key, action rows too, and no two rows the same one", () => {
    const keys = ADMIN_TOPICS.map(adminTopicKey);
    expect(new Set(keys).size).toBe(ADMIN_TOPICS.length);
    // A page row's key is its address.
    for (const t of ADMIN_TOPICS) {
      if (!isAdminActionTopic(t)) expect(adminTopicKey(t)).toBe(adminTopicHref(t));
    }
  });

  // Finding f2: mapping every row of a workspace to a link sent Sign out to /me/sign-out, where
  // nothing is served. The type refuses an action row, and a cast past the type throws.
  it("refuses an action row: no address is spelled for Sign out", () => {
    const signOut = ADMIN_TOPICS.find(isAdminActionTopic)!;
    expect(signOut.id).toBe("sign-out");
    // @ts-expect-error an action row is not an AdminPageTopic
    expect(() => adminTopicHref(signOut)).toThrow(/action row/);
    expect(() => adminTopicHref(signOut as unknown as AdminPageTopic)).toThrow(/sign-out/);
    // @ts-expect-error nor is a row of unknown kind: the caller sets the action rows aside first
    expect(() => ADMIN_TOPICS.map(adminTopicHref)).toThrow(/action row/);
  });
});

describe("adminTopicOfPath", () => {
  it("finds every row that has a page by its own address", () => {
    const pages = ADMIN_TOPICS.filter((t) => !isAdminActionTopic(t));
    expect(pages.length).toBe(ADMIN_TOPICS.length - 1);
    for (const t of pages) expect(adminTopicOfPath(adminTopicHref(t)), adminTopicHref(t)).toBe(t);
  });

  // Sign out is an action row (phase 3, criterion 3.1): it has no address, so no path is "on" it.
  it("finds no row at an action row's segment", () => {
    expect(adminTopicOfPath("/me/sign-out")).toBeNull();
    expect(adminTopicOfPath("/me/sign-out/anything")).toBeNull();
  });

  it("tells apart the two rows that share an id, by the path's workspace", () => {
    for (const id of ["authentication", "feature-flags", "server-bags"]) {
      const admin = adminTopicOfPath(`/admin/${id}`);
      const hub = adminTopicOfPath(`/hub/${id}`);
      expect(admin?.id, id).toBe(id);
      expect(hub?.id, id).toBe(id);
      expect(admin?.workspace, id).toBe("admin");
      expect(hub?.workspace, id).toBe("hub");
      expect(admin, id).not.toBe(hub);
    }
  });

  it("finds a topic from the address of one of its parts", () => {
    expect(adminTopicOfPath("/hub/hub-config/jobs")?.id).toBe("hub-config");
    expect(adminTopicOfPath("/hub/customer-data/requests")?.id).toBe("customer-data");
  });

  it("finds no row for a path that is on none", () => {
    // Under no workspace.
    expect(adminTopicOfPath("/")).toBeNull();
    expect(adminTopicOfPath("/authentication")).toBeNull();
    expect(adminTopicOfPath("/hubcap/users")).toBeNull();
    // A workspace's bare address.
    expect(adminTopicOfPath("/hub")).toBeNull();
    expect(adminTopicOfPath("/hub/")).toBeNull();
    // A segment that is a topic, but of another workspace.
    expect(adminTopicOfPath("/admin/users")).toBeNull();
    expect(adminTopicOfPath("/hub/operators")).toBeNull();
    expect(adminTopicOfPath("/me/authentication")).toBeNull();
    // Not a whole segment.
    expect(adminTopicOfPath("/hub/user")).toBeNull();
    expect(adminTopicOfPath("/hub/users-x")).toBeNull();
  });
});

describe("the topic table's workspaces", () => {
  // 1.1.1
  it("every topic names a workspace", () => {
    for (const t of ADMIN_TOPICS) expect(t.workspace, t.label).toBeTruthy();
    expect(everyTopicNamesAWorkspace(ADMIN_TOPICS)).toBe(true);
  });

  // 1.1.2
  it("every topic's workspace is one of the three", () => {
    expect(ADMIN_WORKSPACES.map((w) => w.id)).toEqual(WORKSPACE_IDS);
    for (const t of ADMIN_TOPICS) expect(WORKSPACE_IDS, t.label).toContain(t.workspace);
  });

  // 1.1.3
  it("a topic's workspace is one id, not a list", () => {
    for (const t of ADMIN_TOPICS) {
      expect(typeof t.workspace, t.label).toBe("string");
      expect(Array.isArray(t.workspace), t.label).toBe(false);
      // One id exactly: not two joined in one string either.
      expect(WORKSPACE_IDS.filter((id) => id === t.workspace), t.label).toHaveLength(1);
    }
  });

  // 1.1.4
  it("the source names no category", () => {
    const source = readFileSync(join(__dirname, "..", "adminTopics.ts"), "utf8");
    expect(source.length).toBeGreaterThan(0);
    expect(source).not.toMatch(/category/i);
    expect(source).not.toMatch(/categories/i);
  });

  // 1.1.5
  it("the module exports no category list or lookup", () => {
    const names = Object.keys(adminTopics);
    expect(names).not.toContain("ADMIN_CATEGORIES");
    expect(names).not.toContain("adminCategoryOf");
    expect(names.filter((n) => /categor/i.test(n))).toEqual([]);
    for (const t of ADMIN_TOPICS) expect(t, t.label).not.toHaveProperty("category");
  });

  // 1.1.6
  it("the module exports no category selection hook", () => {
    const names = Object.keys(adminTopics);
    expect(names).not.toContain("useAdminCategorySelection");
    // No hook at all: the topic table is plain data and functions.
    expect(names.filter((n) => /^use[A-Z]/.test(n))).toEqual([]);
  });

  // 1.1.7
  it("the user workspace's topics", () => {
    expect(labelsIn("user")).toEqual(USER_LABELS);
    expect(idsIn("user")).toEqual(["security", "settings", "sign-out"]);
  });

  // 1.1.8
  it("the admin workspace's topics", () => {
    expect(labelsIn("admin")).toEqual(ADMIN_LABELS);
    expect(idsIn("admin")).toEqual([
      "authentication",
      "feature-flags",
      "operator-access",
      "operators",
      "reserved-identifiers",
      "server-bags",
    ]);
  });

  // 1.1.9
  it("the hub workspace's topics", () => {
    expect(labelsIn("hub")).toEqual(HUB_LABELS);
    expect(idsIn("hub")).toEqual([
      "ai-nodes",
      "llm-providers",
      "audit",
      "authentication",
      "hub-config",
      "breakdown",
      "costs",
      "customer-data",
      "feature-flags",
      "feedback",
      "invitations",
      "messaging",
      "processing-configs",
      "server-bags",
      "usage",
      "usage-overview",
      "users",
    ]);
  });

  // 1.1.10
  it("Authentication, Feature Flags and Server Bags are in admin and hub", () => {
    for (const id of ["authentication", "feature-flags", "server-bags"]) {
      const rows = ADMIN_TOPICS.filter((t) => t.id === id);
      // Two rows, one workspace each: never one row naming both.
      expect(rows.map((t) => t.workspace).sort(), id).toEqual(["admin", "hub"]);
      expect(new Set(rows.map((t) => t.label)).size, id).toBe(1);
    }
    // And only those three are in more than one workspace.
    const counts = new Map<string, number>();
    for (const t of ADMIN_TOPICS) counts.set(t.id, (counts.get(t.id) ?? 0) + 1);
    expect([...counts].filter(([, n]) => n > 1).map(([id]) => id).sort()).toEqual([
      "authentication",
      "feature-flags",
      "server-bags",
    ]);
  });

  // 1.1.11
  it("Backend Settings carries its ten groups", () => {
    const topic = adminTopicsIn("hub").find((t) => t.label === "Backend Settings");
    expect(topic?.subtopics).toBe(HUB_CONFIG_SUBTOPICS);
    expect(topic?.subtopics?.map((p) => p.id)).toEqual([
      "jobs",
      "chat",
      "games",
      "general",
      "integrations",
      "catalog",
      "limits",
      "usage",
      "visitor",
      "web-search",
    ]);
    expect(topic?.overviewHelp).toBe(HUB_CONFIG_OVERVIEW);
  });

  // 1.1.12
  it("Customer Data Access carries its three parts", () => {
    const topic = adminTopicsIn("hub").find((t) => t.label === "Customer Data Access");
    expect(topic?.id).toBe("customer-data");
    expect(topic?.subtopics?.map((p) => p.id)).toEqual(["emergency", "requests", "history"]);
    expect(topic?.overviewHelp).toBeTruthy();
  });

  // 1.1.13
  it("the table is exactly the mockup's 26 rows", () => {
    expect(MOCKUP_ROWS).toHaveLength(26);
    expect(ADMIN_TOPICS).toHaveLength(26);
    expect(ADMIN_TOPICS.map((t) => `${t.workspace}/${t.id}`).sort()).toEqual([...MOCKUP_ROWS].sort());
    // Nothing outside the three lists, and no parts on any topic but the two that have them.
    expect(labelsIn("user").length + labelsIn("admin").length + labelsIn("hub").length).toBe(26);
    expect(ADMIN_TOPICS.filter((t) => t.subtopics).map((t) => t.id).sort()).toEqual([
      "customer-data",
      "hub-config",
    ]);
  });

  // 4.1.1. Sync table enrolment lives in the hub, under the ecosystem; the console has no sync
  // topic in any of its three workspaces.
  it("has no Sync Tables topic in any workspace", () => {
    for (const workspace of ADMIN_WORKSPACES) {
      const topics = adminTopicsIn(workspace.id);
      expect(topics.length, workspace.id).toBeGreaterThan(0);
      for (const topic of topics) {
        expect(topic.id as string, adminTopicKey(topic)).not.toMatch(/sync/i);
      }
    }
    expect(ADMIN_TOPICS.map((t) => t.id as string)).not.toContain("sync");
    expect(ADMIN_TOPICS.map((t) => t.id as string)).not.toContain("sync-tables");
  });

  // 4.1.2
  it("no topic is labelled Sync Tables or Sync", () => {
    const labels = ADMIN_TOPICS.map((t) => t.label);
    expect(labels.length).toBeGreaterThan(0);
    for (const label of labels) {
      expect(label.trim().toLowerCase(), label).not.toBe("sync tables");
      expect(label.trim().toLowerCase(), label).not.toBe("sync");
    }
  });

  // 1.1.14, 1.1.15, 1.1.16. The written order of ADMIN_TOPICS, which a host may loop over
  // directly: adminTopicsIn sorts its own result, so checking that alone could never fail.
  describe("each workspace's list is written in alphabetical order", () => {
    const cases: [AdminWorkspaceId, readonly string[]][] = [
      ["user", USER_LABELS],
      ["admin", ADMIN_LABELS],
      ["hub", HUB_LABELS],
    ];
    it.each(cases)("%s", (workspace, labels) => {
      const written = writtenLabelsIn(workspace);
      expect(written.length).toBeGreaterThan(0);
      expect(isAlphabetical(written)).toBe(true);
      // The mockup's list, row for row, with no sort between the table and the check.
      expect(written).toEqual(labels);
      // And the sorted view is that same order.
      expect(labelsIn(workspace)).toEqual(written);
    });
  });

  it("the table is written workspace by workspace, in the menu's order", () => {
    const order = ADMIN_WORKSPACES.map((w) => w.id);
    const ranks = ADMIN_TOPICS.map((t) => order.indexOf(t.workspace));
    expect(ranks).toEqual([...ranks].sort((a, b) => a - b));
  });

  it("the written-order check sees a row written out of place, which the sorted view hides", () => {
    // A hub row dropped between "AI Nodes" and "AI Providers".
    const hub = ADMIN_TOPICS.filter((t) => t.workspace === "hub");
    const drifted = [hub[0]!, { ...hub[0]!, label: "Zebra" }, ...hub.slice(1)];
    expect(isAlphabetical(drifted.map((t) => t.label))).toBe(false);
  });

  // 1.1.17
  it("the alphabetical check rejects a list put out of order", () => {
    for (const labels of [USER_LABELS, ADMIN_LABELS, HUB_LABELS]) {
      expect(isAlphabetical(labels)).toBe(true);
      // The first row moved to the end.
      expect(isAlphabetical([...labels.slice(1), labels[0]!])).toBe(false);
      // Two neighbours swapped.
      expect(isAlphabetical([labels[1]!, labels[0]!, ...labels.slice(2)])).toBe(false);
    }
    expect(isAlphabetical(["Users", "Audit"])).toBe(false);
  });

  // 1.1.18
  it("the workspace check rejects a topic with none", () => {
    const { workspace: _dropped, ...noWorkspace } = ADMIN_TOPICS[0]!;
    expect(everyTopicNamesAWorkspace([...ADMIN_TOPICS, noWorkspace])).toBe(false);
    expect(everyTopicNamesAWorkspace([{ ...ADMIN_TOPICS[0]!, workspace: undefined }])).toBe(false);
    expect(everyTopicNamesAWorkspace([{ ...ADMIN_TOPICS[0]!, workspace: "" }])).toBe(false);
    // And a workspace that is not one of the three, or is a list of them.
    expect(everyTopicNamesAWorkspace([{ ...ADMIN_TOPICS[0]!, workspace: "access" }])).toBe(false);
    expect(everyTopicNamesAWorkspace([{ ...ADMIN_TOPICS[0]!, workspace: ["admin", "hub"] }])).toBe(false);
  });
});

describe("Backend Settings (the hub-config topic)", () => {
  // 1.5.1
  it("hub-config is labelled Backend Settings", () => {
    const rows = ADMIN_TOPICS.filter((t) => t.id === "hub-config");
    expect(rows).toHaveLength(1);
    expect(rows[0]!.label).toBe("Backend Settings");
  });

  // 1.5.2
  it("no topic is labelled Hub Config", () => {
    for (const t of ADMIN_TOPICS) {
      expect(t.label).not.toMatch(/hub config/i);
      expect(t.description).not.toMatch(/hub config/i);
      expect(t.overviewHelp ?? "").not.toMatch(/hub config/i);
      for (const p of t.subtopics ?? []) expect(p.label).not.toMatch(/hub config/i);
    }
    expect(HUB_CONFIG_OVERVIEW).not.toMatch(/hub config/i);
  });

  // 1.5.3
  it("Backend Settings keeps the hub-config segment", () => {
    const topic = ADMIN_TOPICS.find((t) => t.label === "Backend Settings");
    expect(topic?.id).toBe("hub-config");
    expect(topic?.workspace).toBe("hub");
    expect(adminTopicHref(topic!)).toBe("/hub/hub-config");
  });

  // A hand copy of the backend registry's HUB_SETTING_GROUPS ids (adhbackend
  // lib/hubSettings/registry.ts); nothing shared exports them, so a backend rename must be copied
  // here and into HUB_CONFIG_SUBTOPICS by hand. Each is the `group` the API sends.
  const REGISTRY_GROUPS = [
    "jobs",
    "integrations",
    "usage",
    "chat",
    "games",
    "visitor",
    "catalog",
    "limits",
    "general",
    "webSearch",
  ];

  it("opens every settings group as a topic list, with an overview while none is chosen", () => {
    const topic = adminTopicOfPath("/hub/hub-config");
    expect(topic?.subtopics).toBe(HUB_CONFIG_SUBTOPICS);
    expect(HUB_CONFIG_SUBTOPICS.map((p) => p.group).sort()).toEqual([...REGISTRY_GROUPS].sort());
    expect(topic?.overviewHelp).toBe(HUB_CONFIG_OVERVIEW);
  });

  it("names each page with a kebab-case URL segment", () => {
    for (const p of HUB_CONFIG_SUBTOPICS) expect(p.id).toMatch(/^[a-z]+(-[a-z]+)*$/);
    expect(HUB_CONFIG_SUBTOPICS.find((p) => p.group === "webSearch")?.id).toBe("web-search");
  });

  it("lists the groups by label, in alphabetical order", () => {
    expect(HUB_CONFIG_SUBTOPICS.map((p) => p.label)).toEqual([
      "Background jobs",
      "Chat",
      "Games",
      "General",
      "Integrations",
      "Model catalog",
      "Request limits",
      "Usage",
      "Visitors",
      "Web search",
    ]);
  });

  it("gives every group a pane, and no pane to a group it does not list", () => {
    const ids = HUB_CONFIG_SUBTOPICS.map((p) => p.id);
    for (const id of ids) expect(HUB_CONFIG_PANES[id]).toBeDefined();
    expect(Object.keys(HUB_CONFIG_PANES).sort()).toEqual([...ids].sort());
  });
});

describe("every other admin list is alphabetical", () => {
  it("each topic's own parts", () => {
    for (const t of ADMIN_TOPICS) {
      if (t.subtopics) expect(isAlphabetical(t.subtopics.map((p) => p.label))).toBe(true);
    }
  });

  it("the Invitations pane's sub-topics", () => {
    expect(isAlphabetical(INVITATION_TOPICS.map((t) => t.label))).toBe(true);
  });
});

describe("action rows", () => {
  it("Sign out is the one action row, in the user workspace", () => {
    const actions = ADMIN_TOPICS.filter(isAdminActionTopic);
    expect(actions.map((t) => `${t.workspace}/${t.id}`)).toEqual(["user/sign-out"]);
    expect(actions[0]!.label).toBe("Sign out");
  });

  it("Security and Settings are pages, not actions", () => {
    for (const path of ["/me/security", "/me/settings"]) {
      const topic = adminTopicOfPath(path);
      expect(topic, path).not.toBeNull();
      expect(isAdminActionTopic(topic!), path).toBe(false);
    }
  });

  it("an action row has no parts and no pane", () => {
    for (const topic of ADMIN_TOPICS.filter(isAdminActionTopic)) {
      expect(topic.subtopics).toBeUndefined();
      expect(adminPaneOf(topic)).toBeNull();
    }
  });
});

describe("ADMIN_TOPICS / ADMIN_PANES", () => {
  const signOut = adminTopicsIn("user").find((t) => t.id === "sign-out")!;

  it("gives every topic a pane, but for Sign out, which is an action and has none", () => {
    expect(signOut.id).toBe("sign-out");
    for (const topic of ADMIN_TOPICS) {
      if (topic === signOut) continue;
      expect(adminPaneOf(topic), adminTopicKey(topic)).not.toBeNull();
      expect(adminPaneOf(topic), adminTopicKey(topic)).toBeDefined();
    }
    expect(adminPaneOf(signOut)).toBeNull();
    expect(Object.keys(ADMIN_PANES)).not.toContain("sign-out");
    expect(adminPaneOf(adminTopicOfPath("/me/settings")!)).toBe(ADMIN_PANES.settings);
  });

  // 4.1.9. Removing the sync pane left no topic without a pane and no pane without a topic.
  it("every topic still has a pane, and every pane a topic", () => {
    const topicIds = new Set<string>(ADMIN_TOPICS.map((t) => t.id));
    for (const topic of ADMIN_TOPICS) {
      if (isAdminActionTopic(topic)) continue;
      expect(adminPaneOf(topic), adminTopicKey(topic)).toBeTruthy();
    }
    for (const id of Object.keys(ADMIN_PANES)) expect(topicIds.has(id), id).toBe(true);
    for (const id of Object.keys(ADMIN_SPLIT_PANES)) expect(topicIds.has(id), id).toBe(true);
  });

  // 4.1.3
  it("ADMIN_PANES registers no sync pane", () => {
    const ids = [...Object.keys(ADMIN_PANES), ...Object.keys(ADMIN_SPLIT_PANES)];
    expect(ids.length).toBeGreaterThan(0);
    for (const id of ids) expect(id, id).not.toMatch(/^sync(-tables)?$/);
    const panes = [
      ...Object.values(ADMIN_PANES),
      ...Object.values(ADMIN_SPLIT_PANES).flatMap((byWorkspace) => Object.values(byWorkspace)),
    ];
    for (const pane of panes) expect(pane.name).not.toBe("SyncPane");
  });

  it("reads a row's pane out of ADMIN_PANES by the row's id", () => {
    const paneIds: AdminPaneTopicId[] = [];
    for (const topic of ADMIN_TOPICS) {
      // The narrowing a host writes: once Sign out and the split topics are set aside, the id
      // indexes the map.
      if (topic.id === "sign-out" || topic.id in ADMIN_SPLIT_PANES) continue;
      const id = topic.id as AdminPaneTopicId;
      paneIds.push(id);
      expect(adminPaneOf(topic), adminTopicKey(topic)).toBe(ADMIN_PANES[id]);
    }
    expect([...new Set(paneIds)].sort()).toEqual(Object.keys(ADMIN_PANES).sort());
  });

  it("has no pane orphaned from a topic", () => {
    const topicIds = new Set<string>(ADMIN_TOPICS.map((t) => t.id));
    for (const id of Object.keys(ADMIN_PANES)) expect(topicIds.has(id), id).toBe(true);
    // The split map, both levels: each id has a row in each workspace it holds a pane for.
    for (const [id, panes] of Object.entries(ADMIN_SPLIT_PANES)) {
      for (const workspace of Object.keys(panes)) {
        const base = ADMIN_WORKSPACES.find((w) => w.id === workspace)!.base;
        expect(adminTopicOfPath(`${base}/${id}`)?.id, `${base}/${id}`).toBe(id);
      }
    }
  });

  // Cases 2.1.21, 2.2.17 and 2.3.21: each split topic is one pane behind both workspaces' rows,
  // mounted as a different component in each, and a workspace's row never gets the other's.
  it("gives a topic in two workspaces a pane for each, and they differ", () => {
    expect(Object.keys(ADMIN_SPLIT_PANES).sort()).toEqual(["authentication", "feature-flags", "server-bags"]);
    // One id cannot key two panes, so the one-pane map holds none of the three.
    for (const id of Object.keys(ADMIN_SPLIT_PANES)) expect(Object.keys(ADMIN_PANES)).not.toContain(id);
    expect(Object.keys(ADMIN_PANES)).toHaveLength(
      new Set(ADMIN_TOPICS.map((t) => t.id)).size - 1 - Object.keys(ADMIN_SPLIT_PANES).length,
    );
    for (const [id, panes] of Object.entries(ADMIN_SPLIT_PANES)) {
      expect(Object.keys(panes).sort(), id).toEqual(["admin", "hub"]);
      expect(panes.admin, id).not.toBe(panes.hub);
      expect(adminPaneOf(adminTopicOfPath(`/admin/${id}`)!), id).toBe(panes.admin);
      expect(adminPaneOf(adminTopicOfPath(`/hub/${id}`)!), id).toBe(panes.hub);
    }
    // The six are six components: no pane is mounted for two topics either.
    const all = Object.values(ADMIN_SPLIT_PANES).flatMap((p) => [p.admin, p.hub]);
    expect(new Set(all).size).toBe(6);
  });

  it("a split topic's two rows describe different things", () => {
    for (const id of Object.keys(ADMIN_SPLIT_PANES)) {
      const admin = adminTopicOfPath(`/admin/${id}`)!;
      const hub = adminTopicOfPath(`/hub/${id}`)!;
      expect(admin.label, id).toBe(hub.label);
      expect(admin.description, id).not.toBe(hub.description);
    }
  });
});

describe("AI processing topics", () => {
  it("registers ai-nodes and processing-configs, each with a pane", () => {
    for (const id of ["ai-nodes", "processing-configs"]) {
      const topic = adminTopicOfPath(`/hub/${id}`);
      expect(topic?.label).toBeTruthy();
      expect(adminPaneOf(topic!)).not.toBeNull();
    }
  });
});

describe("the operator's provider catalog (phase 8)", () => {
  it("keeps the llm-providers id with the label AI Providers", () => {
    const topic = adminTopicOfPath("/hub/llm-providers");
    expect(topic?.label).toBe("AI Providers");
    expect(topic?.workspace).toBe("hub");
    expect(ADMIN_PANES["llm-providers"]).toBeDefined();
  });
});
