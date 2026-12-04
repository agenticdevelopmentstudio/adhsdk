import { describe, it, expect, vi } from "vitest";
import {
  PRODUCT_TOPICS,
  HOST_RENDERED_TOPIC_IDS,
  PLACEHOLDER_TOPIC_IDS,
  PRODUCT_MEMBER_MOVES,
  PRODUCT_TOPIC_ALIASES,
  visibleProductTopics,
  runAtProductSite,
  CONSOLE_MOVED_TOPIC_IDS,
  CONSOLE_KEPT_USERS_MEMBERS,
} from "../topics";
import {
  PRODUCT_TOPIC_CONFIGS,
  productTopicPaneRenderer,
  sitesPathFromLeaf,
  navigateSitesLeaf,
} from "../ProductsFeature";
import type { TopicLeaf } from "@adh-sdk/resource";
import { labelFeatureRows } from "@adh-sdk/data/ecosystems";

// Two invariants that hold the rail together and that nothing else can see: a topic renders a
// BLANK cell when its icon is missing, and a BLANK PANE when no one claims it. Both are legal
// React, so neither tsc nor a screenshot of the topics that DO work says a word.

describe("the product topic rail", () => {
  it("gives every topic an icon", () => {
    const iconless = PRODUCT_TOPIC_CONFIGS.filter((t) => !t.icon).map((t) => t.id);
    expect(iconless).toEqual([]);
  });

  it("carries every topic through to the rail config, in order", () => {
    expect(PRODUCT_TOPIC_CONFIGS.map((t) => t.id)).toEqual(PRODUCT_TOPICS.map((t) => t.id));
    expect(PRODUCT_TOPIC_CONFIGS.map((t) => t.label)).toEqual(PRODUCT_TOPICS.map((t) => t.label));
  });

  it("keeps every dividerAfter, which is what groups the rail visually", () => {
    expect(PRODUCT_TOPIC_CONFIGS.map((t) => t.dividerAfter)).toEqual(
      PRODUCT_TOPICS.map((t) => t.dividerAfter),
    );
  });
});

// The names the rail is DRAWN with, not the names declared: the Ecosystems feature relabels a row
// standing on one feature with the catalog's label for it (`labelFeatureRows`). Product roles,
// Sign-up list and Sets each stand on `users` beside the Users row, and once drew as "Users" four
// times (Mike, 2026-12-02). Run through the same helper the feature calls, over the real rail.
describe("the product rail's drawn labels", () => {
  const singleKeys = [
    ...new Set(
      PRODUCT_TOPIC_CONFIGS.flatMap((t) => (t.features?.length === 1 ? [t.features[0]!] : [])),
    ),
  ];
  // A catalog naming each feature differently from any row, so a borrowed name shows.
  const distinctCatalog = singleKeys.map((key) => ({ key, label: `Catalog ${key}` }));
  // A catalog that agrees with the rail, `users` called "Users" as the backend calls it.
  const agreeingCatalog = singleKeys.map((key) => ({
    key,
    label: PRODUCT_TOPIC_CONFIGS.find((t) => t.features?.length === 1 && t.features[0] === key)!.label,
  }));

  for (const [name, catalog] of [
    ["no catalog", undefined],
    ["a catalog that agrees with the rail", agreeingCatalog],
    ["a catalog with its own names", distinctCatalog],
  ] as const) {
    it(`gives no two rows the same label, with ${name}`, () => {
      const labels = labelFeatureRows(PRODUCT_TOPIC_CONFIGS, catalog, PRODUCT_TOPIC_CONFIGS).map(
        (t) => t.label,
      );
      const repeated = labels.filter((l, i) => labels.indexOf(l) !== i);
      expect(repeated).toEqual([]);
    });
  }

  it("shows Users, Product roles, Sign-up list and Sets under their own labels", () => {
    const byId = new Map(
      labelFeatureRows(PRODUCT_TOPIC_CONFIGS, agreeingCatalog, PRODUCT_TOPIC_CONFIGS).map((t) => [
        t.id,
        t.label,
      ]),
    );
    expect(["invitations", "roles", "signup-list", "sets"].map((id) => byId.get(id))).toEqual([
      "Users",
      "Product roles",
      "Sign-up list",
      "Sets",
    ]);
  });

  it("keeps the labels unique when the Users row is hidden", () => {
    const shown = PRODUCT_TOPIC_CONFIGS.filter((t) => t.id !== "invitations");
    const labels = labelFeatureRows(PRODUCT_TOPIC_CONFIGS, agreeingCatalog, shown).map((t) => t.label);
    expect(new Set(labels).size).toBe(labels.length);
    expect(labels).not.toContain("Users");
  });
});

