// @vitest-environment jsdom
// Authentication split by entry point (admin-workspaces phase 2, criterion 2.3): the console side
// holds the console's own client and the sign-in methods linked to it; the hub side holds every
// other entry point and the providers. The hooks of `../api/auth-config` are replaced, as in
// AuthenticationPane.config.test.tsx, and the per-client detail read (`authedJson`) answers from
// `state.links`, so each test states its own clients, providers and links.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import type { AuthSide } from "../api/auth-config";

type ReadName = "clients" | "providers" | "methods" | "detail";

const { state, authedJson, mutations } = vi.hoisted(() => {
  const write = () => vi.fn(async (_input: unknown) => ({}));
  return {
    state: {
      clients: [] as unknown[],
      providers: [] as unknown[],
      methods: [] as unknown[],
      /** Client slug -> the slugs of the providers linked to it. */
      links: {} as Record<string, string[]>,
      /** The one read that fails, if any. */
      failing: null as "clients" | "providers" | "methods" | "detail" | null,
    },
    authedJson: vi.fn(),
    mutations: {
      createClient: write(),
      updateClient: write(),
      deleteClient: write(),
      createProvider: write(),
      updateProvider: write(),
      deleteProvider: write(),
      linkProvider: write(),
      unlinkProvider: write(),
      updateAuthMethod: write(),
    },
  };
});

vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
vi.mock("../api/http", () => ({ authedJson }));
vi.mock("../api/auth-config", () => {
  const read = (name: "clients" | "providers" | "methods", data: unknown) =>
    state.failing === name
      ? { data: undefined, isLoading: false, error: new Error("boom") }
      : { data, isLoading: false, error: null };
  const mutation = (mutateAsync: unknown) => () => ({ mutateAsync, isPending: false });
  return {
    ADMIN_CONSOLE_CLIENT_SLUG: "admin",
    useProviders: () => read("providers", state.providers),
    useClients: () => read("clients", state.clients),
    useProviderTemplates: () => ({ data: { templates: {} }, isLoading: false, error: null }),
    useAuthMethods: () => read("methods", state.methods),
    useCreateClient: mutation(mutations.createClient),
    useUpdateClient: mutation(mutations.updateClient),
    useDeleteClient: mutation(mutations.deleteClient),
    useCreateProvider: mutation(mutations.createProvider),
    useUpdateProvider: mutation(mutations.updateProvider),
    useDeleteProvider: mutation(mutations.deleteProvider),
    useLinkProvider: mutation(mutations.linkProvider),
    useUnlinkProvider: mutation(mutations.unlinkProvider),
    useUpdateAuthMethod: mutation(mutations.updateAuthMethod),
  };
});

import { AuthenticationPane } from "./AuthenticationPane";

const DETAIL_URL = "/api/v1/oauth/clients/";
const CORE = { subject_field: "sub", email_field: "email", name_field: "name", avatar_field: "picture" };

function client(slug: string, name: string, origin: string, extra: Record<string, unknown> = {}) {
  return {
    id: slug,
    slug,
    name,
    allowed_return_origins: [origin],
    origins_managed: false,
    is_internal: false,
    ...extra,
  };
}

function provider(slug: string, name: string) {
  return {
    id: slug,
    slug,
    name,
    auth_type: "oauth2_code",
    client_id: `${slug}-client-id`,
    scopes: [],
    identity_mapping: CORE,
  };
}

const ADMIN = client("admin", "Admin Console", "https://admin.agenticdeveloperhub.com", {
  origins_managed: true,
});
const ADH = client("adh", "Hub", "https://agenticdeveloperhub.com");
const PARTNER = client("partner", "Partner App", "https://partner.example");
const GITHUB = provider("github", "GitHub");
const GOOGLE = provider("google", "Google");

const FAILURE = "Couldn't load the authentication settings";
const NOT_FOUND = "This console's entry point was not found";

function mount(side: AuthSide) {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={queryClient}>
      <AuthenticationPane side={side} />
    </QueryClientProvider>,
  );
}

/** Mounts a side and waits for its first section, which is there once the snapshot is built. */
async function mountLoaded(side: AuthSide): Promise<void> {
  mount(side);
  await screen.findByRole("heading", { name: side === "console" ? "Entry point" : "Entry points" });
}

/** The slugs of the clients whose detail the pane asked for. */
function detailsRead(): string[] {
  return authedJson.mock.calls
    .map(([url]) => String(url))
    .filter((url) => url.startsWith(DETAIL_URL))
    .map((url) => url.slice(DETAIL_URL.length))
    .sort();
}

