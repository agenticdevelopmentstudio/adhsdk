// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";

// The overlay context, replaced: the real provider mounts the settings dialog (a lazy chunk of
// every settings panel), and this pane's whole contract with it is "is there one, and ask it to
// open". `overlay.current` is what the hook answers: null is "no SettingsOverlayProvider above".
const { overlay } = vi.hoisted(() => ({
  overlay: { current: null as { openSettings: () => void } | null },
}));
vi.mock("@adh-sdk/adh/settings", () => ({
  useSettingsOverlay: () => overlay.current,
}));

import { SettingsPane } from "./SettingsPane";

beforeEach(() => {
  overlay.current = null;
});
afterEach(cleanup);

describe("SettingsPane", () => {
  it("shows the title and what the page is for", () => {
    overlay.current = { openSettings: vi.fn() };
    render(<SettingsPane />);
    expect(screen.getByRole("heading", { name: "Settings" })).toBeTruthy();
    expect(screen.getByText(/Your appearance and other personal settings open in a dialog/)).toBeTruthy();
  });

  it("opens the shared settings dialog from its button", () => {
    const openSettings = vi.fn();
    overlay.current = { openSettings };
    render(<SettingsPane />);
    expect(openSettings).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Open settings" }));
    expect(openSettings).toHaveBeenCalledTimes(1);
  });

  it("does not open the dialog on its own", () => {
    const openSettings = vi.fn();
    overlay.current = { openSettings };
    render(<SettingsPane />);
    expect(openSettings).not.toHaveBeenCalled();
    expect(screen.queryByText("Settings aren't available here.")).toBeNull();
  });

  it("says settings aren't available, and draws no button, with no provider above it", () => {
    render(<SettingsPane />);
    expect(screen.getByText("Settings aren't available here.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Open settings" })).toBeNull();
    // The title and the description are still there.
    expect(screen.getByRole("heading", { name: "Settings" })).toBeTruthy();
  });
});
