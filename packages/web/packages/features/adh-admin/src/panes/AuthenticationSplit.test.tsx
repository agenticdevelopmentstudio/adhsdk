// @vitest-environment jsdom
// Authentication split by entry point (admin-workspaces phase 2, criterion 2.3): the console side
// holds every operator-realm client (the console's own `admin` first, then `adh-admin` and any other)
// and ONLY the sign-in methods linked to each; the hub side holds every other entry point and the
// providers. The hooks of `@adh-sdk/adh-admin-api/auth-config` are replaced, as in
// AuthenticationPane.config.test.tsx, and the per-client detail read (`getClient`) answers from
// `state.links`, so each test states its own clients, providers and links. Whether a provider is
// offered is the location's sign-in settings (`signInSettingsApi`, stubbed), which this pane only
// READS: `state.methods` still says which providers are off (`{ method: "oauth-<slug>", enabled:
// false }`), for the hub and admin sites alike. The Sign-in page is the one panel that writes them
// (tenant isolation 7.4), so no save here calls `signInSettingsApi.update`.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import type { AuthSide } from "@adh-sdk/adh-admin-api/auth-config";

type ReadName = "clients" | "providers" | "methods" | "detail";

const { state, getClient, mutations } = vi.hoisted(() => {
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
    getClient: vi.fn(),
    mutations: {
      createClient: write(),
      updateClient: write(),
      deleteClient: write(),
      createProvider: write(),
      updateProvider: write(),
      deleteProvider: write(),
      linkProvider: write(),
      unlinkProvider: write(),
      updateSignInSettings: vi.fn(async (_where: unknown, _patch: unknown) => ({})),
    },
  };
});

vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
vi.mock("@adh-sdk/adh-admin-api/auth-config", () => {
  const read = (name: "clients" | "providers" | "methods", data: unknown) =>
    state.failing === name
      ? { data: undefined, isLoading: false, error: new Error("boom") }
      : { data, isLoading: false, error: null };
  const mutation = (mutateAsync: unknown) => () => ({ mutateAsync, isPending: false });
  return {
    ADMIN_CONSOLE_CLIENT_SLUG: "admin",
    getClient,
    useProviders: () => read("providers", state.providers),
    useClients: () => read("clients", state.clients),
    useProviderTemplates: () => ({ data: { templates: {} }, isLoading: false, error: null }),
    useCreateClient: mutation(mutations.createClient),
    useUpdateClient: mutation(mutations.updateClient),
    useDeleteClient: mutation(mutations.deleteClient),
    useCreateProvider: mutation(mutations.createProvider),
    useUpdateProvider: mutation(mutations.updateProvider),
    useDeleteProvider: mutation(mutations.deleteProvider),
    useLinkProvider: mutation(mutations.linkProvider),
    useUnlinkProvider: mutation(mutations.unlinkProvider),
  };
});
vi.mock("@adh-sdk/data/ecosystem-config", async (importOriginal) => {
  // The providers `state.methods` marks off are left out of allowedProviders (null when none is).
  const settings = async () => {
    if (state.failing === "methods") throw new Error("boom");
    const off = (state.methods as { method: string; enabled: boolean }[])
      .filter((m) => !m.enabled)
      .map((m) => m.method.replace(/^oauth-/, ""));
    const slugs = (state.providers as { slug: string }[]).map((p) => p.slug);
    return {
      signupMode: "invite_only",
      loginEnabled: true,
      passwordEnabled: true,
      passkeyEnabled: true,
      tokenEnabled: false,
      allowedProviders: off.length === 0 ? null : slugs.filter((slug) => !off.includes(slug)),
      loginAllowedEmails: null,
    };
  };
  return {
    ...(await importOriginal<typeof import("@adh-sdk/data/ecosystem-config")>()),
    signInSettingsApi: { read: vi.fn(settings), update: mutations.updateSignInSettings },
  };
});

import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import {
  AdminAuthenticationPane,
  AuthenticationPane,
  HubAuthenticationPane,
  OFF_ON_SIGN_IN_PAGE,
  OFFERED_ON_SIGN_IN_PAGE,
} from "./AuthenticationPane";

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

const OPERATOR_ECOSYSTEM = "00000000-0000-4000-8000-00000000a002";
const HUB_ECOSYSTEM = "00000000-0000-4000-8000-00000000a001";

// The console's client is in the operator realm, as migration 0287 left it in adhbackend.
const ADMIN = client("admin", "Admin Console", "https://admin.agenticdeveloperhub.com", {
  origins_managed: true,
  default_ecosystem_id: OPERATOR_ECOSYSTEM,
});
const ADH = client("adh", "Hub", "https://agenticdeveloperhub.com");
const PARTNER = client("partner", "Partner App", "https://partner.example");
const GITHUB = provider("github", "GitHub");
const GOOGLE = provider("google", "Google");
const OKTA = provider("okta", "Okta");

const FAILURE = "Couldn't load the authentication settings";
const NOT_FOUND = "No operator entry point was found";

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
  return getClient.mock.calls.map(([slug]) => String(slug)).sort();
}

// The console's own list and add control; every operator entry point has its own, named for it.
const METHOD_LIST = "Sign-in methods enabled for Admin Console";
const ADD_METHOD = "Add sign-in method for Admin Console";
const NO_METHOD = "No sign-in method is enabled for this entry point.";
const LAST_METHOD = "This entry point needs at least one sign-in method. Add another before removing this one.";
const LAST_WAY_IN =
  "This entry point needs at least one sign-in method that is on. Add another before removing the only one that is.";
