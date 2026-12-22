// @vitest-environment jsdom
// The sign-in settings panel for an ecosystem (tenant isolation phase 7, 7.4). The real panel, the
// real ClientAuthSettingsPane wrapper and the real clients run; only `fetch` is stubbed, so each
// test asserts the exact route read and written.
import { afterEach, describe, expect, it, vi } from "vitest";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { ClientAuthSettingsPane } from "./ClientAuthSettingsPane";
import { SignInSettingsPane } from "./SignInSettingsPane";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { signInSettingsQueryKey } from "@adh-sdk/data/ecosystem-config";

const STORED = {
  signupMode: "invite_only",
  loginEnabled: true,
  passwordEnabled: true,
  passkeyEnabled: true,
  tokenEnabled: false,
  allowedProviders: null,
  loginAllowedEmails: null,
};
const CLIENT_AUTH = {
  client_auth: {
    settings: {
      signup_mode: "invite_only",
      login_enabled: true,
      password_enabled: true,
      allowed_providers: null,
      login_allowed_emails: null,
    },
    registration: null,
    providers: [
      { slug: "github", name: "GitHub" },
      { slug: "google", name: "Google" },
    ],
  },
};

type Call = { url: string; method: string; body: unknown };

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

function stubFetch(put: (body: Record<string, unknown>) => Response = (b) => json({ ...STORED, ...b })) {
  const calls: Call[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (url: string, init?: RequestInit) => {
      const method = init?.method ?? "GET";
      const body = init?.body ? JSON.parse(String(init.body)) : undefined;
      calls.push({ url: String(url), method, body });
      if (method === "PUT") return put(body);
      return String(url).includes("/v1/ecosystems/") ? json(CLIENT_AUTH) : json(STORED);
    }),
  );
  return calls;
}

const sw = (name: string) => screen.getByRole("switch", { name });
const save = () => fireEvent.click(screen.getByRole("button", { name: "Save" }));
const settingsCalls = (calls: Call[]) => calls.filter((c) => c.url.includes("/ecosystem/auth-settings/"));

// Each test reads a different ecosystem: the item cache is shared across tests in this file.
let n = 0;
const nextId = () => `eco-sis-${++n}`;

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe("7.4 an ecosystem's sign-in settings panel", () => {
  it("7.4(c): in a workspace the panel for an ecosystem's settings reads from and writes to the ecosystem auth-settings API with that ecosystem's id", async () => {
    const id = nextId();
    const calls = stubFetch();
    render(<ClientAuthSettingsPane ecosystemId={id} />);
    await screen.findByRole("switch", { name: "Passkey" });
    expect(settingsCalls(calls)[0]).toMatchObject({ url: `/api/ecosystem/auth-settings/${id}`, method: "GET" });

    fireEvent.click(sw("Passkey"));
    save();
    await waitFor(() => expect(calls.some((c) => c.method === "PUT")).toBe(true));
    const put = calls.find((c) => c.method === "PUT")!;
    expect(put.url).toBe(`/api/ecosystem/auth-settings/${id}`);
    expect(put.body).toEqual({ passkeyEnabled: false });
    // Never a flag route, the old auth-methods route, or the /v1 client_auth write.
    for (const c of calls) expect(c.url).not.toMatch(/feature[-_]flags|\/auth\/methods/);
    expect(calls.filter((c) => c.method !== "GET" && c.url.includes("/v1/"))).toEqual([]);
    expect(await screen.findByText("Saved.")).toBeTruthy();
  });

  it("7.4(c): switching between two ecosystems in a workspace calls the API for the one shown", async () => {
    const first = nextId();
    const second = nextId();
    const calls = stubFetch();
    const { rerender } = render(<ClientAuthSettingsPane ecosystemId={first} />);
    await screen.findByRole("switch", { name: "Passkey" });
    rerender(<ClientAuthSettingsPane ecosystemId={second} />);
    await waitFor(() =>
      expect(settingsCalls(calls).map((c) => c.url)).toContain(`/api/ecosystem/auth-settings/${second}`),
    );
    await screen.findByRole("switch", { name: "Passkey" });
    fireEvent.click(sw("Personal API token"));
    save();
    await waitFor(() => expect(calls.some((c) => c.method === "PUT")).toBe(true));
    expect(calls.find((c) => c.method === "PUT")!.url).toBe(`/api/ecosystem/auth-settings/${second}`);
  });

  it("7.4(d).5: the panel shows one control per sign-in method plus signups and invitations, for an ecosystem", async () => {
    stubFetch();
    render(<ClientAuthSettingsPane ecosystemId={nextId()} />);
    await screen.findByRole("switch", { name: "Passkey" });
    for (const name of ["Allow sign-in", "Email and password", "Passkey", "Personal API token", "GitHub", "Google"]) {
      expect(screen.getAllByRole("switch", { name })).toHaveLength(1);
    }
    const mode = screen.getByLabelText("Sign-up mode") as HTMLSelectElement;
    expect([...mode.options].map((o) => o.value)).toEqual(["open", "invite_only", "closed"]);
    // An ecosystem has a sign-up list, so its panel keeps the switch for it.
    expect(screen.getAllByRole("switch", { name: "Only listed people" })).toHaveLength(1);
  });

  it("7.4(d).6: a refused save (403) in a Sign-in pane is shown to the user and does not report success", async () => {
    stubFetch(() => json({ error: { message: "You are not an admin of this ecosystem." } }, 403));
    render(<ClientAuthSettingsPane ecosystemId={nextId()} />);
    await screen.findByRole("switch", { name: "Passkey" });
    fireEvent.click(sw("Email and password"));
    save();
    expect(await screen.findByText(/not an admin of this ecosystem/)).toBeTruthy();
    expect(screen.queryByText("Saved.")).toBeNull();
    expect(sw("Email and password")).not.toHaveAttribute("data-checked");
  });

  it("7.4(d).1: ClientAuthSettingsPane is a thin wrapper of the one panel, with no form code of its own", () => {
    const source = readFileSync(resolve(import.meta.dirname, "ClientAuthSettingsPane.tsx"), "utf8");
    expect(source).toContain("<SignInSettingsPane");
    for (const formCode of ["ClientAuthPolicyFields", "<Switch", "<Select", "useSettingsDraft", "DetailsPane"]) {
      expect(source).not.toContain(formCode);
    }
    // The one panel is the only place the form is drawn.
    const panel = readFileSync(resolve(import.meta.dirname, "SignInSettingsPane.tsx"), "utf8");
    expect(panel).toContain("<ClientAuthPolicyFields");
  });
  it("7.4(d).7: the ecosystem's Sign-in pane never calls an `auth-*` flag endpoint and offers no control its location lacks", async () => {
    const calls = stubFetch();
    render(<ClientAuthSettingsPane ecosystemId={nextId()} />);
    await screen.findByRole("switch", { name: "Passkey" });
    // Exactly the ecosystem's controls: the four sign-in switches, the sign-up list switch, one
    // switch per configured provider, and the one sign-up mode select. No provider the
    // ecosystem cannot switch is drawn.
    const names = ["Allow sign-in", "Email and password", "Passkey", "Personal API token", "Only listed people", "GitHub", "Google"];
    expect(screen.getAllByRole("switch")).toHaveLength(names.length);
    for (const name of names) expect(screen.getAllByRole("switch", { name })).toHaveLength(1);
    expect(screen.getAllByRole("combobox")).toHaveLength(1);
    expect(screen.queryByRole("switch", { name: /Okta|Microsoft|Apple/ })).toBeNull();

    fireEvent.click(sw("Passkey"));
    save();
    expect(await screen.findByText("Saved.")).toBeTruthy();
    // Through the read and the save, no call names a flag route or the retired auth-methods route.
    expect(calls.length).toBeGreaterThan(0);
    for (const c of calls) expect(c.url).not.toMatch(/feature[-_]flags|\/flags\b|\/auth\/methods/);
  });
});

