// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { readFileSync } from "node:fs";
import type { ReactNode } from "react";
import { resolve } from "node:path";

// The sections, replaced: the real ones are every settings panel and the calls each makes, and
// @adh-sdk/adh's userSettingsSections.test.tsx covers how they are assembled. This pane's whole
// contract is "mount the sections, lazily, in place, narrowed to the console's own". The mock
// records the props it is given, so the list the pane hands over can be read back.
const given = vi.hoisted(() => ({ props: [] as { sections?: readonly string[] }[] }));

vi.mock("@adh-sdk/adh/settings/UserSettingsOverlay", () => ({
  UserSettingsSections: (props: { sections?: readonly string[] }) => {
    given.props.push(props);
    return <div data-testid="sections">the settings sections</div>;
  },
  UserSettingsOverlay: () => <div role="dialog">the settings dialog</div>,
}));

// The local-only boundary, replaced by a marked wrapper so the test can see what sits inside it.
// useAppearanceSettings.test.tsx covers what it does (no account write under it).
vi.mock("@adh-sdk/adh/auth", () => ({
  AppearanceLocalOnly: ({ children }: { children: ReactNode }) => (
    <div data-testid="appearance-local-only">{children}</div>
  ),
}));

import { SettingsPane } from "./SettingsPane";
import { CONSOLE_SETTINGS_SECTIONS } from "./consoleSettingsSections";

afterEach(() => {
  cleanup();
  given.props.length = 0;
});

/** The sections list the pane last handed to UserSettingsSections. */
const handed = (): readonly string[] | undefined => given.props[given.props.length - 1]?.sections;

// Every section of the hub account's settings, by id and label (adh's SETTINGS_TOPICS), less
// Appearance. Spelled out rather than read from adh, so a section added there later must be
// placed on one side or the other here by someone who has decided it.
const HUB_ACCOUNT_SECTIONS: readonly (readonly [string, string])[] = [
  ["account", "Account"],
  ["addresses", "Addresses"],
  ["tokens", "API tokens"],
  ["archived", "Archived"],
  ["assistants", "Assistants"],
  ["contacts", "Contact info"],
  ["preferences", "Hub Preferences"],
  ["notifications", "Notifications"],
  ["profile", "Profile"],
  ["security", "Security"],
  ["social", "Social links"],
  ["subscription", "Subscription"],
  ["support-access", "Support access"],
  ["usage", "Usage"],
];

// Read by path, not by `new URL(..., import.meta.url)`: under jsdom that URL is not file:,
// and fileURLToPath throws before any test runs (the workspaceBarLayout.test.tsx idiom).
const source = readFileSync(resolve(import.meta.dirname, "./SettingsPane.tsx"), "utf8");