const USED_BY_CONSOLE = "Operators sign in with this";
const CONSOLE_LAST_WAY_IN =
  "This is the only working sign-in method of an operator entry point, so it cannot be deleted. Give that entry point another in Admin Configuration first.";

/** The names in the console side's list of sign-in methods, in the order shown. No list (none
 *  enabled) reads as no names. */
function listedMethods(): string[] {
  const list = screen.queryByRole("list", { name: METHOD_LIST });
  if (!list) return [];
  return within(list)
    .getAllByRole("listitem")
    .map((row) => within(row).getByRole("button").getAttribute("aria-label")?.replace(/^Remove /, "") ?? "");
}

/** The console side's row for one listed sign-in method. */
function methodRow(name: string): HTMLElement {
  const list = screen.getByRole("list", { name: METHOD_LIST });
  const row = within(list).getByText(name).closest("li");
  if (!row) throw new Error(`no sign-in method row for "${name}"`);
  return row;
}

/** The add control, which is apart from the list, or null when nothing is left to add. */
function addControl(): HTMLSelectElement | null {
  return screen.queryByRole("combobox", { name: ADD_METHOD }) as HTMLSelectElement | null;
}

/** The providers the add control offers, its placeholder left out. */
function addable(): string[] {
  const control = addControl();
  if (!control) return [];
  return [...control.options].filter((o) => o.value !== "").map((o) => o.textContent ?? "");
}

function addMethod(slug: string): void {
  const control = addControl();
  if (!control) throw new Error("no add control");
  fireEvent.change(control, { target: { value: slug } });
}

function removeButton(name: string): HTMLButtonElement {
  return screen.getByRole("button", { name: `Remove ${name}` }) as HTMLButtonElement;
}

function removeMethod(name: string): void {
  fireEvent.click(removeButton(name));
}

/** Opens a hub-side card by its disclosure toggle, which wraps the (separately clickable) title. */
async function openCard(name: string): Promise<void> {
  const title = await screen.findByText(name);
  const toggle = title.closest("[aria-expanded]");
  if (!toggle) throw new Error(`no disclosure around "${name}"`);
  fireEvent.click(toggle);
}

/** A hub-side provider's card, open or not: the box around its disclosure toggle. */
function providerCard(name: string): HTMLElement {
  const card = screen.getByText(name).closest("[aria-expanded]")?.parentElement?.parentElement;
  if (!card) throw new Error(`no card around "${name}"`);
  return card;
}

/** The Delete trigger of the one open provider card. */
function deleteButton(): HTMLButtonElement {
  return screen.getByRole("button", { name: "Delete" }) as HTMLButtonElement;
}

/** Deletes the one open provider card's provider, through its confirmation. */
function deleteOpenProvider(): void {
  fireEvent.click(deleteButton());
  fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Delete" }));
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
  getClient.mockImplementation(async (slug: string) => {
    if (state.failing === "detail") throw new Error("boom");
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
    // The console's detail is read too, for its links alone (see "the console's sign-in, seen
    // from the hub side"); its entry point is still not shown.
    await waitFor(() => expect(detailsRead()).toEqual(["adh", "admin", "partner"]));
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
    expect(detailsRead()).toEqual(["admin"]);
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
    expect(screen.queryByRole("list", { name: METHOD_LIST })).toBeNull();
    expect(addControl()).toBeNull();
    expect(screen.queryByRole("button", { name: "Save" })).toBeNull();
    expect(detailsRead()).toEqual([]);
  });

  // Beyond the cases: D4 looks the console's client up in the unfiltered list.
  it("the console's entry point is found though it is marked internal", async () => {
    state.clients = [{ ...ADMIN, is_internal: true }, ADH, PARTNER];
    await mountLoaded("console");

    expect(screen.getByText("Admin Console")).toBeTruthy();
    expect(screen.queryByText(NOT_FOUND)).toBeNull();
    expect(listedMethods()).toEqual(["GitHub"]);
  });

  // Beyond the cases: the console's card is read-only.
  it("the console side offers no add and no delete", async () => {
    await mountLoaded("console");

    expect(screen.queryByRole("button", { name: /add entry point/i })).toBeNull();
    expect(screen.queryByRole("button", { name: /add provider/i })).toBeNull();
    expect(screen.queryByText("Add Return Origin")).toBeNull();
    expect(screen.queryByLabelText("Remove return origin")).toBeNull();
    expect(screen.queryByRole("button", { name: /delete/i })).toBeNull();
    // The one remove control is a sign-in method's, never the entry point's.
    expect(screen.getAllByRole("button", { name: /^Remove / }).map((b) => b.getAttribute("aria-label"))).toEqual([
      "Remove GitHub",
    ]);
    // No editor for the slug, the name or an origin.
    expect(screen.queryAllByRole("textbox")).toHaveLength(0);
  });
});