describe("the host-rendered seam", () => {
  // A POSITIVE assertion about the SETTLED list, not a spot-check of four names: every id a host
  // is told to expect is either a real topic or a GROUP MEMBER — All Data under Storage, Email
  // Signup under Users. An id that is neither would be a seam contract for a pane that
  // can never be asked for.
  it("names only real topics (plus the group members that are not ones)", () => {
    const topicIds = new Set<string>(PRODUCT_TOPICS.map((t) => t.id));
    const notATopic = HOST_RENDERED_TOPIC_IDS.filter((id) => !topicIds.has(id));
    expect(notATopic).toEqual(["all-data", "email-signup"]);
  });

  // The other direction, and the one that actually fails on a change: EVERY topic on the rail has
  // to be somebody's. Adding one to PRODUCT_TOPICS without a pane means a row that opens on
  // nothing — legal React, invisible to tsc, and invisible to a screenshot of the rest.
  it("leaves no topic unowned", () => {
    // Claimed by this package's own topic-pane switch — ASKED, not re-listed. A hand-kept copy of
    // the switch's cases only fails when a topic is ADDED, which is the direction that already
    // fails loudly; the direction that fails silently is a case removed or renamed while the rail
    // row stays, because EcosystemsFeature reads the resulting null as "host declines" and hands
    // the id to renderFeaturePanel, where every host's exhaustive default renders the raw string.
    // Asking the real renderer is what makes that show up here.
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    const claims = (id: string) => render(id, { ecosystemId: "eco_1", title: id }) != null;
    const PACKAGE_PANES = PRODUCT_TOPICS.map((t) => t.id).filter(claims);

    // Rendered by EcosystemsFeature itself, asked of NEITHER seam: the two GROUP topics, whose
    // nested sub-rails it owns (their members come back through the seams — Buckets/Access/Storage
    // Access Tokens and Users/Authentication to the switch above, All Data and Email Signup to the host),
    // and the product's own entity pane.
    const FEATURE_OWNED = ["storage", "invitations", "settings"];
    const owned = new Set<string>([...PACKAGE_PANES, ...FEATURE_OWNED, ...HOST_RENDERED_TOPIC_IDS]);
    const unowned = PRODUCT_TOPICS.map((t) => t.id).filter((id) => !owned.has(id));
    expect(unowned).toEqual([]);

    // And the switch must not claim what the host was promised: an id in both places means the
    // host's pane is dead code it still has to maintain.
    const doubleClaimed = HOST_RENDERED_TOPIC_IDS.filter(claims);
    expect(doubleClaimed).toEqual([]);
  });

  // The seam's own decline rule, which is what makes the test above load-bearing: a claimed topic
  // must return an ELEMENT even when the ecosystem has not resolved yet. Returning null there
  // reads as a decline, and the pane renders the literal topic id instead of blanking.
  it("still claims its topics before the ecosystem id resolves", () => {
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    const withEco = PRODUCT_TOPICS.map((t) => t.id).filter(
      (id) => render(id, { ecosystemId: "eco_1", title: id }) != null,
    );
    for (const id of withEco) {
      expect(render(id, { ecosystemId: undefined, title: id }), id).not.toBeNull();
    }
  });
});

