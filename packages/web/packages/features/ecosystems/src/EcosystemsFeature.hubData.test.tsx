// @vitest-environment jsdom
//
// The Personal / Organization (hub-data) ecosystem in the Ecosystems feature, through a real render:
// pinned first in the list with its own icon, a Manage features picker as a product has, no Child
// Ecosystems row (the add-sub-ecosystem path), and its hub-data rows (Notes, Documents, …) drawn
// only for it.
//
// ResourceExplorer is replaced by a stand-in that prints what it was handed: each list row (in
// order, with the icon the feature chose), the topic rows, and the toolbar action.
import type { ReactNode } from "react";
import { describe, it, expect, vi, afterEach, beforeEach } from "vitest";
import { render, screen, cleanup } from "@testing-library/react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import type { Ecosystem } from "@adh-sdk/data/ecosystems";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), replace: vi.fn(), prefetch: vi.fn() }),
}));

vi.mock("@adh-sdk/data/ecosystems", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/ecosystems")>()),
  ecosystemsApi: {
    list: vi.fn(),
    listChildren: vi.fn(),
    get: vi.fn(),
    ecosystemIdForSlug: vi.fn(),
    listForWorkspace: vi.fn(),
    delete: vi.fn(),
    update: vi.fn(),
  },
  useWorkspaceDefaultEcosystemId: vi.fn(() => ({
    ecosystemId: undefined,
    canManage: true,
    isPending: false,
    isError: false,
    isLoadingError: false,
  })),
  useProvisionedFeatures: vi.fn(),
}));

// The workspace rows (the header menu's query): only the hook is replaced, so the organization's
// name is whatever a test hands it. Undefined by default: the rows have not loaded.
vi.mock("@adh-sdk/data", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data")>()),
  useWorkspaces: vi.fn(() => ({ data: undefined })),
}));

vi.mock("@adh-sdk/resource", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/resource")>()),
  ResourceExplorer: function StandInExplorer({
    activeId,
    items,
    getId,
    getLabel,
    getItemIcon,
    rail,
    topics,
    topicsTitleActions,
  }: {
    activeId?: string;
    items: Ecosystem[] | null;
    getId: (e: Ecosystem) => string;
    getLabel: (e: Ecosystem) => string;
    getItemIcon?: (e: Ecosystem) => ReactNode;
    rail?: { getSublabel?: (e: Ecosystem) => string; getSearchText?: (e: Ecosystem) => string };
    topics: { id: string; label: string }[];
    topicsTitleActions?: (id: string) => ReactNode;
  }) {
    return (
      <div>
        <ul aria-label="list">
          {(items ?? []).map((e) => (
            <li key={getId(e)} data-testid="row" data-search={rail?.getSearchText?.(e)}>
              <span data-testid="icon">{getItemIcon?.(e)}</span>
              <span data-testid="label">{getLabel(e)}</span>
              <small data-testid="sublabel">{rail?.getSublabel?.(e)}</small>
            </li>
          ))}
        </ul>
        <ul aria-label="topics">
          {topics.map((t) => (
            <li key={t.id}>{t.label}</li>
          ))}
        </ul>
        <div>{activeId && topicsTitleActions?.(activeId)}</div>
      </div>
    );
  },
}));

import { EcosystemsFeature, type EcosystemsFeatureProps } from "./EcosystemsFeature";
import { ecosystemsApi, useProvisionedFeatures } from "@adh-sdk/data/ecosystems";
import { useWorkspaces } from "@adh-sdk/data";

const eco = (slug: string, name: string, type?: Ecosystem["type"]): Ecosystem => ({
  id: `ecosystem.acme.${slug}`,
  identifier: `ecosystem.acme.${slug}`,
  slug,
  name,
  description: "",
  region: "",
  domain: "",
  createdAt: "2026-01-01T00:00:00.000Z",
  updatedAt: "2026-01-01T00:00:00.000Z",
  ...(type ? { type } : {}),
});

const WIDGETS = eco("widgets", "Widgets", "product");
const ZEBRA = eco("zebra", "Zebra", "container");
const PERSONAL = eco("personal", "Personal", "personal");
const ORGANIZATION = eco("organization", "Organization", "organization");