/** The console side's row for one sign-in method. */
function methodRow(name: string): HTMLElement {
  const row = screen.getByText(name).closest("li");
  if (!row) throw new Error(`no sign-in method row for "${name}"`);
  return row;
}

function methodBox(name: string): HTMLElement {
  return within(methodRow(name)).getByRole("checkbox");
}

function isTicked(box: HTMLElement): boolean {
  return box.getAttribute("aria-checked") === "true";
}

/** Opens a hub-side card by its disclosure toggle, which wraps the (separately clickable) title. */
async function openCard(name: string): Promise<void> {
  const title = await screen.findByText(name);
  const toggle = title.closest("[aria-expanded]");
  if (!toggle) throw new Error(`no disclosure around "${name}"`);
  fireEvent.click(toggle);
}

/** The checkbox beside an entry point's name in an open provider card. */
function entryPointBox(name: string): HTMLElement {
  const label = screen.getByText(name, { selector: "label" });
  const row = label.parentElement;
  if (!row) throw new Error(`no row around the "${name}" label`);
  return within(row).getByRole("checkbox");
}

/** Every argument of every write the pane made, as one string to search. */
function everyWrite(): string {
  return JSON.stringify(Object.values(mutations).map((m) => m.mock.calls));
}

beforeEach(() => {
  state.clients = [ADMIN, ADH, PARTNER];
  state.providers = [GITHUB, GOOGLE];
  state.methods = [
    { method: "oauth-github", enabled: true },
    { method: "oauth-google", enabled: true },
  ];
  state.links = { admin: ["github"], adh: [], partner: ["google"] };
  state.failing = null;
  authedJson.mockImplementation(async (url: string) => {
    if (state.failing === "detail") throw new Error("boom");
    const slug = url.slice(DETAIL_URL.length);
    return { providers: (state.links[slug] ?? []).map((s) => ({ slug: s })) };
  });
});

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("the entry points of each side", () => {
  // Case 2.3.1, 2.3.2, 2.3.6, 2.3.22
  it("the console side shows the console's entry point and no other", async () => {
    await mountLoaded("console");

    expect(screen.getByText("Admin Console")).toBeTruthy();
    expect(screen.getByText("admin")).toBeTruthy();
    expect(screen.getByText("https://admin.agenticdeveloperhub.com")).toBeTruthy();
    expect(screen.queryByText("Hub")).toBeNull();
    expect(screen.queryByText("Partner App")).toBeNull();
    expect(screen.queryByText("https://partner.example")).toBeNull();
    expect(screen.queryByRole("heading", { name: "Entry points" })).toBeNull();
    await waitFor(() => expect(detailsRead()).toEqual(["admin"]));
  });

  // Case 2.3.3, 2.3.4, 2.3.5, 2.3.23
  it("the hub side shows every entry point but the console's", async () => {
    await mountLoaded("hub");

    expect(screen.getByText("Hub")).toBeTruthy();
    expect(screen.getByText("Partner App")).toBeTruthy();
    expect(screen.queryByText("Admin Console")).toBeNull();
    expect(screen.queryByRole("heading", { name: "Entry point" })).toBeNull();
    await waitFor(() => expect(detailsRead()).toEqual(["adh", "partner"]));
  });

  // Case 2.3.7
  it("with only the console's entry point, the hub side shows no entry point and still the providers", async () => {
    state.clients = [ADMIN];
    await mountLoaded("hub");

    expect(screen.getByText("No entry points yet.")).toBeTruthy();
    expect(screen.queryByText("Admin Console")).toBeNull();
    expect(screen.getByRole("heading", { name: "Providers" })).toBeTruthy();
    expect(screen.getByText("GitHub")).toBeTruthy();
    expect(screen.getByText("Google")).toBeTruthy();
    expect(detailsRead()).toEqual([]);
  });

  // Case 2.3.8
  it("with no console entry point in the data, the console side shows none and puts no other in its place", async () => {
    state.clients = [ADH, PARTNER];
    mount("console");

    expect(await screen.findByText(NOT_FOUND)).toBeTruthy();
    expect(screen.queryByText("Hub")).toBeNull();
    expect(screen.queryByText("Partner App")).toBeNull();
    expect(screen.queryByRole("heading", { name: "Entry point" })).toBeNull();
    expect(screen.queryByRole("heading", { name: "Sign-in methods" })).toBeNull();
    expect(screen.queryByRole("checkbox")).toBeNull();
    expect(screen.queryByRole("button", { name: "Save" })).toBeNull();
    expect(detailsRead()).toEqual([]);
  });

  // Beyond the cases: D4 looks the console's client up in the unfiltered list.
  it("the console's entry point is found though it is marked internal", async () => {
    state.clients = [{ ...ADMIN, is_internal: true }, ADH, PARTNER];
    await mountLoaded("console");

    expect(screen.getByText("Admin Console")).toBeTruthy();
    expect(screen.queryByText(NOT_FOUND)).toBeNull();
    expect(isTicked(methodBox("GitHub"))).toBe(true);
  });

  // Beyond the cases: the console's card is read-only.
  it("the console side offers no add and no delete", async () => {
    await mountLoaded("console");

    expect(screen.queryByRole("button", { name: /add entry point/i })).toBeNull();
    expect(screen.queryByRole("button", { name: /add provider/i })).toBeNull();
    expect(screen.queryByText("Add Return Origin")).toBeNull();
    expect(screen.queryByLabelText("Remove return origin")).toBeNull();
    expect(screen.queryByRole("button", { name: /delete/i })).toBeNull();
    // No editor for the slug, the name or an origin.
    expect(screen.queryAllByRole("textbox")).toHaveLength(0);
  });
});

