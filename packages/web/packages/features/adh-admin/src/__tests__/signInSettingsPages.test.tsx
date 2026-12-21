// @vitest-environment jsdom
// 7.4(d).2 (tenant isolation phase 7): the sign-in settings panel's place in the admin site. The
// owner chose Option A on 2026-12-21: a Sign-in page of its own under each workspace's Settings,
// Admin Configuration's for the admin site and Hub Configuration's for the hub site, with the one
// panel as the whole page. The OAuth page beside it is unchanged. The real panes and the real
// sign-in settings client run; only `fetch` and the platform's provider list are stubbed.
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";

vi.mock("@adh-sdk/adh-admin-api/auth-config", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/adh-admin-api/auth-config")>()),
  useProviders: () => ({ data: [{ slug: "github", name: "GitHub" }], isLoading: false, error: null }),
}));

import { ADMIN_SETTINGS_PANES, HUB_SETTINGS_PANES } from "../adminPanes";
import { adminTopicOfPath } from "../adminTopics";
import { AdminAuthenticationPane, HubAuthenticationPane } from "../panes/AuthenticationPane";
import { AdminSignInSettingsPane, HubSignInSettingsPane } from "../panes/SignInSettingsPanes";

const STORED = {
  signupMode: "invite_only",
  loginEnabled: true,
  passwordEnabled: true,
  passkeyEnabled: true,
  tokenEnabled: false,
  allowedProviders: null,
  loginAllowedEmails: null,
};

/** `fetch` answering every request with the stored settings; returns the URLs asked for. */
function stubFetch(): string[] {
  const urls: string[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (url: string) => {
      urls.push(String(url));
      return new Response(JSON.stringify(STORED), { status: 200, headers: { "content-type": "application/json" } });
    }),
  );
  return urls;
}

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

const LOCATIONS = [
  {
    workspace: "admin",
    path: "/admin/settings",
    panes: ADMIN_SETTINGS_PANES as Record<string, unknown>,
    signIn: AdminSignInSettingsPane,
    oauth: AdminAuthenticationPane,
    api: "/api/system/sign-in-settings/admin",
    other: "/hub",
    help: "How operators sign in to this console: which methods are on, who can sign up, and which providers are on.",
  },
  {
    workspace: "hub",
    path: "/hub/settings",
    panes: HUB_SETTINGS_PANES as Record<string, unknown>,
    signIn: HubSignInSettingsPane,
    oauth: HubAuthenticationPane,
    api: "/api/system/sign-in-settings/hub",
    other: "/admin",
    help: "How people sign in to the hub: which methods are on, who can sign up, and which providers are on.",
  },
] as const;

describe("7.4(d).2 the sign-in settings panel's page in the admin site (Option A)", () => {
  for (const loc of LOCATIONS) {
    it(`7.4(d).2: ${loc.workspace}'s Settings lists a Sign-in page, beside an unchanged OAuth page`, () => {
      const topic = adminTopicOfPath(loc.path);
      expect(topic?.workspace).toBe(loc.workspace);
      const parts = topic?.subtopics ?? [];
      const signIn = parts.filter((p) => p.id === "sign-in");
      expect(signIn).toHaveLength(1);
      expect(signIn[0]!.label).toBe("Sign-in");
      expect(signIn[0]!.description).toBe(loc.help);
      expect(adminTopicOfPath(`${loc.path}/sign-in`)?.workspace).toBe(loc.workspace);
      // The OAuth page is still there, still OAuth, still the authentication pane.
      expect(parts.filter((p) => p.id === "oauth").map((p) => p.label)).toEqual(["OAuth"]);
      expect(loc.panes.oauth).toBe(loc.oauth);
      expect(loc.panes.oauth).not.toBe(loc.signIn);
    });

    it(`7.4(d).2: ${loc.workspace}'s Sign-in page is the sign-in settings panel for its own location`, async () => {
      expect(loc.panes["sign-in"]).toBe(loc.signIn);
      const urls = stubFetch();
      const Page = loc.panes["sign-in"] as typeof loc.signIn;
      render(<Page />);
      await screen.findByRole("switch", { name: "Passkey" });
      expect(urls[0]).toBe(loc.api);
      expect(urls.every((u) => !u.includes(loc.other))).toBe(true);
    });
  }
});
