// @vitest-environment jsdom
// The sign-in settings panel for the two platform locations (tenant isolation phase 7, 7.4). The
// real panel and the real sign-in settings client run; only `fetch` is stubbed (and the platform's
// provider list), so each test asserts the exact route the panel reads and writes.
import { afterEach, describe, expect, it, vi } from "vitest";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";

vi.mock("@adh-sdk/adh-admin-api/auth-config", () => ({
  useProviders: () => ({
    data: [
      { slug: "github", name: "GitHub" },
      { slug: "google", name: "Google" },
    ],
    isLoading: false,
    error: null,
  }),
}));

import { AdminSignInSettingsPane, HubSignInSettingsPane } from "./SignInSettingsPanes";

const STORED = {
  signupMode: "invite_only",
  loginEnabled: true,
  passwordEnabled: true,
  passkeyEnabled: true,
  tokenEnabled: false,
  allowedProviders: null,
  loginAllowedEmails: null,
};

type Call = { url: string; method: string; body: unknown };

/** `fetch` answering every GET with the stored settings and every PUT with `put`. */
function stubFetch(put: (body: Record<string, unknown>) => Response = (b) => json({ ...STORED, ...b })) {
  const calls: Call[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (url: string, init?: RequestInit) => {
      const method = init?.method ?? "GET";
      const body = init?.body ? JSON.parse(String(init.body)) : undefined;
      calls.push({ url: String(url), method, body });
      return method === "PUT" ? put(body) : json(STORED);
    }),
  );
  return calls;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

const sw = (name: string) => screen.getByRole("switch", { name });
const save = () => fireEvent.click(screen.getByRole("button", { name: "Save" }));

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

/** No call names an auth-* flag route or the old auth-methods route. */
function noFlagOrMethodsCall(calls: Call[]) {
  for (const c of calls) {
    expect(c.url).not.toMatch(/feature[-_]flags|\/auth\/methods/);
  }
}

