// @vitest-environment jsdom
//
// A HOST CAN ADD ROWS TO AN ORGANIZATION'S SETTINGS, AND THEY LAND BEFORE SETTINGS.
//
// The hub moved AI Settings into Settings for users and orgs (Mike, 2026-12-02). AI Settings is a
// hub feature this package does not depend on, so the group takes the row from its host
// (`extraItems`) instead of naming it. Two things are only visible on screen: the row is drawn at
// all, and it sits before the trailing Settings row rather than after it — every topic list closes
// on Settings, and a host row appended past it would break that on the one group that takes rows
// from outside. The organizations site passes nothing, so the group without the prop must still
// draw exactly its own four rows.
import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import { render, screen, cleanup, within } from "@testing-library/react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import type { Organization } from "@adh-sdk/data/organizations";

// The rail host's exit guard reaches for the App Router; nothing here navigates.
vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), replace: vi.fn(), prefetch: vi.fn() }),
}));

const { resolve } = vi.hoisted(() => ({ resolve: vi.fn() }));
vi.mock("@adh-sdk/data/organizations", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/organizations")>()),
  organizationsApi: { resolve, rename: vi.fn(), archive: vi.fn() },
}));

import { RailHostBoundary, type GroupTopicItem } from "@adh-sdk/resource";
import { OrgSettingsGroup, type OrgSettingsHrefs } from "./OrgSettingsPane";

const HREFS: OrgSettingsHrefs = { renamed: (slug) => `/${slug}/settings`, archived: "/home" };

const ACME = { id: "org-1", slug: "acme", name: "Acme", description: null } as Organization;

/** The row the hub adds, reduced to what this group can see of it: an id, a label, a pane. */
const AI_SETTINGS_ROW: GroupTopicItem = {
  id: "ai-settings",
  label: "AI Settings",
  icon: null,
  leadsTo: "list",
  render: () => <p>AI Settings pane</p>,
};

function renderGroup(props: { extraItems?: readonly GroupTopicItem[]; selected?: string | null }) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <RailHostBoundary>
        <OrgSettingsGroup
          slug="acme"
          hrefs={HREFS}
          leaf={{ leafId: props.selected ?? null, onSelect: () => {} }}
          extraItems={props.extraItems}
        />
      </RailHostBoundary>
    </QueryClientProvider>,
  );
}

/** The group's rows as drawn, top to bottom, by their visible label. */
function rowLabels(): string[] {
  const rail = screen.getByRole("complementary", { name: "Topic list" });
  return within(rail)
    .getAllByRole("button")
    .map((b) => (b.textContent ?? "").trim())
    .filter((t) => ["Social links", "Addresses", "Usage", "AI Settings", "Settings"].includes(t));
}

beforeEach(() => {
  resolve.mockResolvedValue(ACME);
});

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("OrgSettingsGroup extraItems", () => {
  it("draws only its own four rows when the host adds none (the organizations site)", () => {
    renderGroup({});
    expect(rowLabels()).toEqual(["Social links", "Addresses", "Usage", "Settings"]);
  });

  it("draws a host row after Usage and before the trailing Settings row", () => {
    renderGroup({ extraItems: [AI_SETTINGS_ROW] });
    expect(rowLabels()).toEqual(["Social links", "Addresses", "Usage", "AI Settings", "Settings"]);
  });

  it("leaves out a host row that would take a built-in row's id or the closing Settings place", () => {
    const pane = () => <p>host pane</p>;
    renderGroup({
      extraItems: [
        { id: "usage", label: "Host usage", icon: null, render: pane },
        { id: "settings", label: "Host settings", icon: null, render: pane },
        { id: "more", label: "Settings", icon: null, render: pane },
        AI_SETTINGS_ROW,
      ],
    });
    const rail = screen.getByRole("complementary", { name: "Topic list" });
    const drawn = within(rail).getAllByRole("button").map((b) => (b.textContent ?? "").trim());
    expect(drawn).not.toContain("Host usage");
    expect(drawn).not.toContain("Host settings");
    // One "Settings" only — the org's own — and still last.
    expect(drawn.filter((t) => t === "Settings")).toHaveLength(1);
    expect(rowLabels()).toEqual(["Social links", "Addresses", "Usage", "AI Settings", "Settings"]);
  });

  it("renders the host row's own pane when its id is the selected row (…/settings/ai-settings)", () => {
    renderGroup({ extraItems: [AI_SETTINGS_ROW], selected: "ai-settings" });
    expect(screen.getByText("AI Settings pane")).not.toBeNull();
  });
});