describe("9.f6 a platform location's sign-in settings panel", () => {
  it("9.f6 a refused save shows the backend's message: the hub's last provider off, refused by the Operators lockout guard (409)", async () => {
    const LOCKOUT =
      "operators would be locked out of the admin console: at least one sign-in method an operator can use must stay on";
    const calls = stubFetch(() => json({ error: { message: LOCKOUT } }, 409));
    render(
      <SignInSettingsPane
        where={{ location: "hub" }}
        providers={[{ slug: "github", name: "GitHub" }]}
      />,
    );
    await screen.findByRole("switch", { name: "GitHub" });
    fireEvent.click(sw("GitHub"));
    save();
    expect(await screen.findByText(LOCKOUT)).toBeTruthy();
    expect(calls.find((c) => c.method === "PUT")).toMatchObject({
      url: "/api/system/sign-in-settings/hub",
      body: { allowedProviders: [] },
    });
    expect(screen.queryByText("Saved.")).toBeNull();
  });
});

describe("9.f15 a save refreshes the OAuth page's copy of the settings", () => {
  it("9.f15 a successful save invalidates the OAuth page's sign-in settings query for that location, and no other", async () => {
    const client = getToolkitQueryClient();
    // The OAuth page's cached copies of both platform locations, as its useQuery leaves them.
    client.setQueryData(signInSettingsQueryKey("admin"), STORED);
    client.setQueryData(signInSettingsQueryKey("hub"), STORED);
    stubFetch();
    render(
      <SignInSettingsPane
        where={{ location: "admin" }}
        providers={[
          { slug: "github", name: "GitHub" },
          { slug: "google", name: "Google" },
        ]}
      />,
    );
    await screen.findByRole("switch", { name: "Google" });
    expect(client.getQueryState(signInSettingsQueryKey("admin"))?.isInvalidated).toBe(false);
    fireEvent.click(sw("Google"));
    save();
    expect(await screen.findByText("Saved.")).toBeTruthy();
    expect(client.getQueryState(signInSettingsQueryKey("admin"))?.isInvalidated).toBe(true);
    expect(client.getQueryState(signInSettingsQueryKey("hub"))?.isInvalidated).toBe(false);
  });
});
