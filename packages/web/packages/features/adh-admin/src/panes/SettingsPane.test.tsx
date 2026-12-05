// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

// The sections, replaced: the real ones are every settings panel and the calls each makes, and
// SettingsSections.test.tsx covers how they are assembled. This pane's whole contract is "mount
// the sections, lazily, in place".
vi.mock("./SettingsSections", () => ({
  SettingsSections: () => <div data-testid="sections">the settings sections</div>,
}));

import { SettingsPane } from "./SettingsPane";

afterEach(cleanup);

const source = readFileSync(fileURLToPath(new URL("./SettingsPane.tsx", import.meta.url)), "utf8");

describe("SettingsPane", () => {
  // Cases 3.1.9 and 3.1.10: the pane is the settings sections themselves.
  it("shows the settings sections in place", async () => {
    render(<SettingsPane />);
    expect(await screen.findByTestId("sections")).toBeTruthy();
    expect(screen.getByTestId("admin-settings-pane").contains(screen.getByTestId("sections"))).toBe(true);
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
    expect(source).not.toMatch(/UserSettingsOverlay/);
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
    expect(source).toMatch(/lazy\(\(\) =>\s*import\("\.\/SettingsSections"\)/);
    expect(source).not.toMatch(/^import .* from "\.\/SettingsSections"/m);
    expect(source).not.toMatch(/^import .* from "@adh-sdk\/adh\/settings/m);
  });
});