const held = (...keys: string[]) => ({
  data: keys.map((featureKey) => ({ featureKey, state: "active", provisionedAt: "", provisionedBy: null })),
  isPending: false,
  isError: false,
  isLoadingError: false,
});

// The rail as `@adh-features/products` builds it (PRODUCT_TOPICS order), without importing that package, which
// depends on this one.
const HUB = ["personal", "organization"];
const topic = (id: string, label: string, feature: string, types?: string[]) => ({
  id,
  label,
  icon: null,
  features: [feature],
  ...(types ? { types } : {}),
});
const TOPICS = [
  topic("notebook", "Notes", "notes", HUB),
  topic("docs", "Documents", "documents", HUB),
  topic("research", "Research", "research", HUB),
  topic("projects", "Planning", "planning", HUB),
  topic("narratives", "Narratives", "narratives", HUB),
  topic("storage", "Storage", "storage"),
  topic("integrations", "Integrations", "integrations"),
  { id: "settings", label: "Settings", icon: null },
  { id: "child-ecosystems", label: "Child Ecosystems", icon: null },
];

beforeEach(() => {
  vi.mocked(ecosystemsApi.listChildren).mockResolvedValue([]);
  vi.mocked(useProvisionedFeatures).mockReturnValue(held() as never);
});

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
  // clearAllMocks keeps a return value a test set, so a test that handed the feature workspace
  // rows would leak them into every test after it: put back "the rows have not loaded".
  vi.mocked(useWorkspaces).mockReturnValue({ data: undefined } as never);
});

function renderFeature(props: Partial<EcosystemsFeatureProps>) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <EcosystemsFeature basePath="/ecosystems" listFirst workspaceSlug="acme" topics={TOPICS} {...props} />
    </QueryClientProvider>,
  );
}

const topicLabels = () =>
  Array.from(screen.getByRole("list", { name: "topics" }).querySelectorAll("li")).map((li) => li.textContent);

describe("the Ecosystems list", () => {
  it("pins the Personal ecosystem first and gives it its own icon", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, ZEBRA, PERSONAL]);
    renderFeature({});
    const rows = await screen.findAllByTestId("row");
    expect(rows.map((r) => r.textContent)).toEqual(["Personal", "Widgets", "Zebra"]);
    const iconOf = (i: number) => rows[i]!.querySelector("svg")?.getAttribute("class") ?? "";
    expect(iconOf(0)).toContain("lucide-user");
    expect(iconOf(1)).toContain("lucide-network");
  });

  it("pins the Organization ecosystem first with a building icon", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, ORGANIZATION]);
    renderFeature({});
    const rows = await screen.findAllByTestId("row");
    expect(rows.map((r) => r.textContent)).toEqual(["Organization", "Widgets"]);
    expect(rows[0]!.querySelector("svg")?.getAttribute("class")).toContain("lucide-building");
  });

  it("leaves a list from an older backend, which sends no type, in its own order", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([eco("a", "A"), eco("b", "B")]);
    renderFeature({});
    const rows = await screen.findAllByTestId("row");
    expect(rows.map((r) => r.textContent)).toEqual(["A", "B"]);
  });
});