describe("7.4 the platform locations' sign-in settings panel", () => {
  it("7.4(a): in the admin site the panel for the admin site's settings reads from and writes to the admin-site settings API", async () => {
    const calls = stubFetch();
    render(<AdminSignInSettingsPane />);
    await screen.findByRole("switch", { name: "Passkey" });
    expect(calls[0]).toMatchObject({ url: "/api/system/sign-in-settings/admin", method: "GET" });

    fireEvent.click(sw("Passkey"));
    save();
    await waitFor(() => expect(calls.some((c) => c.method === "PUT")).toBe(true));
    const put = calls.find((c) => c.method === "PUT")!;
    expect(put.url).toBe("/api/system/sign-in-settings/admin");
    expect(put.body).toEqual({ passkeyEnabled: false });
    expect(calls.every((c) => !c.url.includes("/hub"))).toBe(true);
    noFlagOrMethodsCall(calls);
    expect(await screen.findByText("Saved.")).toBeTruthy();
  });

  it("7.4(b): in the admin site the panel for the hub site's settings reads from and writes to the hub-site settings API, not the admin one", async () => {
    const calls = stubFetch();
    render(<HubSignInSettingsPane />);
    await screen.findByRole("switch", { name: "Personal API token" });
    expect(calls[0]).toMatchObject({ url: "/api/system/sign-in-settings/hub", method: "GET" });

    fireEvent.click(sw("Personal API token"));
    fireEvent.change(screen.getByLabelText("Sign-up mode"), { target: { value: "open" } });
    save();
    await waitFor(() => expect(calls.some((c) => c.method === "PUT")).toBe(true));
    const put = calls.find((c) => c.method === "PUT")!;
    expect(put.url).toBe("/api/system/sign-in-settings/hub");
    expect(put.body).toEqual({ tokenEnabled: true, signupMode: "open" });
    expect(calls.every((c) => !c.url.includes("/admin"))).toBe(true);
    noFlagOrMethodsCall(calls);
  });

  it("7.4(d).5: the panel shows one control per sign-in method plus signups and invitations, for each location", async () => {
    for (const Pane of [AdminSignInSettingsPane, HubSignInSettingsPane]) {
      stubFetch();
      render(<Pane />);
      await screen.findByRole("switch", { name: "Passkey" });
      for (const name of ["Allow sign-in", "Email and password", "Passkey", "Personal API token", "GitHub", "Google"]) {
        expect(screen.getAllByRole("switch", { name })).toHaveLength(1);
      }
      // Signups and invitations: the sign-up mode (open = both, invite only = invitations, closed = neither).
      const mode = screen.getByLabelText("Sign-up mode") as HTMLSelectElement;
      expect([...mode.options].map((o) => o.value)).toEqual(["open", "invite_only", "closed"]);
      // A platform location has no sign-up list, so the panel offers no control for one.
      expect(screen.queryByRole("switch", { name: "Only listed people" })).toBeNull();
      cleanup();
    }
  });

  it("7.4(d).6: a refused save (403) in a Sign-in pane is shown to the user and does not report success", async () => {
    stubFetch(() => json({ error: { message: "Only operators may change sign-in settings." } }, 403));
    render(<HubSignInSettingsPane />);
    await screen.findByRole("switch", { name: "Passkey" });
    fireEvent.click(sw("Passkey"));
    save();
    expect(await screen.findByText(/Only operators may change sign-in settings/)).toBeTruthy();
    expect(screen.queryByText("Saved.")).toBeNull();
    // The edit is kept, still unsaved.
    expect(sw("Passkey")).not.toHaveAttribute("data-checked");
  });

  it("7.4(d).6: the Operators realm's lockout refusal (409) is shown and does not report success", async () => {
    stubFetch(() =>
      json({ error: { message: "operators would be locked out of the admin console: at least one admin sign-in method must stay on" } }, 409),
    );
    render(<AdminSignInSettingsPane />);
    await screen.findByRole("switch", { name: "Email and password" });
    fireEvent.click(sw("Email and password"));
    save();
    expect(await screen.findByText(/operators would be locked out/)).toBeTruthy();
    expect(screen.queryByText("Saved.")).toBeNull();
  });

  it("7.4(d).1: the admin and hub panes are thin wrappers of the one panel, with no form code of their own", () => {
    const source = readFileSync(resolve(import.meta.dirname, "SignInSettingsPanes.tsx"), "utf8");
    expect(source).toContain('from "@adh-sdk/ecosystem-config"');
    expect(source).toContain("<SignInSettingsPane");
    for (const formCode of ["ClientAuthPolicyFields", "<Switch", "<Select", "useSettingsDraft", "signInSettingsApi"]) {
      expect(source).not.toContain(formCode);
    }
  });
  it("7.4(d).7: the admin and hub Sign-in panes never call an `auth-*` flag endpoint and offer no control their location lacks", async () => {
    for (const Pane of [AdminSignInSettingsPane, HubSignInSettingsPane]) {
      const calls = stubFetch();
      render(<Pane />);
      await screen.findByRole("switch", { name: "Passkey" });
      // Exactly a platform location's controls: the four sign-in switches, one per configured
      // provider, and the sign-up mode. A platform location has no sign-up list, so no switch for one.
      const names = ["Allow sign-in", "Email and password", "Passkey", "Personal API token", "GitHub", "Google"];
      expect(screen.getAllByRole("switch")).toHaveLength(names.length);
      for (const name of names) expect(screen.getAllByRole("switch", { name })).toHaveLength(1);
      expect(screen.getAllByRole("combobox")).toHaveLength(1);
      expect(screen.queryByRole("switch", { name: "Only listed people" })).toBeNull();

      fireEvent.click(sw("Personal API token"));
      save();
      expect(await screen.findByText("Saved.")).toBeTruthy();
      expect(calls.length).toBeGreaterThan(0);
      for (const c of calls) expect(c.url).not.toMatch(/feature[-_]flags|\/flags\b|\/auth\/methods/);
      cleanup();
      vi.unstubAllGlobals();
    }
  });
});