describe("the placeholder topics", () => {
  // The list exists so both hosts DON'T write the same "coming soon" eight times, which only
  // holds while every id on it is a real rail row the package actually answers. An id that is
  // neither is a promise to nobody.
  it("names only real topics", () => {
    const topicIds = new Set<string>(PRODUCT_TOPICS.map((t) => t.id));
    expect(PLACEHOLDER_TOPIC_IDS.filter((id) => !topicIds.has(id))).toEqual([]);
  });

  // Disjoint from the host seam, in both directions: an id in both lists tells the host to build
  // a pane the package will never ask it for, and the host's copy rots unnoticed.
  it("is disjoint from the host-rendered seam", () => {
    const hostRendered = new Set<string>(HOST_RENDERED_TOPIC_IDS);
    expect(PLACEHOLDER_TOPIC_IDS.filter((id) => hostRendered.has(id))).toEqual([]);
  });

  // And the package really does answer them — the whole point of NOT putting them on the seam.
  // A miss here reads as a decline, and the host's exhaustive default renders the raw topic id.
  it("is claimed by the package's own pane renderer", () => {
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    for (const id of PLACEHOLDER_TOPIC_IDS) {
      expect(render(id, { ecosystemId: "eco_1", title: id }), id).not.toBeNull();
    }
  });
});

// Every row a product draws stands on ONE feature the Manage features dialog lists (Mike,
// 2026-09-29): Storage, Users, Applications — never one that comes with another (Storage Access
// Tokens, User Authentication, Email Signup, Client Auth), which has no row in the dialog to tick.
describe("the rows' features", () => {
  const INCLUDED = ["storage-access-tokens", "user-authentication", "email-signup", "signin-apps"];

  it("names no feature that comes with another", () => {
    const named = PRODUCT_TOPICS.flatMap((t) => ("features" in t ? [...(t.features ?? [])] : []));
    expect(named.filter((k) => INCLUDED.includes(k))).toEqual([]);
  });

  // Settings and Product site are STRUCTURAL rows: they name no feature, so the feature manager
  // draws them for every product. Every product has settings, and every product has an address.
  it("gives every row but Settings and Product site exactly one", () => {
    const STRUCTURAL = ["product-site", "settings"];
    const wrong = PRODUCT_TOPICS.filter(
      (t) => !STRUCTURAL.includes(t.id) && (!("features" in t) || t.features?.length !== 1),
    ).map((t) => t.id);
    expect(wrong).toEqual([]);
    expect(PRODUCT_TOPICS.filter((t) => !("features" in t)).map((t) => t.id)).toEqual(STRUCTURAL);
  });
});

describe("the old addresses", () => {
  it("send a retired row or member to the group that holds it now", () => {
    const topicIds = new Set<string>(PRODUCT_TOPICS.map((t) => t.id));
    for (const group of Object.values(PRODUCT_TOPIC_ALIASES)) expect(topicIds.has(group), group).toBe(true);
    for (const moves of Object.values(PRODUCT_MEMBER_MOVES)) {
      for (const to of Object.values(moves)) if (to) expect(topicIds.has(to), to).toBe(true);
    }
    expect(PRODUCT_TOPIC_ALIASES["signin-apps"]).toBe("applications");
    // The Admin site row became Product site (product sites phase 5).
    expect(PRODUCT_TOPIC_ALIASES["admin-site"]).toBe("product-site");
    // Users ▸ Authentication is an in-package member now: EcosystemsFeature places `auth` itself.
    expect(PRODUCT_TOPIC_ALIASES.auth).toBeUndefined();
    expect(PRODUCT_MEMBER_MOVES.invitations).toBeUndefined();
    expect(PRODUCT_MEMBER_MOVES.authentication?.auth).toBeUndefined();
    expect(PRODUCT_MEMBER_MOVES.gaming?.levels).toBe("gamification");
  });
});