describe("a hub-data ecosystem's topics", () => {
  beforeEach(() => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([PERSONAL, WIDGETS]);
    vi.mocked(useProvisionedFeatures).mockReturnValue(
      held("notes", "documents", "research", "planning", "narratives", "storage", "integrations") as never,
    );
  });

  it("draws Notes, Documents, Research, Planning, Narratives, Storage, Integrations, then Settings", async () => {
    renderFeature({ activeEcoId: PERSONAL.id });
    await screen.findAllByTestId("row");
    expect(topicLabels()).toEqual([
      "Notes", "Documents", "Research", "Planning", "Narratives", "Storage", "Integrations", "Settings",
    ]);
  });

  it("keeps a deep link's typed row while the ecosystem list is still loading", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockReturnValue(new Promise(() => {}));
    vi.mocked(ecosystemsApi.get).mockReturnValue(new Promise(() => {}));
    vi.mocked(useProvisionedFeatures).mockReturnValue({ ...held(), data: undefined, isPending: true } as never);
    renderFeature({ activeEcoId: PERSONAL.id, activeTopic: "notebook" });
    // Notes is the routed row; the other typed rows wait for the type.
    expect(topicLabels()).toContain("Notes");
    expect(topicLabels()).not.toContain("Documents");
  });

  it("draws no Narratives row where the ecosystem does not hold it", async () => {
    vi.mocked(useProvisionedFeatures).mockReturnValue(
      held("notes", "documents", "research", "planning", "storage", "integrations") as never,
    );
    renderFeature({ activeEcoId: PERSONAL.id });
    await screen.findAllByTestId("row");
    expect(topicLabels()).not.toContain("Narratives");
  });

  // The puzzle button was withheld from both hub-data ecosystems; it is in their Features header
  // now, as it is in a product's (Mike, 2026-12-02).
  it("offers the Manage features picker, as a product does, and no Child Ecosystems row", async () => {
    renderFeature({ activeEcoId: PERSONAL.id });
    await screen.findAllByTestId("row");
    expect(screen.getByRole("button", { name: "Manage ecosystem features" })).toBeInTheDocument();
    expect(topicLabels()).not.toContain("Child Ecosystems");
  });

  it("offers the Manage features picker on the Organization ecosystem too", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([ORGANIZATION, WIDGETS]);
    renderFeature({ activeEcoId: ORGANIZATION.id });
    await screen.findAllByTestId("row");
    expect(screen.getByRole("button", { name: "Manage ecosystem features" })).toBeInTheDocument();
  });

  it("still withholds the picker from someone who cannot manage the ecosystem", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([{ ...PERSONAL, canManage: false }, WIDGETS]);
    renderFeature({ activeEcoId: PERSONAL.id });
    await screen.findAllByTestId("row");
    expect(screen.queryByRole("button", { name: "Manage ecosystem features" })).toBeNull();
  });
});

describe("a product or container holding hub-data features", () => {
  beforeEach(() => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([PERSONAL, WIDGETS, ZEBRA]);
    vi.mocked(useProvisionedFeatures).mockReturnValue(held("notes", "documents", "storage") as never);
  });

  it("draws no Notes or Documents row, still has its picker, and keeps Child Ecosystems", async () => {
    renderFeature({ activeEcoId: ZEBRA.id });
    await screen.findAllByTestId("row");
    expect(topicLabels()).toEqual(["Storage", "Child Ecosystems", "Settings"]);
    expect(screen.getByRole("button", { name: "Manage ecosystem features" })).toBeInTheDocument();
  });

  it("draws no hub-data row when the type is unknown (an older backend)", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([eco("legacy", "Legacy")]);
    renderFeature({ activeEcoId: "ecosystem.acme.legacy" });
    await screen.findAllByTestId("row");
    expect(topicLabels()).toEqual(["Storage", "Child Ecosystems", "Settings"]);
  });
});