describe("the console's sign-in methods", () => {
  // Case 2.3.9, 2.3.13 (`github` is the one provider linked to `admin`)
  it("the console side lists the method linked to the console, and only it", async () => {
    await mountLoaded("console");

    expect(screen.getByRole("heading", { name: "Sign-in methods" })).toBeTruthy();
    expect(listedMethods()).toEqual(["GitHub"]);
    expect(within(methodRow("GitHub")).getByRole("button", { name: "Remove GitHub" })).toBeTruthy();
    expect(screen.queryByText(NO_METHOD)).toBeNull();
    // The list is not a set of ticks over every provider: it has no checkbox at all.
    expect(screen.queryByRole("checkbox")).toBeNull();
  });

  // Case 2.3.10, 2.3.11 (`google` is linked only to `partner`): criterion 2.3 says the console
  // side shows only the sign-in methods enabled for it, so this one is not in the list, ticked
  // or unticked.
  it("a method linked only to another entry point is absent from the console's list", async () => {
    await mountLoaded("console");

    const list = screen.getByRole("list", { name: METHOD_LIST });
    expect(within(list).queryByText("Google")).toBeNull();
    expect(listedMethods()).not.toContain("Google");
    expect(within(list).getAllByRole("listitem")).toHaveLength(1);
  });

  // Case 2.3.24 (item 2.6): a provider linked to no entry point at all.
  it("a method linked to no entry point is absent from the console's list", async () => {
    state.providers = [GITHUB, GOOGLE, OKTA];
    state.links = { admin: ["github"], adh: [], partner: ["google"] };
    await mountLoaded("console");

    expect(listedMethods()).toEqual(["GitHub"]);
    expect(within(screen.getByRole("list", { name: METHOD_LIST })).queryByText("Okta")).toBeNull();
  });

  // Case 2.3.12
  it("with no method linked, the console side shows its entry point and an empty list", async () => {
    state.links = { admin: [], adh: [], partner: ["google"] };
    await mountLoaded("console");

    expect(screen.getByText("Admin Console")).toBeTruthy();
    expect(screen.getByText(NO_METHOD)).toBeTruthy();
    expect(listedMethods()).toEqual([]);
    expect(screen.queryByRole("list", { name: METHOD_LIST })).toBeNull();
    expect(screen.queryByRole("button", { name: /^Remove / })).toBeNull();
  });

  // Case 2.3.14
  it("with several methods linked, the console side lists every one, by name", async () => {
    state.providers = [GOOGLE, OKTA, GITHUB];
    state.links = { admin: ["google", "github"], adh: [], partner: ["okta"] };
    await mountLoaded("console");

    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));
    expect(listedMethods()).not.toContain("Okta");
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

  // Beyond the cases: neither side has a switch for it; the Sign-in page sets it.
  it("a listed method switched off globally is marked so on the console side, with no switch", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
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
});

describe("linking and unlinking on the console side", () => {
  // Case 2.3.25 (item 2.6): the add control is apart from the list and offers the providers the
  // console is not linked to, and no other.
  it("the add control offers exactly the methods not linked to the console, outside the list", async () => {
    state.providers = [GITHUB, GOOGLE, OKTA];
    await mountLoaded("console");

    const control = addControl();
    expect(control).not.toBeNull();
    expect(addable()).toEqual(["Google", "Okta"]);
    expect(control!.value).toBe("");
    expect(control!.closest("ul")).toBeNull();
    expect(control!.closest("li")).toBeNull();
    expect(within(screen.getByRole("list", { name: METHOD_LIST })).queryByRole("combobox")).toBeNull();
  });

  // Case 2.3.26 (item 2.6)
  it("with every method linked, the console side has no add control", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    await mountLoaded("console");

    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));
    expect(addControl()).toBeNull();
  });

  // Case 2.3.27 (item 2.6): with no provider at all there is nothing listed and nothing to add.
  it("with no provider, the console side lists none and has no add control", async () => {
    state.providers = [];
    state.methods = [];
    state.links = { admin: [], adh: [], partner: [] };
    await mountLoaded("console");

    expect(screen.getByText(NO_METHOD)).toBeTruthy();
    expect(listedMethods()).toEqual([]);
    expect(addControl()).toBeNull();
  });

  // Case 2.3.28 (item 2.6). The link call is the only write.
  it("adding a method moves it into the list, and Save links it to the console and writes nothing else", async () => {
    await mountLoaded("console");

    addMethod("google");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));
    expect(addControl()).toBeNull();
    expect(mutations.linkProvider).not.toHaveBeenCalled();

    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "google" });
    for (const [name, write] of Object.entries(mutations)) {
      if (name !== "linkProvider") expect(write, name).not.toHaveBeenCalled();
    }
  });

  // Case 2.3.29 (item 2.6). The unlink call is the only write.
  it("removing a method takes it out of the list, and Save unlinks it from the console and writes nothing else", async () => {
    // Two linked: the console's last method cannot be removed (see the last-method cases below).
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    await mountLoaded("console");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));

    removeMethod("GitHub");
    await waitFor(() => expect(listedMethods()).toEqual(["Google"]));
    expect(addable()).toEqual(["GitHub"]);
    expect(mutations.unlinkProvider).not.toHaveBeenCalled();

    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.unlinkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.unlinkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "github" });
    for (const [name, write] of Object.entries(mutations)) {
      if (name !== "unlinkProvider") expect(write, name).not.toHaveBeenCalled();
    }
  });

  // Case 2.3.30 (item 2.6): a removal undone before the save is no change to the link.
  it("a method removed and added back before the save is neither linked nor unlinked", async () => {
    // Two linked, so the one removed is not the console's last.
    state.providers = [GITHUB, GOOGLE, OKTA];
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    await mountLoaded("console");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));

    removeMethod("GitHub");
    await waitFor(() => expect(listedMethods()).toEqual(["Google"]));
    addMethod("github");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));
    addMethod("okta");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google", "Okta"]));

    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "okta" });
    expect(mutations.unlinkProvider).not.toHaveBeenCalled();
  });

  // Case 2.3.31 (item 2.6): the console's links are the console's alone. `google` stays linked
  // to `partner`, and no write names another client.
  it("a console-side save names no client but the console's", async () => {
    await mountLoaded("console");

    addMethod("google");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));
    removeMethod("GitHub");
    await waitFor(() => expect(listedMethods()).toEqual(["Google"]));
    // Before the save the console's detail is read once, and no other client's.
    expect(detailsRead()).toEqual(["admin"]);
    const readsBeforeSave = getClient.mock.calls.length;
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.unlinkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledTimes(1);
    expect(everyWrite()).not.toContain('"partner"');
    expect(everyWrite()).not.toContain('"adh"');
    // The save invalidates the oauth reads, so the console's detail is read again after it; every
    // read the save causes is of the console's detail.
    const readsAfterSave = () =>
      getClient.mock.calls.slice(readsBeforeSave).map(([slug]) => String(slug));
    await waitFor(() => expect(readsAfterSave().length).toBeGreaterThan(0));
    expect(readsAfterSave().filter((slug) => slug !== "admin")).toEqual([]);
  });
});