describe("SettingsPane", () => {
  // Cases 3.1.9 and 3.1.10: the pane is the settings sections themselves.
  it("shows the settings sections in place", async () => {
    render(<SettingsPane />);
    expect(await screen.findByTestId("sections")).toBeTruthy();
    expect(screen.getByTestId("admin-settings-pane").contains(screen.getByTestId("sections"))).toBe(true);
    expect(screen.getByTestId("admin-settings-sections").contains(screen.getByTestId("sections"))).toBe(true);
  });

  // Case 3.1.11: a pane, not an overlay.
  it("opens no dialog", async () => {
    render(<SettingsPane />);
    await screen.findByTestId("sections");
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(document.querySelector("[aria-modal]")).toBeNull();
  });

  // Case 3.1.13: nothing on the pane opens the old overlay.
  it("offers no button that opens the settings dialog", async () => {
    render(<SettingsPane />);
    await screen.findByTestId("sections");
    expect(screen.queryByRole("button", { name: "Open settings" })).toBeNull();
    expect(screen.queryByText(/open in a dialog/)).toBeNull();
    expect(screen.queryByText("Settings aren't available here.")).toBeNull();
  });

  it("does not read the overlay context or mount the dialog", () => {
    expect(source).not.toMatch(/useSettingsOverlay/);
    expect(source).not.toMatch(/openSettings/);
    expect(source).not.toMatch(/<UserSettingsOverlay/);
    expect(source).not.toMatch(/m\.UserSettingsOverlay\b/);
  });

  // One copy: the sections are adh's, the ones its dialog is drawn from. This pane assembles
  // nothing of its own (no registry read, no layout, no unsaved-changes gate).
  it("mounts adh's sections and assembles none of its own", () => {
    expect(source).toMatch(/default: m\.UserSettingsSections\b/);
    for (const own of [/useSettingsTopics/, /visibleTopicId/, /SettingsLayout/, /useExitGate/, /UnsavedChangesAlert/])
      expect(source, String(own)).not.toMatch(own);
  });

  // The topic's help is the "?" every other pane has. Outside a stack (as here) it is drawn in
  // place; under the console's detail header it is drawn up there instead.
  it("shows the help it is given behind the pane's ?", async () => {
    render(<SettingsPane help="Your own settings." />);
    await screen.findByTestId("sections");
    const trigger = screen.getByRole("button", { name: "About this section" });
    expect(screen.getByTestId("admin-settings-help").contains(trigger)).toBe(true);
    await userEvent.setup().click(trigger);
    expect(await screen.findByText("Your own settings.")).toBeTruthy();
  });

  it("draws no ? and no row for it when it is given no help", async () => {
    render(<SettingsPane />);
    await screen.findByTestId("sections");
    expect(screen.queryByTestId("admin-settings-help")).toBeNull();
    expect(screen.queryByRole("button", { name: /^About this section/ })).toBeNull();
  });

  // The sections bring the one "Settings" heading: showing help must not add a second above it.
  it("adds no heading of its own, with help or without", async () => {
    render(<SettingsPane help="Your own settings." />);
    await screen.findByTestId("sections");
    expect(screen.queryByRole("heading")).toBeNull();
    expect(source).not.toMatch(/<FeatureTitle/);
  });

  // The sections are every settings panel: loaded when the pane shows, not with the barrel.
  it("loads the sections lazily", () => {
    expect(source).toMatch(/lazy\(\(\) =>\s*import\("@adh-sdk\/adh\/settings\/UserSettingsOverlay"\)/);
    expect(source).not.toMatch(/^import .* from "@adh-sdk\/adh\/settings/m);
  });
});

// Checklist item 5.2: the sections this pane draws are the console user's own, and none of the
// hub account's. The list is the pane's prop to the shared sections; adh's
// userSettingsSections.test.tsx and settingsTopics.test.ts prove the sections honour it.
describe("SettingsPane: the console user's own sections", () => {
  // Cases 5.2.2, 5.2.8, 5.2.9, 5.2.12 and 5.2.15 (the sections that are there).
  it("hands the sections exactly Appearance", async () => {
    expect(CONSOLE_SETTINGS_SECTIONS).toEqual(["appearance"]);
    render(<SettingsPane />);
    await screen.findByTestId("sections");
    expect(handed()).toBe(CONSOLE_SETTINGS_SECTIONS);
    expect(handed()).toEqual(["appearance"]);
    expect(source).toMatch(/<UserSettingsSections sections=\{CONSOLE_SETTINGS_SECTIONS\} \/>/);
  });

  // Cases 5.2.3 (no Profile), 5.2.4 (no Addresses), 5.2.5 (no Subscription), 5.2.6 (no Usage),
  // 5.2.7 (none of the hub account's other sections), 5.2.12 (a hub-account section in the list
  // by mistake fails here) and 5.2.15 (the sections that are not there).
  it("draws none of the hub account's sections", async () => {
    render(<SettingsPane />);
    await screen.findByTestId("sections");
    const list = handed() ?? [];
    for (const [id, label] of HUB_ACCOUNT_SECTIONS) {
      expect(list, `${label} (${id})`).not.toContain(id);
      expect(CONSOLE_SETTINGS_SECTIONS as readonly string[], `${label} (${id})`).not.toContain(id);
    }
  });

  // Case 5.2.8: the pane always narrows. Without the prop the shared sections would be every
  // hub-account section, so a pane that ever renders them bare is the bug this guards.
  it("never mounts the sections without the console's list", async () => {
    render(<SettingsPane help="Your own settings." />);
    await screen.findByTestId("sections");
    expect(given.props.length).toBeGreaterThan(0);
    for (const props of given.props) expect(props.sections).toBe(CONSOLE_SETTINGS_SECTIONS);
    expect(source).not.toMatch(/<UserSettingsSections\s*\/>/);
  });

  // The operator is signed in through adh's AuthProvider but has no hub account, so Appearance
  // on this pane must be kept on this browser, never POSTed to /api/v1/account: the sections
  // are mounted inside AppearanceLocalOnly, every time.
  it("keeps Appearance local: the sections sit inside AppearanceLocalOnly", async () => {
    render(<SettingsPane />);
    const sections = await screen.findByTestId("sections");
    expect(screen.getByTestId("appearance-local-only").contains(sections)).toBe(true);
    expect(source).toMatch(
      /<AppearanceLocalOnly>\s*<UserSettingsSections sections=\{CONSOLE_SETTINGS_SECTIONS\} \/>\s*<\/AppearanceLocalOnly>/,
    );
  });

  // Case 5.2.1: selecting Settings draws its sections in the detail pane, not in a dialog or on a
  // separate page. The pane renders the sections inline, inside its own element.
  it("draws the console's sections inline in the pane, with no dialog", async () => {
    render(<SettingsPane />);
    const sections = await screen.findByTestId("sections");
    expect(screen.getByTestId("admin-settings-sections").contains(sections)).toBe(true);
    expect(handed()).toEqual(["appearance"]);
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(document.querySelector("[aria-modal]")).toBeNull();
  });
});