describe("the organization's row inside its organization", () => {
  const workspaces = (rows: { slug: string; name: string; type: string }[]) =>
    vi.mocked(useWorkspaces).mockReturnValue({ data: rows } as never);
  const labels = () => screen.getAllByTestId("label").map((l) => l.textContent);

  it("reads the organization's name, with no 'Organization' under it, and stays first", async () => {
    workspaces([{ slug: "acme", name: "FishLamp Design", type: "organization" }]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, ORGANIZATION]);
    renderFeature({});
    const rows = await screen.findAllByTestId("row");
    expect(labels()).toEqual(["FishLamp Design", "Widgets"]);
    // No row has a second line: the subtitle "Organization" was removed (Mike, 2026-12-02).
    const sublabels = screen.getAllByTestId("sublabel").map((s) => s.textContent);
    expect(sublabels).toEqual(["", ""]);
    expect(rows[0]!.querySelector("svg")?.getAttribute("class")).toContain("lucide-building");
  });

  it("gives the organization's icon the accent colour, and no other row's", async () => {
    workspaces([{ slug: "acme", name: "FishLamp Design", type: "organization" }]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, ORGANIZATION]);
    renderFeature({ activeEcoId: ORGANIZATION.id });
    const rows = await screen.findAllByTestId("row");
    // Set on the icon itself, so the selected row's gold never reaches it.
    expect(rows[0]!.querySelector("svg")?.getAttribute("class")).toContain("text-apt-blue");
    expect(rows[1]!.querySelector("svg")?.getAttribute("class")).not.toContain("text-apt-blue");
  });

  it("gives an organization row no accent while it reads by its stored name", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, ORGANIZATION]);
    renderFeature({});
    const rows = await screen.findAllByTestId("row");
    expect(labels()).toEqual(["Organization", "Widgets"]);
    expect(rows[0]!.querySelector("svg")?.getAttribute("class")).toContain("lucide-building");
    expect(rows[0]!.querySelector("svg")?.getAttribute("class")).not.toContain("text-apt-blue");
  });

  it("reads the person's name for a personal ecosystem, with no subtitle, and keeps it first", async () => {
    workspaces([{ slug: "acme", name: "Mike Fullerton", type: "individual" }]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, PERSONAL]);
    renderFeature({});
    const rows = await screen.findAllByTestId("row");
    expect(labels()).toEqual(["Mike Fullerton", "Widgets"]);
    expect(screen.getAllByTestId("sublabel").map((s) => s.textContent)).toEqual(["", ""]);
    expect(rows[0]!.querySelector("svg")?.getAttribute("class")).toContain("lucide-user");
  });

  it("keeps the stored names searchable once the rows read by their owners' names", async () => {
    workspaces([{ slug: "acme", name: "FishLamp Design", type: "organization" }]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([ORGANIZATION, PERSONAL]);
    renderFeature({});
    await screen.findAllByTestId("row");
    const search = screen.getAllByTestId("row").map((r) => r.getAttribute("data-search") ?? "");
    // The organization's row reads "FishLamp Design" and shows "Organization" nowhere: the filter
    // still finds it by that word, and by its identifier.
    expect(labels()[0]).toBe("FishLamp Design");
    expect(search[0]).toContain("Organization");
    expect(search[0]).toContain(ORGANIZATION.identifier);
    expect(search[1]).toContain("Personal");
  });

  it("names the personal row from the host's individual workspace", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, PERSONAL]);
    renderFeature({ workspace: { slug: "acme", name: "Mike Fullerton", kind: "individual" } });
    await screen.findAllByTestId("row");
    expect(labels()).toEqual(["Mike Fullerton", "Widgets"]);
  });

  it("keeps 'Personal' while the owner is not known", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, PERSONAL]);
    renderFeature({});
    await screen.findAllByTestId("row");
    expect(labels()).toEqual(["Personal", "Widgets"]);
  });

  it("names the row from the host's workspace, without asking for the rows", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([WIDGETS, ORGANIZATION]);
    renderFeature({ workspace: { slug: "acme", name: "FishLamp Design", kind: "organization" } });
    await screen.findAllByTestId("row");
    expect(labels()).toEqual(["FishLamp Design", "Widgets"]);
    expect(vi.mocked(useWorkspaces)).toHaveBeenLastCalledWith({ enabled: false });
  });

  it("asks for the rows when the host's workspace is another slug", async () => {
    workspaces([{ slug: "acme", name: "FishLamp Design", type: "organization" }]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([ORGANIZATION]);
    renderFeature({ workspace: { slug: "other", name: "Someone Else", kind: "organization" } });
    await screen.findAllByTestId("row");
    expect(labels()).toEqual(["FishLamp Design"]);
  });

  it("takes the first row with the slug as the owner, as the hub does", async () => {
    // A slug is unique only within a type: the hub opens the first (individual) row, so the
    // organization's same-slug row below it names nothing here either — and an individual owner
    // renames only a personal row, never an organization one.
    workspaces([
      { slug: "acme", name: "Mike Fullerton", type: "individual" },
      { slug: "acme", name: "FishLamp Design", type: "organization" },
    ]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([ORGANIZATION]);
    renderFeature({});
    await screen.findAllByTestId("row");
    expect(labels()).toEqual(["Organization"]);
  });

  it("takes no name from a different workspace's row", async () => {
    workspaces([{ slug: "other", name: "Someone Else", type: "organization" }]);
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([ORGANIZATION]);
    renderFeature({});
    await screen.findAllByTestId("row");
    expect(labels()).toEqual(["Organization"]);
  });
});
