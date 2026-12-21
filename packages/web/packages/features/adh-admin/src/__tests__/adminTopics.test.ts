import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import {
  ADMIN_PANES,
  ADMIN_SETTINGS_PANES,
  ADMIN_SPLIT_PANES,
  adminPaneOf,
  HUB_AI_PANES,
  HUB_SETTINGS_PANES,
  type AdminPaneTopicId,
} from "../adminPanes";
import * as adminTopics from "../adminTopics";
import {
  ADMIN_TOPICS,
  ADMIN_WORKSPACES,
  adminTopicHref,
  adminTopicKey,
  adminTopicOfPath,
  adminTopicsIn,
  adminWorkspaceOfPath,
  ADMIN_SETTINGS_OVERVIEW,
  ADMIN_SETTINGS_SUBTOPICS,
  HUB_AI_OVERVIEW,
  HUB_AI_SUBTOPICS,
  HUB_CONFIG_SUBTOPICS,
  HUB_SETTINGS_OVERVIEW,
  HUB_SETTINGS_SUBTOPICS,
  type AdminTopic,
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
const USER_LABELS = ["Security", "Settings"];
const ADMIN_LABELS = ["Operator Access", "Operators", "Reserved Identifiers", "Settings"];
const HUB_LABELS = [
  "AI",
  "Audit",
  "Breakdown",
  "Costs",
  "Customer Data Access",
  "Feedback",
  "Invitations",
  "Messaging",
  "Settings",
  "Usage Limits",
  "Usage Overview",
  "Users",
];

// Every row as "<workspace>/<id>": the whole table, so a row moved, added or dropped shows.
const MOCKUP_ROWS = [
  "user/security",
  "user/settings",
  "admin/operator-access",
  "admin/operators",
  "admin/reserved-identifiers",
  "admin/settings",
  "hub/ai",
  "hub/audit",
  "hub/breakdown",
  "hub/costs",
  "hub/customer-data",
  "hub/feedback",
  "hub/invitations",
  "hub/messaging",
  "hub/settings",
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
    expect(adminWorkspaceOfPath("/hub/settings/jobs")?.id).toBe("hub");
  });

  it("gives no workspace to a path under none", () => {
    expect(adminWorkspaceOfPath("/")).toBeNull();
    expect(adminWorkspaceOfPath("/hubcap")).toBeNull();
    expect(adminWorkspaceOfPath("/administrators")).toBeNull();
    expect(adminWorkspaceOfPath("/users")).toBeNull();
  });

  it("puts a row's address under its workspace's base", () => {
    const hrefs = ADMIN_TOPICS.map(adminTopicHref);
    expect(hrefs).toContain("/me/security");
    expect(hrefs).toContain("/admin/operators");
    expect(hrefs).toContain("/hub/users");
    // The split topic: the same id, an address per workspace.
    expect(hrefs).toContain("/me/settings");
    expect(hrefs).toContain("/admin/settings");
    expect(hrefs).toContain("/hub/settings");
    // No two rows share an address, and none of them is /me/sign-out.
    expect(new Set(hrefs).size).toBe(ADMIN_TOPICS.length);
    expect(hrefs).not.toContain("/me/sign-out");
  });

  it("gives every row a key, and no two rows the same one", () => {
    const keys = ADMIN_TOPICS.map(adminTopicKey);
    expect(new Set(keys).size).toBe(ADMIN_TOPICS.length);
    // A row's key is its address.
    for (const t of ADMIN_TOPICS) expect(adminTopicKey(t)).toBe(adminTopicHref(t));
  });

  // Phase 5, D1: with no action rows, adminTopicHref takes any row and never throws.
  it("every row has an href", () => {
    expect(ADMIN_TOPICS.length).toBeGreaterThan(0);
    for (const t of ADMIN_TOPICS) {
      expect(() => adminTopicHref(t), adminTopicKey(t)).not.toThrow();
      const base = ADMIN_WORKSPACES.find((w) => w.id === t.workspace)!.base;
      expect(adminTopicHref(t), adminTopicKey(t)).toBe(`${base}/${t.id}`);
    }
    // The whole list maps to links with no filter first.
    expect(() => ADMIN_TOPICS.map(adminTopicHref)).not.toThrow();
  });
});