describe("the console's sign-in methods", () => {
  // Case 2.3.9, 2.3.13
  it("the console side ticks the methods linked to the console", async () => {
    await mountLoaded("console");

    expect(screen.getByRole("heading", { name: "Sign-in methods" })).toBeTruthy();
    expect(isTicked(methodBox("GitHub"))).toBe(true);
    expect(within(methodRow("GitHub")).getByText("Enabled for this console")).toBeTruthy();
  });

  // Case 2.3.10, 2.3.11 (`google`, linked only to `partner`)
  it("a method not linked to the console is listed unticked on the console side", async () => {
    await mountLoaded("console");

    expect(isTicked(methodBox("Google"))).toBe(false);
    expect(within(methodRow("Google")).getByText("Enabled for this console")).toBeTruthy();
  });

  // Case 2.3.12
  it("with no method linked, the console side shows its entry point and no method ticked", async () => {
    state.links = { admin: [], adh: [], partner: ["google"] };
    await mountLoaded("console");

    expect(screen.getByText("Admin Console")).toBeTruthy();
    const boxes = screen.getAllByRole("checkbox");
    expect(boxes).toHaveLength(2);
    expect(boxes.some(isTicked)).toBe(false);
  });

  // Case 2.3.14
  it("with several methods linked, the console side ticks every one", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    await mountLoaded("console");

    await waitFor(() => expect(isTicked(methodBox("GitHub"))).toBe(true));
    expect(isTicked(methodBox("Google"))).toBe(true);
    expect(screen.getAllByRole("checkbox")).toHaveLength(2);
  });

  // Case 2.3.15
  it("the console side shows no Providers section and no provider credentials", async () => {
    await mountLoaded("console");

    expect(screen.queryByRole("heading", { name: "Providers" })).toBeNull();
    expect(screen.queryByRole("button", { name: /add provider/i })).toBeNull();
    expect(screen.queryByText("Client ID")).toBeNull();
    expect(screen.queryByText("Client Secret")).toBeNull();
    expect(screen.queryByText("github-client-id")).toBeNull();
    expect(screen.queryByDisplayValue("github-client-id")).toBeNull();
    expect(screen.queryByDisplayValue("google-client-id")).toBeNull();
  });

  // Beyond the cases: the global switch stays with Providers on the hub side.
  it("a method switched off globally is marked so on the console side, with no switch", async () => {
    state.methods = [
      { method: "oauth-github", enabled: true },
      { method: "oauth-google", enabled: false },
    ];
    await mountLoaded("console");

    expect(within(methodRow("Google")).getByText("Off for every entry point")).toBeTruthy();
    expect(within(methodRow("GitHub")).queryByText("Off for every entry point")).toBeNull();
    expect(screen.queryByRole("switch")).toBeNull();
    expect(screen.queryByText("Enabled globally")).toBeNull();
  });

  // Beyond the cases: the link and unlink calls are the console side's only writes.
  it("ticking a method on the console side links it to the console and writes nothing else", async () => {
    await mountLoaded("console");

    fireEvent.click(methodBox("Google"));
    await waitFor(() => expect(isTicked(methodBox("Google"))).toBe(true));
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "google" });
    for (const [name, write] of Object.entries(mutations)) {
      if (name !== "linkProvider") expect(write, name).not.toHaveBeenCalled();
    }
  });
});

