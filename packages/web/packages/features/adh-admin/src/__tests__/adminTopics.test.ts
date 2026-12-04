import { describe, expect, it } from "vitest";
import { ADMIN_PANES, HUB_CONFIG_PANES } from "../adminPanes";
import {
  ADMIN_CATEGORIES,
  ADMIN_TOPICS,
  adminCategoryOf,
  adminTopicsIn,
  HUB_CONFIG_OVERVIEW,
  HUB_CONFIG_SUBTOPICS,
} from "../adminTopics";
import { INVITATION_TOPICS } from "../panes/InvitationsPane";

// Case-insensitive, so "AI Processing" sorts after "Access" the way a reader expects.
const isAlphabetical = (labels: readonly string[]): boolean =>
  labels.every((l, i) => {
    const prev = labels[i - 1];
    return prev === undefined || prev.localeCompare(l, "en", { sensitivity: "base" }) <= 0;
  });

describe("every admin list is alphabetical", () => {
  it("the categories", () => {
    expect(isAlphabetical(ADMIN_CATEGORIES.map((c) => c.label))).toBe(true);
  });

  it("the sections, overall and within each category", () => {
    expect(isAlphabetical(ADMIN_TOPICS.map((t) => t.label))).toBe(true);
    for (const c of ADMIN_CATEGORIES) {
      expect(isAlphabetical(adminTopicsIn(c.id).map((t) => t.label))).toBe(true);
    }
  });

  it("each section's own parts", () => {
    for (const t of ADMIN_TOPICS) {
      if (t.subtopics) expect(isAlphabetical(t.subtopics.map((p) => p.label))).toBe(true);
    }
  });

  it("the Invitations pane's sub-topics", () => {
    expect(isAlphabetical(INVITATION_TOPICS.map((t) => t.label))).toBe(true);
  });
});

describe("ADMIN_CATEGORIES", () => {
  it("files every section under a real category, and leaves no category empty", () => {
    const ids = new Set(ADMIN_CATEGORIES.map((c) => c.id));
    for (const t of ADMIN_TOPICS) expect(ids.has(t.category)).toBe(true);
    for (const c of ADMIN_CATEGORIES) expect(adminTopicsIn(c.id).length).toBeGreaterThan(0);
  });

  it("reads a section's category off its id", () => {
    expect(adminCategoryOf("reserved-identifiers")).toBe("configuration");
    expect(adminCategoryOf("hub-config")).toBe("configuration");
    expect(adminCategoryOf("audit")).toBe("access");
  });
});

describe("ADMIN_TOPICS / ADMIN_PANES", () => {
  it("gives every topic a pane", () => {
    for (const topic of ADMIN_TOPICS) {
      expect(ADMIN_PANES[topic.id]).toBeDefined();
    }
  });

  it("has no pane orphaned from a topic", () => {
    const topicIds = new Set(ADMIN_TOPICS.map((t) => t.id));
    for (const id of Object.keys(ADMIN_PANES)) {
      expect(topicIds.has(id as never)).toBe(true);
    }
  });
});

describe("AI processing topics", () => {
  it("registers ai-nodes and processing-configs, each with a pane", () => {
    for (const id of ["ai-nodes", "processing-configs"]) {
      expect(ADMIN_TOPICS.find((t) => t.id === id)?.label).toBeTruthy();
      expect(ADMIN_PANES[id as keyof typeof ADMIN_PANES]).toBeDefined();
    }
  });
});

describe("the operator's provider catalog (phase 8)", () => {
  it("keeps the llm-providers id with the label AI Providers", () => {
    const topic = ADMIN_TOPICS.find((t) => t.id === "llm-providers");
    expect(topic?.label).toBe("AI Providers");
    expect(topic?.category).toBe("ai-processing");
    expect(ADMIN_PANES["llm-providers"]).toBeDefined();
  });
});

describe("Customer Data Access", () => {
  it("opens its three parts as a topic list, with an overview while none is chosen", () => {
    const topic = ADMIN_TOPICS.find((t) => t.id === "customer-data");
    expect(topic?.subtopics?.map((p) => p.id)).toEqual(["emergency", "requests", "history"]);
    expect(topic?.overviewHelp).toBeTruthy();
  });
});

describe("Hub Config", () => {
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
    const topic = ADMIN_TOPICS.find((t) => t.id === "hub-config");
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