// Review finding claude-code-review/f2: a console with no sign-in method signs no operator in, so
// the last one linked cannot be removed. The count is of the draft, which is what Save would write.
describe("the console's last sign-in method", () => {
  it("the only method's Remove is disabled, with the reason shown, and nothing is unlinked", async () => {
    await mountLoaded("console");

    const remove = removeButton("GitHub");
    expect(remove.disabled).toBe(true);
    const reason = screen.getByText(LAST_METHOD);
    expect(remove.getAttribute("aria-describedby")).toBe(reason.id);

    fireEvent.click(remove);

    expect(listedMethods()).toEqual(["GitHub"]);
    expect(screen.queryByText(NO_METHOD)).toBeNull();
    expect(screen.getByText("All changes saved.")).toBeTruthy();
    expect((screen.getByRole("button", { name: "Save" }) as HTMLButtonElement).disabled).toBe(true);
    expect(mutations.unlinkProvider).not.toHaveBeenCalled();
  });

  it("with two linked, removing one leaves the other's Remove disabled", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    await mountLoaded("console");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));

    expect(removeButton("GitHub").disabled).toBe(false);
    expect(removeButton("Google").disabled).toBe(false);
    expect(screen.queryByText(LAST_METHOD)).toBeNull();

    removeMethod("GitHub");
    await waitFor(() => expect(listedMethods()).toEqual(["Google"]));

    expect(removeButton("Google").disabled).toBe(true);
    expect(screen.getByText(LAST_METHOD)).toBeTruthy();

    removeMethod("Google");
    expect(listedMethods()).toEqual(["Google"]);

    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.unlinkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.unlinkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "github" });
  });

  it("adding a method re-enables removal of the other", async () => {
    await mountLoaded("console");
    expect(removeButton("GitHub").disabled).toBe(true);

    addMethod("google");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));

    expect(removeButton("GitHub").disabled).toBe(false);
    expect(removeButton("Google").disabled).toBe(false);
    expect(screen.queryByText(LAST_METHOD)).toBeNull();

    removeMethod("GitHub");
    await waitFor(() => expect(listedMethods()).toEqual(["Google"]));
    expect(removeButton("Google").disabled).toBe(true);

    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.unlinkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.unlinkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "github" });
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "admin", providerSlug: "google" });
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
    expect(screen.queryByRole("switch")).toBeNull();
    expect(screen.queryByText("Enabled globally")).toBeNull();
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
    state.links = { admin: ["github", "google"], adh: [], partner: ["google"] };
    await mountLoaded("hub");
    await openCard("GitHub");
    await screen.findByText("Enabled for entry points:");

    fireEvent.click(entryPointBox("Partner App"));
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "partner", providerSlug: "github" });
    expect(mutations.updateSignInSettings).not.toHaveBeenCalled();
    expect(mutations.unlinkProvider).not.toHaveBeenCalled();
    expect(everyWrite()).not.toContain('"admin"');
  });
});