// A product's /admin console takes the people rows off the hub once it is live (product sites
// phase 5); the Product site row is drawn whatever the console's state.
describe("visibleProductTopics", () => {
  const ids = (state: { consoleLive: boolean } | undefined) =>
    visibleProductTopics(PRODUCT_TOPICS, state).map((t) => t.id);
  const MOVED = ["invitations", "roles", "signup-list", "sets"];
  const all = PRODUCT_TOPICS.map((t) => t.id);

  it("not known yet: every pane, the Product site row among them", () => {
    expect(ids(undefined)).toEqual(all);
    expect(ids(undefined)).toContain("product-site");
  });

  it("console not live: every pane, the Product site row among them", () => {
    expect(ids({ consoleLive: false })).toEqual(all);
  });

  it("console live: the people rows leave for the console, the Product site row stays", () => {
    const shown = ids({ consoleLive: true });
    expect(shown).toEqual(all.filter((id) => id === "invitations" || !MOVED.includes(id)));
    expect(shown).toContain("product-site");
  });

  // The console runs the people but has no page for Email Signup or Authentication, so the Users
  // row stays on the hub with those two members alone.
  it("console live: Users keeps Email Signup and Authentication, and nothing else", () => {
    const users = visibleProductTopics(PRODUCT_TOPICS, { consoleLive: true }).find((t) => t.id === "invitations");
    expect(users?.members).toEqual(["email-signup", "auth"]);
    expect([...CONSOLE_KEPT_USERS_MEMBERS]).toEqual(["email-signup", "auth"]);
    expect([...CONSOLE_MOVED_TOPIC_IDS]).toEqual(MOVED);
  });

  it("leaves the Users row whole until the console is live", () => {
    for (const state of [undefined, { consoleLive: false }]) {
      expect(visibleProductTopics(PRODUCT_TOPICS, state).find((t) => t.id === "invitations")?.members).toBeUndefined();
    }
  });

  // For a host that answers one topic at a time (the hub's /<slug>/<topic> routes).
  it("runAtProductSite: the moved topics, only while the console is live", () => {
    const live = { consoleLive: true };
    for (const id of MOVED) expect(runAtProductSite(id, live)).toBe(true);
    for (const id of ["auth", "email-signup", "product-site", "storage"]) expect(runAtProductSite(id, live)).toBe(false);
    expect(runAtProductSite("roles", { consoleLive: false })).toBe(false);
    expect(runAtProductSite("roles", undefined)).toBe(false);
  });
});

// Notes, Documents, Research, Planning and Narratives belong to the hub-data ecosystems alone.
describe("the hub-data rows", () => {
  const HUB_IDS = ["notebook", "docs", "research", "projects", "narratives"];

  it("are typed to personal and organization, and every other typed row is Teams or Product site", () => {
    const typed = PRODUCT_TOPICS.filter((t) => "types" in t);
    expect(typed.map((t) => t.id)).toEqual([...HUB_IDS, "teams", "product-site"]);
    for (const t of typed.filter((t) => HUB_IDS.includes(t.id))) {
      expect("types" in t && [...t.types]).toEqual(["personal", "organization"]);
    }
  });

  // An organization's teams live in its Organization ecosystem, not at the workspace root, and a
  // user has none — so the row is typed to `organization` alone and stands on the catalog's key.
  it("draw Teams in the Organization ecosystem only, on the `teams` key, for the host to render", () => {
    const teams = PRODUCT_TOPICS.find((t) => t.id === "teams");
    expect(teams && "types" in teams && [...teams.types]).toEqual(["organization"]);
    expect(teams && "features" in teams && [...teams.features]).toEqual(["teams"]);
    expect(HOST_RENDERED_TOPIC_IDS as readonly string[]).toContain("teams");
  });

  // Only a product has a product site: the backend answers 404 for any other ecosystem type.
  it("draw Product site for products only", () => {
    const site = PRODUCT_TOPICS.find((t) => t.id === "product-site");
    expect(site && "types" in site && [...site.types]).toEqual(["product"]);
    expect(PRODUCT_TOPIC_CONFIGS.find((t) => t.id === "product-site")?.types).toEqual(["product"]);
  });

  it("stand on the catalog's keys, and reach the rail config with their types", () => {
    const keys = PRODUCT_TOPICS.filter((t) => HUB_IDS.includes(t.id)).map((t) => ("features" in t ? t.features : []));
    expect(keys).toEqual([["notes"], ["documents"], ["research"], ["planning"], ["narratives"]]);
    expect(PRODUCT_TOPIC_CONFIGS.find((t) => t.id === "notebook")?.types).toEqual(["personal", "organization"]);
    expect(PRODUCT_TOPIC_CONFIGS.find((t) => t.id === "storage")?.types).toBeUndefined();
  });

  it("are the host's to render", () => {
    for (const id of HUB_IDS) expect(HOST_RENDERED_TOPIC_IDS as readonly string[]).toContain(id);
  });
});