describe("the hub's providers", () => {
  // Case 2.3.16, 2.3.19
  it("the hub side shows the providers", async () => {
    await mountLoaded("hub");

    expect(screen.getByRole("heading", { name: "Providers" })).toBeTruthy();
    expect(screen.getByRole("button", { name: /add provider/i })).toBeTruthy();
    expect(screen.getByText("GitHub")).toBeTruthy();
    expect(screen.getByText("Google")).toBeTruthy();
    expect(screen.queryByRole("heading", { name: "Sign-in methods" })).toBeNull();

    await openCard("GitHub");
    expect(await screen.findByDisplayValue("github-client-id")).toBeTruthy();
    expect(screen.getByText("Enabled globally")).toBeTruthy();
  });

  // Case 2.3.17
  it("with no provider, the hub side shows the Providers section empty", async () => {
    state.providers = [];
    state.links = { admin: [], adh: [], partner: [] };
    await mountLoaded("hub");

    expect(screen.getByRole("heading", { name: "Providers" })).toBeTruthy();
    expect(screen.getByText("No providers yet.")).toBeTruthy();
    expect(screen.queryByText("GitHub")).toBeNull();
    expect(screen.queryByText("Google")).toBeNull();
  });

  // Case 2.3.18
  it("with one provider, the hub side shows it", async () => {
    state.providers = [GITHUB];
    state.links = { admin: ["github"], adh: [], partner: [] };
    await mountLoaded("hub");

    expect(screen.getByText("GitHub")).toBeTruthy();
    expect(screen.queryByText("Google")).toBeNull();
    expect(screen.queryByText("No providers yet.")).toBeNull();
  });

  // Beyond the cases: the console never has a checkbox in a provider's card.
  it("a provider's entry points on the hub side leave out the console", async () => {
    await mountLoaded("hub");
    await openCard("GitHub");

    expect(await screen.findByText("Enabled for entry points:")).toBeTruthy();
    expect(screen.getByText("Hub", { selector: "label" })).toBeTruthy();
    expect(screen.getByText("Partner App", { selector: "label" })).toBeTruthy();
    expect(screen.queryByText("Admin Console")).toBeNull();
    expect(screen.getAllByRole("checkbox")).toHaveLength(2);
  });

  // Beyond the cases: `github` is linked to the console in the fixture, and a hub-side save
  // must neither unlink it nor touch the console's client in any other way.
  it("a hub-side save names the console's client in no call", async () => {
    await mountLoaded("hub");
    await openCard("GitHub");
    await screen.findByText("Enabled for entry points:");

    fireEvent.click(entryPointBox("Partner App"));
    fireEvent.click(screen.getByRole("switch"));
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "partner", providerSlug: "github" });
    expect(mutations.updateAuthMethod).toHaveBeenCalledWith({ method: "oauth-github", enabled: false });
    expect(mutations.unlinkProvider).not.toHaveBeenCalled();
    expect(everyWrite()).not.toContain('"admin"');
    expect(detailsRead()).not.toContain("admin");
  });
});

describe("a failed load", () => {
  // Case 2.3.20
  it("a failed load shows the failure and nothing else, on each side", async () => {
    const sides: AuthSide[] = ["console", "hub"];
    const reads: ReadName[] = ["clients", "providers", "methods", "detail"];

    for (const side of sides) {
      for (const failing of reads) {
        state.failing = failing;
        mount(side);
        const where = `${side} side, ${failing} read`;

        expect(await screen.findByText(FAILURE), where).toBeTruthy();
        expect(screen.getByRole("alert").textContent, where).toBe("boom");
        expect(screen.queryByRole("heading", { name: /entry point/i }), where).toBeNull();
        expect(screen.queryByRole("heading", { name: /providers|sign-in methods/i }), where).toBeNull();
        expect(screen.queryByText("Admin Console"), where).toBeNull();
        expect(screen.queryByText("Partner App"), where).toBeNull();
        expect(screen.queryByText("GitHub"), where).toBeNull();
        expect(screen.queryByText(NOT_FOUND), where).toBeNull();
        expect(screen.queryByRole("checkbox"), where).toBeNull();
        expect(screen.queryByRole("button", { name: "Save" }), where).toBeNull();

        cleanup();
      }
    }
  });
});