// Finding f1 of the adhubwebsite review: the hub side does not list the console's entry point,
// but deleting a provider still reaches the console's sign-in. The console's ways in are the
// providers linked to it, on in the admin site's sign-in settings and not marked for deletion.
describe("the console's sign-in, seen from the hub side", () => {
  it("the hub side marks the provider the console signs in with, and no other", async () => {
    await mountLoaded("hub");

    await waitFor(() => expect(within(providerCard("GitHub")).getByText(USED_BY_CONSOLE)).toBeTruthy());
    expect(within(providerCard("Google")).queryByText(USED_BY_CONSOLE)).toBeNull();
    expect(screen.getAllByText(USED_BY_CONSOLE)).toHaveLength(1);
    // The console's entry point itself stays off this side.
    expect(screen.queryByText("Admin Console")).toBeNull();
  });

  it("deleting the console's only usable provider is disabled, with the reason shown", async () => {
    await mountLoaded("hub");
    await openCard("GitHub");
    await screen.findByText("Enabled for entry points:");

    const reason = screen.getByText(CONSOLE_LAST_WAY_IN);
    expect(deleteButton().disabled).toBe(true);
    expect(deleteButton().getAttribute("aria-describedby")).toBe(reason.id);

    fireEvent.click(deleteButton());

    expect(screen.queryByRole("dialog")).toBeNull();
    expect(screen.queryByRole("button", { name: "Restore" })).toBeNull();
    expect((screen.getByRole("button", { name: "Save" }) as HTMLButtonElement).disabled).toBe(true);
    expect(mutations.deleteProvider).not.toHaveBeenCalled();
  });

  it("the console's only usable provider has no switch on the hub side: the Sign-in page sets it", async () => {
    await mountLoaded("hub");
    await openCard("GitHub");
    await screen.findByText("Enabled for entry points:");

    expect(screen.queryByRole("switch")).toBeNull();
    expect(screen.queryByText("Enabled globally")).toBeNull();
    expect(screen.getByText(CONSOLE_LAST_WAY_IN)).toBeTruthy();
    expect(screen.getByText("All changes saved.")).toBeTruthy();
    expect(mutations.updateSignInSettings).not.toHaveBeenCalled();
  });

  it("with two usable, one can be deleted and then the other cannot", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    await mountLoaded("hub");
    await waitFor(() => expect(screen.getAllByText(USED_BY_CONSOLE)).toHaveLength(2));

    await openCard("GitHub");
    await screen.findByText("Enabled for entry points:");
    expect(deleteButton().disabled).toBe(false);
    expect(screen.queryByText(CONSOLE_LAST_WAY_IN)).toBeNull();

    deleteOpenProvider();
    await screen.findByRole("button", { name: "Restore" });
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());

    await openCard("Google");
    await waitFor(() => expect(screen.getByText(CONSOLE_LAST_WAY_IN)).toBeTruthy());
    expect(deleteButton().disabled).toBe(true);

    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.deleteProvider).toHaveBeenCalledTimes(1));
    expect(mutations.deleteProvider).toHaveBeenCalledWith("github");
  });

  it("a linked provider that is off globally is no way in, so the one that is on is the last", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    state.methods = [
      { method: "oauth-github", enabled: true },
      { method: "oauth-google", enabled: false },
    ];
    await mountLoaded("hub");
    await waitFor(() => expect(screen.getAllByText(USED_BY_CONSOLE)).toHaveLength(2));

    await openCard("GitHub");
    await screen.findByText(CONSOLE_LAST_WAY_IN);
    expect(deleteButton().disabled).toBe(true);
  });

  it("a provider the console does not use is unaffected", async () => {
    await mountLoaded("hub");
    await openCard("Google");
    await screen.findByText("Enabled for entry points:");

    expect(screen.queryByText(CONSOLE_LAST_WAY_IN)).toBeNull();
    expect(deleteButton().disabled).toBe(false);

    deleteOpenProvider();
    await screen.findByRole("button", { name: "Restore" });
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.deleteProvider).toHaveBeenCalledTimes(1));
    expect(mutations.deleteProvider).toHaveBeenCalledWith("google");
  });
});

// The same count on the console side: of several linked, the only one that is on stays.
describe("the console's last working sign-in method", () => {
  it("with two linked and one off globally, the one that is on cannot be removed and the other can", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    state.methods = [
      { method: "oauth-github", enabled: true },
      { method: "oauth-google", enabled: false },
    ];
    await mountLoaded("console");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub", "Google"]));

    expect(removeButton("GitHub").disabled).toBe(true);
    expect(removeButton("Google").disabled).toBe(false);
    expect(screen.getByText(LAST_WAY_IN)).toBeTruthy();
    expect(screen.queryByText(LAST_METHOD)).toBeNull();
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
        expect(screen.queryByRole("list", { name: METHOD_LIST }), where).toBeNull();
        expect(addControl(), where).toBeNull();
        expect(screen.queryByRole("button", { name: "Save" }), where).toBeNull();

        cleanup();
      }
    }
  });
});

/** Mounts a workspace's OAuth part the way the console does: through the pinned pane. */
function mountPart(side: AuthSide) {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const Pane = side === "console" ? AdminAuthenticationPane : HubAuthenticationPane;
  return render(
    <QueryClientProvider client={queryClient}>
      <Pane />
    </QueryClientProvider>,
  );
}

/** The pane's title: the FeatureTitle heading, the first heading the pane renders. */
function title(): string {
  return screen.getAllByRole("heading")[0]?.textContent ?? "";
}