// A product's Sites row is ADH Sites scoped to that product's ecosystem, not the Coming soon
// placeholder (Mike, 2026-12-02).
describe("the Sites topic", () => {
  it("is no longer a placeholder, and the package claims it", () => {
    expect(PLACEHOLDER_TOPIC_IDS as readonly string[]).not.toContain("sites");
    expect(HOST_RENDERED_TOPIC_IDS as readonly string[]).not.toContain("sites");
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    expect(render("sites", { ecosystemId: "eco_1", canManage: true, title: "Sites" })).not.toBeNull();
  });

  it("opens the Sites feature on the product's ecosystem", () => {
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    const pane = render("sites", { ecosystemId: "eco_1", canManage: true, title: "Sites" }) as {
      props: { ecosystemId?: string; workspaceSlug?: string; path?: string[] };
    };
    expect(pane.props.ecosystemId).toBe("eco_1");
    expect(pane.props.workspaceSlug).toBe("acme");
    expect(pane.props.path).toEqual([]);
  });

  // The pane gate lets a pane render while the ecosystem's row is still loading, and AdhSitesFeature
  // takes a named ecosystem as its manager's: a plain member deep-linking here got the manager's
  // list and controls, and a wall of 403s.
  it("waits for the ecosystem's row before opening Sites as its manager", () => {
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    const pane = render("sites", { ecosystemId: "eco_1", title: "Sites" }) as {
      props: { title?: string; ecosystemId?: string };
    };
    expect(pane.props.ecosystemId).toBeUndefined();
    expect(pane.props.title).toBe("Loading…");
  });

  it("answers a viewer the row says is not a manager itself, never declining to the workspace's Sites", () => {
    const render = productTopicPaneRenderer({ workspaceSlug: "acme" });
    const pane = render("sites", { ecosystemId: "eco_1", canManage: false, title: "Sites" }) as {
      props: { title?: string; ecosystemId?: string };
    } | null;
    expect(pane).not.toBeNull();
    expect(pane!.props.ecosystemId).toBeUndefined();
    expect(pane!.props.title).toBe("You don't manage this ecosystem's sites");
  });

  function leaves(first: string | null, second: string | null) {
    const leaf: TopicLeaf = { leafId: first, onSelect: vi.fn() };
    const sub: TopicLeaf = { leafId: second, onSelect: vi.fn() };
    const subLeafFor = vi.fn((_member: string) => sub);
    return { leaf, sub, subLeafFor };
  }

  it("reads the Sites path from the topic's two leaf segments", () => {
    expect(sitesPathFromLeaf(undefined, undefined)).toEqual([]);
    const none = leaves(null, null);
    expect(sitesPathFromLeaf(none.leaf, none.subLeafFor)).toEqual([]);
    const one = leaves("narratives-run", null);
    expect(sitesPathFromLeaf(one.leaf, one.subLeafFor)).toEqual(["narratives-run"]);
    const two = leaves("narratives-run", "settings");
    expect(sitesPathFromLeaf(two.leaf, two.subLeafFor)).toEqual(["narratives-run", "settings"]);
    expect(two.subLeafFor).toHaveBeenCalledWith("narratives-run");
  });

  it("navigates a Sites path through the same two segments", () => {
    const l = leaves(null, null);
    navigateSitesLeaf([], l.leaf, l.subLeafFor);
    expect(l.leaf.onSelect).toHaveBeenLastCalledWith(null);
    navigateSitesLeaf(["new"], l.leaf, l.subLeafFor);
    expect(l.leaf.onSelect).toHaveBeenLastCalledWith("new");
    navigateSitesLeaf(["narratives-run", "layout"], l.leaf, l.subLeafFor);
    expect(l.subLeafFor).toHaveBeenLastCalledWith("narratives-run");
    expect(l.sub.onSelect).toHaveBeenLastCalledWith("layout");
  });
});