describe("adminTopicOfPath", () => {
  it("finds every row by its own address", () => {
    for (const t of ADMIN_TOPICS) expect(adminTopicOfPath(adminTopicHref(t)), adminTopicHref(t)).toBe(t);
  });

  // 5.1.5. Sign out is not a row (phase 5, D1), so /me/sign-out is a segment that is no topic of
  // the user workspace, and no path there selects anything.
  it("5.1.5: adminTopicOfPath('/me/sign-out') selects nothing", () => {
    expect(adminTopicOfPath("/me/sign-out")).toBeNull();
    expect(adminTopicOfPath("/me/sign-out/anything")).toBeNull();
  });

  // 5.1.9
  it("5.1.9: /me/security selects the Security row", () => {
    const topic = adminTopicOfPath("/me/security");
    expect(topic).not.toBeNull();
    expect(topic).toBe(adminTopicsIn("user").find((t) => t.label === "Security"));
    expect(topic?.workspace).toBe("user");
    expect(topic?.id).toBe("security");
    expect(topic?.label).toBe("Security");
  });

  // 5.1.10
  it("5.1.10: /me/settings selects the Settings row", () => {
    const topic = adminTopicOfPath("/me/settings");
    expect(topic).not.toBeNull();
    expect(topic).toBe(adminTopicsIn("user").find((t) => t.label === "Settings"));
    expect(topic?.workspace).toBe("user");
    expect(topic?.id).toBe("settings");
    expect(topic?.label).toBe("Settings");
  });

  it("tells apart the three rows that share an id, by the path's workspace", () => {
    const user = adminTopicOfPath("/me/settings");
    const admin = adminTopicOfPath("/admin/settings");
    const hub = adminTopicOfPath("/hub/settings");
    expect([user?.workspace, admin?.workspace, hub?.workspace]).toEqual(["user", "admin", "hub"]);
    for (const row of [user, admin, hub]) expect(row?.id).toBe("settings");
    expect(new Set([user, admin, hub]).size).toBe(3);
  });

  it("finds a topic from the address of one of its parts", () => {
    expect(adminTopicOfPath("/hub/settings/jobs")?.id).toBe("settings");
    expect(adminTopicOfPath("/hub/settings/oauth")?.workspace).toBe("hub");
    expect(adminTopicOfPath("/admin/settings/oauth")?.workspace).toBe("admin");
    expect(adminTopicOfPath("/hub/ai/ai-nodes")?.id).toBe("ai");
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
    expect(idsIn("user")).toEqual(["security", "settings"]);
  });

  // 1.1.8 (2.1: Authentication, Feature Flags and Server Bags are Settings' parts now)
  it("the admin workspace's topics", () => {
    expect(labelsIn("admin")).toEqual(ADMIN_LABELS);
    expect(idsIn("admin")).toEqual(["operator-access", "operators", "reserved-identifiers", "settings"]);
  });

  // 1.1.9 (2.2, 2.3)
  it("the hub workspace's topics", () => {
    expect(labelsIn("hub")).toEqual(HUB_LABELS);
    expect(idsIn("hub")).toEqual([
      "ai",
      "audit",
      "breakdown",
      "costs",
      "customer-data",
      "feedback",
      "invitations",
      "messaging",
      "settings",
      "usage",
      "usage-overview",
      "users",
    ]);
  });

  // 1.1.10 (2.1.10, 2.2.13): Settings is the one id in more than one workspace, once in each.
  it("Settings is in all three workspaces, once each, and is the only id in more than one", () => {
    const rows = ADMIN_TOPICS.filter((t) => t.id === "settings");
    expect(rows.map((t) => t.workspace)).toEqual(["user", "admin", "hub"]);
    for (const w of ["user", "admin", "hub"] as const) {
      expect(labelsIn(w).filter((l) => l === "Settings"), w).toHaveLength(1);
    }
    const counts = new Map<string, number>();
    for (const t of ADMIN_TOPICS) counts.set(t.id, (counts.get(t.id) ?? 0) + 1);
    expect([...counts].filter(([, n]) => n > 1).map(([id]) => id)).toEqual(["settings"]);
  });

  // 1.1.11
  it("the hub's Settings carries its ten backend settings groups", () => {
    const topic = adminTopicOfPath("/hub/settings");
    for (const group of HUB_CONFIG_SUBTOPICS) expect(topic?.subtopics).toContain(group);
    expect(topic?.overviewHelp).toBe(HUB_SETTINGS_OVERVIEW);
  });

  // 1.1.12
  it("Customer Data Access carries its three parts", () => {
    const topic = adminTopicsIn("hub").find((t) => t.label === "Customer Data Access");
    expect(topic?.id).toBe("customer-data");
    expect(topic?.subtopics?.map((p) => p.id)).toEqual(["emergency", "requests", "history"]);
    expect(topic?.overviewHelp).toBeTruthy();
  });

  // 1.1.13 (2.1-2.3: seven topic rows became parts, three topics took them)
  it("the table is exactly the 18 rows", () => {
    expect(MOCKUP_ROWS).toHaveLength(18);
    expect(ADMIN_TOPICS).toHaveLength(18);
    expect(ADMIN_TOPICS.map((t) => `${t.workspace}/${t.id}`).sort()).toEqual([...MOCKUP_ROWS].sort());
    // Nothing outside the three lists, and no parts on any topic but the four that have them.
    expect(labelsIn("user").length + labelsIn("admin").length + labelsIn("hub").length).toBe(18);
    expect(ADMIN_TOPICS.filter((t) => t.subtopics).map(adminTopicKey).sort()).toEqual([
      "/admin/settings",
      "/hub/ai",
      "/hub/customer-data",
      "/hub/settings",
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
    // A hub row dropped between "AI" and "Audit".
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

/** Whether a topic's parts are exactly these labels, in this order: the check the Settings and AI
 *  cases rest on, as a function, so a test can hand it a wrong list and see it say no. */
const partsAre = (topic: AdminTopic | null, labels: readonly string[]): boolean =>
  JSON.stringify(topic?.subtopics?.map((p) => p.label) ?? null) === JSON.stringify(labels);

/** The parts an overview text leaves out, by label, case-insensitive. */
const partsMissingFrom = (overview: string, topic: AdminTopic | null): string[] =>
  (topic?.subtopics ?? []).map((p) => p.label).filter((l) => !overview.toLowerCase().includes(l.toLowerCase()));

const MOVED_TO_SETTINGS = ["authentication", "feature-flags", "server-bags"];
const ADMIN_SETTINGS_LABELS = ["Feature Flags", "OAuth", "Server Bags", "Sign-in"];

describe("Admin Configuration's Settings topic (2.1)", () => {
  const topic = adminTopicOfPath("/admin/settings");

  it("2.1.1: the admin workspace lists a Settings topic", () => {
    expect(topic?.workspace).toBe("admin");
    expect(topic?.label).toBe("Settings");
    expect(labelsIn("admin")).toContain("Settings");
  });

  it("2.1.2, 2.1.3: its parts are exactly Feature Flags, OAuth, Server Bags and Sign-in, in that order", () => {
    expect(partsAre(topic, ADMIN_SETTINGS_LABELS)).toBe(true);
    expect(topic?.subtopics?.map((p) => p.id)).toEqual(["feature-flags", "oauth", "server-bags", "sign-in"]);
    expect(isAlphabetical(ADMIN_SETTINGS_LABELS)).toBe(true);
    // The check says no to a part added, dropped or moved.
    expect(partsAre(topic, [...ADMIN_SETTINGS_LABELS, "AI"])).toBe(false);
    expect(partsAre(topic, ["Feature Flags", "OAuth", "Server Bags"])).toBe(false);
    expect(partsAre(topic, ["OAuth", "Feature Flags", "Server Bags", "Sign-in"])).toBe(false);
  });

  it("2.1.4-2.1.6: Authentication, Feature Flags and Server Bags are no admin topics of their own", () => {
    for (const id of MOVED_TO_SETTINGS) {
      expect(idsIn("admin"), id).not.toContain(id);
      expect(adminTopicOfPath(`/admin/${id}`), id).toBeNull();
    }
    for (const label of ["Authentication", "Feature Flags", "Server Bags", "OAuth"]) {
      expect(labelsIn("admin"), label).not.toContain(label);
    }
  });

  it("2.1.7-2.1.9: each part opens its pane", async () => {
    const { AdminAuthenticationPane } = await import("../panes/AuthenticationPane");
    const { AdminFeatureFlagsPane } = await import("../panes/FeatureFlagsPane");
    const { AdminServerBagsPane } = await import("../panes/ServerBagsPane");
    expect(ADMIN_SETTINGS_PANES.oauth).toBe(AdminAuthenticationPane);
    expect(ADMIN_SETTINGS_PANES["feature-flags"]).toBe(AdminFeatureFlagsPane);
    expect(ADMIN_SETTINGS_PANES["server-bags"]).toBe(AdminServerBagsPane);
    expect(Object.keys(ADMIN_SETTINGS_PANES).sort()).toEqual(ADMIN_SETTINGS_SUBTOPICS.map((p) => p.id).sort());
  });

  it("2.1.10: Settings is listed once in the admin workspace", () => {
    expect(ADMIN_TOPICS.filter((t) => t.workspace === "admin" && t.id === "settings")).toHaveLength(1);
  });

  it("2.1.11: adminTopics.ts defines the topic, its parts and its overview", () => {
    expect(topic?.subtopics).toBe(ADMIN_SETTINGS_SUBTOPICS);
    expect(topic?.overviewHelp).toBe(ADMIN_SETTINGS_OVERVIEW);
    expect(adminTopicHref(topic!)).toBe("/admin/settings");
  });
});

const HUB_SETTINGS_LABELS = [
  "Background jobs",
  "Chat",
  "Feature Flags",
  "Games",
  "General",
  "Integrations",
  "Model catalog",
  "OAuth",
  "Request limits",
  "Server Bags",
  "Sign-in",
  "Usage",
  "Visitors",
  "Web search",
];

describe("Hub Configuration's Settings topic (2.2)", () => {
  const topic = adminTopicOfPath("/hub/settings");

  it("2.2.1, 2.2.2: the former Backend Settings is labelled Settings, and nothing is labelled Backend Settings", () => {
    expect(topic?.workspace).toBe("hub");
    expect(topic?.label).toBe("Settings");
    for (const t of ADMIN_TOPICS) {
      expect(t.label).not.toMatch(/backend settings|hub config/i);
      expect(t.overviewHelp ?? "").not.toMatch(/backend settings|hub config/i);
    }
    expect(idsIn("hub")).not.toContain("hub-config");
    expect(adminTopicOfPath("/hub/hub-config")).toBeNull();
  });

  it("2.2.3: its parts include all ten settings groups", () => {
    const ids = topic?.subtopics?.map((p) => p.id) ?? [];
    for (const group of HUB_CONFIG_SUBTOPICS) expect(ids, group.id).toContain(group.id);
  });

  it("2.2.4: its parts include Feature Flags, OAuth and Server Bags", () => {
    const labels = topic?.subtopics?.map((p) => p.label) ?? [];
    for (const label of ["Feature Flags", "OAuth", "Server Bags"]) expect(labels).toContain(label);
  });

  it("2.2.5, 2.2.6: it has exactly fourteen parts, alphabetical across groups and the four", () => {
    expect(topic?.subtopics).toHaveLength(14);
    expect(partsAre(topic, HUB_SETTINGS_LABELS)).toBe(true);
    expect(isAlphabetical(HUB_SETTINGS_LABELS)).toBe(true);
    // The three put after the groups, as a merge without a sort would leave them, is refused.
    const unsorted = [...HUB_CONFIG_SUBTOPICS.map((p) => p.label), "Feature Flags", "OAuth", "Server Bags", "Sign-in"];
    expect(isAlphabetical(unsorted)).toBe(false);
    expect(partsAre(topic, unsorted)).toBe(false);
  });

  it("2.2.7-2.2.9: Authentication, Feature Flags and Server Bags are no hub topics of their own", () => {
    for (const id of MOVED_TO_SETTINGS) {
      expect(idsIn("hub"), id).not.toContain(id);
      expect(adminTopicOfPath(`/hub/${id}`), id).toBeNull();
    }
    for (const label of ["Authentication", "Feature Flags", "Server Bags", "OAuth"]) {
      expect(labelsIn("hub"), label).not.toContain(label);
    }
  });

  it("2.2.10: the overview names every one of the fourteen parts", () => {
    expect(topic?.overviewHelp).toBe(HUB_SETTINGS_OVERVIEW);
    expect(partsMissingFrom(HUB_SETTINGS_OVERVIEW, topic)).toEqual([]);
  });

  it("2.2.11: the overview check names a part the text leaves out", () => {
    const withoutOAuth = HUB_SETTINGS_OVERVIEW.replace(/oauth/gi, "sign-in");
    expect(partsMissingFrom(withoutOAuth, topic)).toEqual(["OAuth"]);
    expect(partsMissingFrom("", topic)).toEqual(HUB_SETTINGS_LABELS);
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

  it("2.2.12: each settings group still opens its own group's settings", () => {
    expect(HUB_CONFIG_SUBTOPICS.map((p) => p.group).sort()).toEqual([...REGISTRY_GROUPS].sort());
    for (const p of HUB_CONFIG_SUBTOPICS) {
      const Pane = HUB_SETTINGS_PANES[p.id];
      expect(Pane, p.id).toBeDefined();
      expect((Pane as { displayName?: string }).displayName, p.id).toBe(`HubConfigGroupPane(${p.id})`);
    }
  });

  it("2.2.12: gives every part a pane, and no pane to a part it does not list", async () => {
    const { HubAuthenticationPane } = await import("../panes/AuthenticationPane");
    const { HubFeatureFlagsPane } = await import("../panes/FeatureFlagsPane");
    const { HubServerBagsPane } = await import("../panes/ServerBagsPane");
    expect(HUB_SETTINGS_PANES.oauth).toBe(HubAuthenticationPane);
    expect(HUB_SETTINGS_PANES["feature-flags"]).toBe(HubFeatureFlagsPane);
    expect(HUB_SETTINGS_PANES["server-bags"]).toBe(HubServerBagsPane);
    expect(Object.keys(HUB_SETTINGS_PANES).sort()).toEqual(HUB_SETTINGS_SUBTOPICS.map((p) => p.id).sort());
  });

  it("names each part with a kebab-case URL segment", () => {
    for (const p of HUB_SETTINGS_SUBTOPICS) expect(p.id).toMatch(/^[a-z]+(-[a-z]+)*$/);
    expect(HUB_CONFIG_SUBTOPICS.find((p) => p.group === "webSearch")?.id).toBe("web-search");
  });

  it("2.2.13: Settings is listed once in the hub workspace", () => {
    expect(ADMIN_TOPICS.filter((t) => t.workspace === "hub" && t.id === "settings")).toHaveLength(1);
  });

  it("2.2.14: adminTopics.ts defines the topic, its parts and its overview", () => {
    expect(topic?.subtopics).toBe(HUB_SETTINGS_SUBTOPICS);
    expect(topic?.overviewHelp).toBe(HUB_SETTINGS_OVERVIEW);
    expect(adminTopicHref(topic!)).toBe("/hub/settings");
  });
});

const AI_LABELS = ["AI Nodes", "AI Providers", "Processing Configs"];

describe("Hub Configuration's AI topic (2.3)", () => {
  const topic = adminTopicOfPath("/hub/ai");

  it("2.3.1: the hub workspace lists an AI topic", () => {
    expect(topic?.workspace).toBe("hub");
    expect(topic?.label).toBe("AI");
  });

  it("2.3.2, 2.3.3: its parts are exactly AI Nodes, AI Providers and Processing Configs, in that order", () => {
    expect(partsAre(topic, AI_LABELS)).toBe(true);
    expect(topic?.subtopics?.map((p) => p.id)).toEqual(["ai-nodes", "llm-providers", "processing-configs"]);
    expect(isAlphabetical(AI_LABELS)).toBe(true);
    expect(partsAre(topic, ["AI Providers", "AI Nodes", "Processing Configs"])).toBe(false);
  });

  it("2.3.4-2.3.6: AI Nodes, AI Providers and Processing Configs are no topics of their own", () => {
    for (const id of ["ai-nodes", "llm-providers", "processing-configs"]) {
      expect(ADMIN_TOPICS.map((t) => t.id as string), id).not.toContain(id);
      expect(adminTopicOfPath(`/hub/${id}`), id).toBeNull();
    }
    for (const label of AI_LABELS) expect(labelsIn("hub"), label).not.toContain(label);
  });

  it("2.3.7: each part opens its existing pane", async () => {
    const { AiNodesPane } = await import("../panes/AiNodesPane");
    const { LlmProvidersPane } = await import("../panes/LlmProvidersPane");
    const { ProcessingConfigsPane } = await import("../panes/ProcessingConfigsPane");
    expect(HUB_AI_PANES["ai-nodes"]).toBe(AiNodesPane);
    expect(HUB_AI_PANES["llm-providers"]).toBe(LlmProvidersPane);
    expect(HUB_AI_PANES["processing-configs"]).toBe(ProcessingConfigsPane);
    expect(Object.keys(HUB_AI_PANES).sort()).toEqual(HUB_AI_SUBTOPICS.map((p) => p.id).sort());
  });

  it("2.3.8: the admin workspace has no AI topic", () => {
    expect(idsIn("admin")).not.toContain("ai");
    expect(labelsIn("admin")).not.toContain("AI");
    expect(adminTopicOfPath("/admin/ai")).toBeNull();
  });

  it("2.3.9: adminTopics.ts defines the topic, its parts and its overview", () => {
    expect(topic?.subtopics).toBe(HUB_AI_SUBTOPICS);
    expect(topic?.overviewHelp).toBe(HUB_AI_OVERVIEW);
    expect(partsMissingFrom(HUB_AI_OVERVIEW.replace("AI providers", "AI Providers"), topic)).toEqual([]);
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

// Phase 5, D1: Sign out moved to the header's user menu, so `/me` lists the operator's two pages
// and nothing else, and no row of any kind acts instead of opening a page.

/** Whether a list of user-workspace rows is exactly Security then Settings: the check 5.1.4 and
 *  5.1.11 rest on, as a function, so a test can hand it a list with Sign out put back and see it
 *  say no. Takes loose rows so a test can hand it a row the type would refuse. */
const isSecurityThenSettings = (rows: readonly { id: string; label: string }[]): boolean =>
  rows.length === 2 &&
  rows[0]!.id === "security" &&
  rows[0]!.label === "Security" &&
  rows[1]!.id === "settings" &&
  rows[1]!.label === "Settings";

describe("the user workspace's rows (phase 5)", () => {
  // 5.1.1
  it("5.1.1: /me lists a Security row", () => {
    const row = adminTopicsIn("user").find((t) => t.id === "security");
    expect(row).toBeDefined();
    expect(row?.label).toBe("Security");
    expect(row?.workspace).toBe("user");
  });

  // 5.1.2
  it("5.1.2: /me lists a Settings row", () => {
    const row = adminTopicsIn("user").find((t) => t.id === "settings");
    expect(row).toBeDefined();
    expect(row?.label).toBe("Settings");
    expect(row?.workspace).toBe("user");
  });

  // 5.1.3
  it("5.1.3: /me lists no Sign out row", () => {
    const rows = adminTopicsIn("user");
    expect(rows.length).toBeGreaterThan(0);
    for (const row of rows) {
      expect(row.id as string, adminTopicKey(row)).not.toBe("sign-out");
      expect(row.label.trim().toLowerCase(), adminTopicKey(row)).not.toMatch(/^(sign|log) ?out$/);
    }
    // Read off the written table too, not only the sorted view.
    expect(writtenLabelsIn("user")).not.toContain("Sign out");
  });

  // 5.1.4
  it("5.1.4: the user workspace lists Security and Settings, and nothing else", () => {
    const rows = adminTopicsIn("user");
    expect(rows.map((t) => t.label)).toEqual(["Security", "Settings"]);
    expect(rows.map((t) => t.id)).toEqual(["security", "settings"]);
    expect(isSecurityThenSettings(rows)).toBe(true);
    // The written table holds the same two rows in the same order.
    expect(ADMIN_TOPICS.filter((t) => t.workspace === "user").map((t) => t.id)).toEqual([
      "security",
      "settings",
    ]);
  });

  // 5.1.11. The guard against Sign out coming back: the check above, handed the list with a Sign
  // out row put back (where it was, or anywhere), says no.
  it("5.1.11: the user workspace's rows check fails if a Sign out row is put back", () => {
    const rows = adminTopicsIn("user");
    expect(isSecurityThenSettings(rows)).toBe(true);
    const signOut = { ...rows[0]!, id: "sign-out", label: "Sign out", description: "End your session" };
    expect(isSecurityThenSettings([...rows, signOut])).toBe(false);
    expect(isSecurityThenSettings([signOut, ...rows])).toBe(false);
    expect(isSecurityThenSettings([rows[0]!, signOut, rows[1]!])).toBe(false);
    // And it is not a check that says yes to anything: dropping or swapping a row fails it too.
    expect(isSecurityThenSettings([rows[0]!])).toBe(false);
    expect(isSecurityThenSettings([rows[1]!, rows[0]!])).toBe(false);
  });

  // 5.1.8 (and the plan's "no row of any workspace has the id sign-out").
  it("5.1.8: no row of any workspace has the id sign-out", () => {
    expect(ADMIN_TOPICS.map((t) => t.id as string)).not.toContain("sign-out");
    for (const workspace of ADMIN_WORKSPACES) {
      expect(idsIn(workspace.id), workspace.id).not.toContain("sign-out");
    }
  });

  // 5.1.8, read off the source: adminTopics.ts writes no sign-out entry and no action row.
  it("5.1.8: adminTopics.ts has no sign-out entry in the user workspace's topic table", () => {
    const source = readFileSync(join(__dirname, "..", "adminTopics.ts"), "utf8");
    expect(source.length).toBeGreaterThan(0);
    expect(source).not.toMatch(/["']sign-out["']/);
    expect(source).not.toMatch(/label:\s*["']Sign out["']/);
    expect(source).not.toMatch(/action:\s*true/);
    expect(source).not.toMatch(/AdminActionTopic|isAdminActionTopic/);
    // The module exports no action-row guard either.
    expect(Object.keys(adminTopics)).not.toContain("isAdminActionTopic");
  });

  // Phase 5, D3: the Settings pane shows how the console looks to the operator, not the hub
  // account's settings.
  it("the Settings row's description is How the console looks to you", () => {
    const row = adminTopicOfPath("/me/settings");
    expect(row?.description).toBe("How the console looks to you");
  });

  it("Security and Settings each open a page with a pane", () => {
    for (const path of ["/me/security", "/me/settings"]) {
      const topic = adminTopicOfPath(path);
      expect(topic, path).not.toBeNull();
      expect(adminPaneOf(topic!), path).not.toBeNull();
    }
  });

  it("no row carries an action field", () => {
    for (const t of ADMIN_TOPICS) expect(t, adminTopicKey(t)).not.toHaveProperty("action");
  });
});

describe("ADMIN_TOPICS / ADMIN_PANES", () => {
  // Phase 5, D1: with Sign out gone, every row has a pane.
  it("every row has a pane", () => {
    const rows: AdminTopic[] = ADMIN_TOPICS;
    for (const topic of rows) {
      expect(adminPaneOf(topic), adminTopicKey(topic)).not.toBeNull();
      expect(adminPaneOf(topic), adminTopicKey(topic)).toBeDefined();
    }
    expect(Object.keys(ADMIN_PANES)).not.toContain("sign-out");
    expect(adminPaneOf(adminTopicOfPath("/me/settings")!)).toBe(ADMIN_SPLIT_PANES.settings.user);
  });

  // 4.1.9. Removing the sync pane left no topic without a pane and no pane without a topic.
  it("every topic still has a pane, and every pane a topic", () => {
    const topicIds = new Set<string>(ADMIN_TOPICS.map((t) => t.id));
    for (const topic of ADMIN_TOPICS) {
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
      // The narrowing a host writes: once the split topics are set aside, the id indexes the map.
      if (topic.id in ADMIN_SPLIT_PANES) continue;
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

  // Settings is one id behind three rows, mounted as a different component in each, and a
  // workspace's row never gets another's: the console's own settings under You, the Settings
  // topics' overviews in Admin Configuration and Hub Configuration.
  it("gives the topic in three workspaces a pane for each, and they differ", () => {
    expect(Object.keys(ADMIN_SPLIT_PANES)).toEqual(["settings"]);
    expect(Object.keys(ADMIN_PANES)).not.toContain("settings");
    expect(Object.keys(ADMIN_PANES)).toHaveLength(new Set(ADMIN_TOPICS.map((t) => t.id)).size - 1);
    const panes = ADMIN_SPLIT_PANES.settings;
    expect(Object.keys(panes).sort()).toEqual(["admin", "hub", "user"]);
    expect(adminPaneOf(adminTopicOfPath("/me/settings")!)).toBe(panes.user);
    expect(adminPaneOf(adminTopicOfPath("/admin/settings")!)).toBe(panes.admin);
    expect(adminPaneOf(adminTopicOfPath("/hub/settings")!)).toBe(panes.hub);
    expect(new Set([panes.user, panes.admin, panes.hub]).size).toBe(3);
  });

  it("the split topic's rows describe different things", () => {
    const rows = ADMIN_TOPICS.filter((t) => t.id === "settings");
    expect(new Set(rows.map((t) => t.label))).toEqual(new Set(["Settings"]));
    expect(new Set(rows.map((t) => t.description)).size).toBe(rows.length);
  });
});

describe("the operator's provider catalog (phase 8)", () => {
  it("keeps the llm-providers id with the label AI Providers, as a part of AI", () => {
    const part = HUB_AI_SUBTOPICS.find((p) => p.id === "llm-providers");
    expect(part?.label).toBe("AI Providers");
    expect(HUB_AI_PANES["llm-providers"]).toBeDefined();
  });
});