describe("the OAuth pane", () => {
  it("2.4.1: in the admin workspace it renders no topic list", async () => {
    mountPart("console");
    await screen.findByRole("heading", { name: "Entry point" });
    expect(screen.queryByRole("navigation")).toBeNull();
    expect(screen.queryByRole("button", { name: "OAuth" })).toBeNull();
    expect(document.querySelector("aside")).toBeNull();
  });

  it("2.4.2: in the hub workspace it renders no topic list", async () => {
    mountPart("hub");
    await screen.findByRole("heading", { name: "Entry points" });
    expect(screen.queryByRole("navigation")).toBeNull();
    expect(screen.queryByRole("button", { name: "OAuth" })).toBeNull();
    expect(document.querySelector("aside")).toBeNull();
  });

  it("2.4.3, 2.4.5: in the admin workspace it is titled OAuth, not Authentication", async () => {
    mountPart("console");
    await screen.findByRole("heading", { name: "Entry point" });
    expect(title()).toBe("OAuth");
    expect(screen.queryByRole("heading", { name: "Authentication" })).toBeNull();
  });

  it("2.4.4, 2.4.5: in the hub workspace it is titled OAuth, not Authentication", async () => {
    mountPart("hub");
    await screen.findByRole("heading", { name: "Entry points" });
    expect(title()).toBe("OAuth");
    expect(screen.queryByRole("heading", { name: "Authentication" })).toBeNull();
  });

  it("2.4.5: a failed load is titled OAuth too", async () => {
    state.failing = "clients";
    mountPart("hub");
    expect(await screen.findByText(FAILURE)).toBeTruthy();
    expect(title()).toBe("OAuth");
  });

  it("2.4.6: opening it shows its sections at once, with nothing to select first", async () => {
    mountPart("console");
    expect(await screen.findByRole("heading", { name: "Entry point" })).toBeTruthy();
    expect(screen.getByRole("heading", { name: "Sign-in methods" })).toBeTruthy();
    cleanup();
    mountPart("hub");
    expect(await screen.findByRole("heading", { name: "Entry points" })).toBeTruthy();
    expect(screen.getByRole("heading", { name: "Providers" })).toBeTruthy();
    expect(screen.queryByRole("button", { current: "page" })).toBeNull();
  });

  it("2.4.7: with no entry points and no providers it still shows its sections, empty, and no topic list", async () => {
    state.clients = [ADMIN];
    state.providers = [];
    state.links = { admin: [] };
    mountPart("hub");
    expect(await screen.findByText("No entry points yet.")).toBeTruthy();
    expect(screen.getByRole("heading", { name: "Providers" })).toBeTruthy();
    expect(screen.queryByRole("navigation")).toBeNull();
    expect(title()).toBe("OAuth");
  });

  it("2.4.8: the pinned panes are the AuthenticationPane, one per side", () => {
    expect(AdminAuthenticationPane.displayName).toBe("AuthenticationPane(console)");
    expect(HubAuthenticationPane.displayName).toBe("AuthenticationPane(hub)");
  });
});

describe("the hub's OAuth list hides the operator realm", () => {
  const ADH_ADMIN = client("adh-admin", "ADH Admin", "https://admin.example", {
    default_ecosystem_id: OPERATOR_ECOSYSTEM,
  });
  const LATER = client("ops-portal", "Ops Portal", "https://ops.example", {
    default_ecosystem_id: OPERATOR_ECOSYSTEM,
  });
  const HUB_CLIENT = client("adh-web", "Hub Web", "https://web.example", { default_ecosystem_id: HUB_ECOSYSTEM });
  const ADMINISH = client("admin-tools", "Admin Tools", "https://tools.example", {
    default_ecosystem_id: HUB_ECOSYSTEM,
  });

  /** The entry point names the hub side lists: its disclosure titles, in order. */
  async function hubEntryPoints(): Promise<string[]> {
    mount("hub");
    await screen.findByRole("heading", { name: "Entry points" });
    const names = ["Admin Console", "ADH Admin", "Ops Portal", "Hub", "Hub Web", "Partner App", "Admin Tools"];
    return names.filter((n) => screen.queryByText(n) !== null);
  }

  it("2.5.1: with no operator-realm client it lists every client", async () => {
    state.clients = [ADH, PARTNER, HUB_CLIENT];
    state.links = {};
    expect(await hubEntryPoints()).toEqual(["Hub", "Hub Web", "Partner App"]);
  });

  it("2.5.2: it leaves out the admin client", async () => {
    state.clients = [ADMIN, ADH];
    expect(await hubEntryPoints()).toEqual(["Hub"]);
  });

  it("2.5.3: it leaves out the adh-admin client", async () => {
    state.clients = [ADH_ADMIN, ADH];
    state.links = {};
    expect(await hubEntryPoints()).toEqual(["Hub"]);
  });

  it("2.5.4: it leaves out admin and adh-admin together", async () => {
    state.clients = [ADMIN, ADH_ADMIN, ADH];
    expect(await hubEntryPoints()).toEqual(["Hub"]);
  });

  it("2.5.5: it leaves out a later operator-realm client under a new slug", async () => {
    state.clients = [LATER, ADH];
    state.links = {};
    expect(await hubEntryPoints()).toEqual(["Hub"]);
  });

  it("2.5.6: it lists a hub client whose slug looks like an admin one", async () => {
    state.clients = [ADMINISH, ADH];
    state.links = {};
    expect(await hubEntryPoints()).toEqual(["Hub", "Admin Tools"]);
  });

  it("2.5.6: the slug alone hides nothing: a hub-realm client named admin is listed", async () => {
    state.clients = [client("admin", "Imposter Admin", "https://x.example", { default_ecosystem_id: HUB_ECOSYSTEM })];
    state.links = {};
    mount("hub");
    await screen.findByRole("heading", { name: "Entry points" });
    expect(screen.getByText("Imposter Admin")).toBeTruthy();
  });

  it("2.5.7: from a mix it lists only the clients outside the operator realm", async () => {
    state.clients = [ADMIN, ADH, ADH_ADMIN, PARTNER, LATER, HUB_CLIENT];
    expect(await hubEntryPoints()).toEqual(["Hub", "Hub Web", "Partner App"]);
  });

  it("2.5.8: with every client in the operator realm it lists none", async () => {
    state.clients = [ADMIN, ADH_ADMIN, LATER];
    mount("hub");
    expect(await screen.findByText("No entry points yet.")).toBeTruthy();
    expect(screen.queryByText("Admin Console")).toBeNull();
    expect(screen.queryByText("ADH Admin")).toBeNull();
    expect(screen.queryByText("Ops Portal")).toBeNull();
  });

  it("2.5.9: a client with no default ecosystem, absent or null, is listed", async () => {
    state.clients = [ADH, client("nulled", "Nulled", "https://n.example", { default_ecosystem_id: null })];
    state.links = {};
    mount("hub");
    await screen.findByRole("heading", { name: "Entry points" });
    expect(screen.getByText("Hub")).toBeTruthy();
    expect(screen.getByText("Nulled")).toBeTruthy();
  });

  it("2.5.10: the admin side lists the operator realm: admin and adh-admin show there, and no hub client", async () => {
    state.clients = [ADMIN, ADH_ADMIN, ADH];
    mount("console");
    await waitFor(() => expect(screen.getAllByRole("heading", { name: "Entry point" })).toHaveLength(2));
    expect(screen.getByText("Admin Console")).toBeTruthy();
    expect(screen.getByText("ADH Admin")).toBeTruthy();
    expect(screen.queryByText("Hub")).toBeNull();
  });

  it("2.5.11: AuthenticationPane carries the filter, by default_ecosystem_id alone", async () => {
    const { isOperatorRealmClient } = await import("./AuthenticationPane");
    expect(isOperatorRealmClient({ default_ecosystem_id: OPERATOR_ECOSYSTEM })).toBe(true);
    expect(isOperatorRealmClient({ default_ecosystem_id: HUB_ECOSYSTEM })).toBe(false);
    expect(isOperatorRealmClient({ default_ecosystem_id: null })).toBe(false);
    expect(isOperatorRealmClient({})).toBe(false);
  });
});

// Finding f3 of the phase 2 review: the two sides partition the clients on the operator realm, so
// `adh-admin` (the operator CLI's client, its links copied from `admin`'s) is on the console side
// and off the hub side, and the last-way-in guard holds for it as for the console's own client.
describe("every operator-realm client is the console side's", () => {
  const ADH_ADMIN = client("adh-admin", "ADH Admin", "https://admin.example", {
    default_ecosystem_id: OPERATOR_ECOSYSTEM,
  });

  /** One operator entry point's block on the console side. */
  function block(name: string): HTMLElement {
    return screen.getByRole("region", { name });
  }

  /** The names in one operator entry point's list of sign-in methods. */
  function methodsOf(name: string): string[] {
    const list = within(block(name)).queryByRole("list", { name: `Sign-in methods enabled for ${name}` });
    if (!list) return [];
    return within(list)
      .getAllByRole("listitem")
      .map((row) => within(row).getByRole("button").getAttribute("aria-label")?.replace(/^Remove /, "") ?? "");
  }

  beforeEach(() => {
    state.clients = [ADH_ADMIN, ADH, ADMIN];
    state.providers = [GITHUB, GOOGLE, OKTA];
    state.methods = [
      { method: "oauth-github", enabled: true },
      { method: "oauth-google", enabled: true },
      { method: "oauth-okta", enabled: true },
    ];
    state.links = { admin: ["github", "google"], "adh-admin": ["google"], adh: [] };
  });

  it("the console side shows adh-admin with its own sign-in methods, after admin", async () => {
    mount("console");
    await waitFor(() => expect(screen.getAllByRole("heading", { name: "Entry point" })).toHaveLength(2));

    const admin = block("Admin Console");
    const adhAdmin = block("ADH Admin");
    expect(within(adhAdmin).getByText("adh-admin")).toBeTruthy();
    // `admin` first, though the data lists `adh-admin` before it.
    expect(admin.compareDocumentPosition(adhAdmin) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    await waitFor(() => expect(methodsOf("ADH Admin")).toEqual(["Google"]));
    expect(methodsOf("Admin Console")).toEqual(["GitHub", "Google"]);
    expect(screen.queryByText("Hub")).toBeNull();
    expect(detailsRead()).toEqual(["adh-admin", "admin"]);
  });

  it("adh-admin's only method cannot be removed, and a link added to it is saved to it alone", async () => {
    mount("console");
    await waitFor(() => expect(methodsOf("ADH Admin")).toEqual(["Google"]));

    const adhAdmin = block("ADH Admin");
    const remove = within(adhAdmin).getByRole("button", { name: "Remove Google" }) as HTMLButtonElement;
    expect(remove.disabled).toBe(true);
    expect(remove.getAttribute("aria-describedby")).toBe(within(adhAdmin).getByText(LAST_METHOD).id);
    // The console's Google is not its last, so it can go.
    const adminRemove = within(block("Admin Console")).getByRole("button", { name: "Remove Google" }) as HTMLButtonElement;
    expect(adminRemove.disabled).toBe(false);

    fireEvent.change(within(adhAdmin).getByRole("combobox", { name: "Add sign-in method for ADH Admin" }), {
      target: { value: "okta" },
    });
    await waitFor(() => expect(methodsOf("ADH Admin")).toEqual(["Google", "Okta"]));
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.linkProvider).toHaveBeenCalledWith({ clientSlug: "adh-admin", providerSlug: "okta" });
    expect(mutations.unlinkProvider).not.toHaveBeenCalled();
  });

  it("the hub side leaves adh-admin out, though it reads adh-admin's links", async () => {
    await mountLoaded("hub");

    expect(screen.getByText("Hub")).toBeTruthy();
    expect(screen.queryByText("ADH Admin")).toBeNull();
    expect(screen.queryByText("Admin Console")).toBeNull();
    await waitFor(() => expect(detailsRead()).toEqual(["adh", "adh-admin", "admin"]));
  });

  it("a hub delete is refused when adh-admin would lose its last method, though admin has another", async () => {
    // Google is admin's second way in but adh-admin's only one.
    await mountLoaded("hub");
    await waitFor(() => expect(within(providerCard("Google")).getByText(USED_BY_CONSOLE)).toBeTruthy());

    await openCard("Google");
    await screen.findByText(CONSOLE_LAST_WAY_IN);
    expect(deleteButton().disabled).toBe(true);
    expect(screen.queryByRole("switch")).toBeNull();

    fireEvent.click(deleteButton());

    expect(screen.queryByRole("dialog")).toBeNull();
    expect(screen.getByText("All changes saved.")).toBeTruthy();
    expect(mutations.deleteProvider).not.toHaveBeenCalled();
    expect(mutations.updateSignInSettings).not.toHaveBeenCalled();
  });

  it("a provider only adh-admin uses is marked on the hub side", async () => {
    state.links = { admin: ["github"], "adh-admin": ["okta", "google"], adh: [] };
    await mountLoaded("hub");

    await waitFor(() => expect(within(providerCard("Okta")).getByText(USED_BY_CONSOLE)).toBeTruthy());
    expect(screen.getAllByText(USED_BY_CONSOLE)).toHaveLength(3);
  });
});

// Tenant isolation 7.4 (Option A, 2026-12-21): the Sign-in page is the one panel that edits a
// location's sign-in settings. The OAuth page shows which providers they leave out, says where that
// is set, and has no code path that writes them.
describe("7.4: the OAuth page writes no sign-in settings", () => {
  it("7.4(d).3, 7.4.oauth.1: the hub side says the providers offered are set on the Sign-in page", async () => {
    await mountLoaded("hub");

    expect(screen.getByText(OFFERED_ON_SIGN_IN_PAGE)).toBeTruthy();
    expect(screen.queryByRole("switch")).toBeNull();
  });

  it("7.4(d).3, 7.4.oauth.2: a provider the hub site's sign-in settings leave out is noted so, with no switch", async () => {
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    state.methods = [
      { method: "oauth-github", enabled: true },
      { method: "oauth-google", enabled: false },
    ];
    await mountLoaded("hub");
    await openCard("Google");
    await openCard("GitHub");

    await waitFor(() => expect(within(providerCard("Google")).getByText(OFF_ON_SIGN_IN_PAGE)).toBeTruthy());
    expect(within(providerCard("GitHub")).queryByText(OFF_ON_SIGN_IN_PAGE)).toBeNull();
    expect(screen.queryByRole("switch")).toBeNull();
  });

  it("7.4(d).4, 7.4.oauth.3: a hub-side save that deletes, renames and links providers writes no sign-in settings", async () => {
    state.providers = [GITHUB, GOOGLE, OKTA];
    state.links = { admin: ["github", "google"], adh: [], partner: [] };
    state.methods = [
      { method: "oauth-github", enabled: true },
      { method: "oauth-google", enabled: false },
      { method: "oauth-okta", enabled: true },
    ];
    await mountLoaded("hub");
    await waitFor(() => expect(screen.getAllByText(USED_BY_CONSOLE)).toHaveLength(2));

    await openCard("Okta");
    deleteOpenProvider();
    await screen.findByRole("button", { name: "Restore" });
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());

    await openCard("Google");
    const google = providerCard("Google");
    await within(google).findByText("Enabled for entry points:");
    const partner = within(google).getByText("Partner App", { selector: "label" }).parentElement;
    if (!partner) throw new Error("no Partner App row in Google's card");
    fireEvent.click(within(partner).getByRole("checkbox"));
    fireEvent.change(within(google).getByDisplayValue("google"), { target: { value: "google-workspace" } });
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.deleteProvider).toHaveBeenCalledWith("okta"));
    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.updateProvider).toHaveBeenCalledWith(expect.objectContaining({ slug: "google-workspace" }));
    expect(mutations.updateSignInSettings).not.toHaveBeenCalled();
  });

  it("7.4(d).4, 7.4.oauth.4: a console-side save writes no sign-in settings", async () => {
    state.links = { admin: ["github"], adh: [], partner: [] };
    await mountLoaded("console");
    await waitFor(() => expect(listedMethods()).toEqual(["GitHub"]));

    addMethod("google");
    fireEvent.click(screen.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(mutations.linkProvider).toHaveBeenCalledTimes(1));
    expect(mutations.updateSignInSettings).not.toHaveBeenCalled();
  });

  it("7.4(d).3, 7.4.oauth.5: the pane's source calls no sign-in settings write, so no path can", () => {
    const source = readFileSync(resolve(import.meta.dirname, "AuthenticationPane.tsx"), "utf8");
    expect(source).toContain("signInSettingsApi.read(");
    expect(source).not.toMatch(/signInSettingsApi\s*\.\s*update/);
    expect(source).not.toMatch(/sign-in-settings\/(hub|admin)/);
    expect(source).not.toMatch(/\bSwitch\b/);
  });
});
