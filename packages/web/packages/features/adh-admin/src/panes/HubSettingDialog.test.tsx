// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { AuthHttpError } from "@adh-sdk/auth/client";
import type { HubSetting } from "@adh-sdk/adh-admin-api/hub-settings";

// HubSettingDialog calls useUpdateHubSetting()/useResetHubSetting() itself — mock the API-hook
// module boundary so mutateAsync is a spy, with no network and no react-query provider. The pane
// in the same module reads HUB_SETTINGS_KEY at load time, so the mock carries it too.
const { updateAsync, resetAsync } = vi.hoisted(() => ({
  updateAsync: vi.fn(),
  resetAsync: vi.fn(),
}));
vi.mock("@adh-sdk/adh-admin-api/hub-settings", () => ({
  HUB_SETTINGS_KEY: ["admin", "hub-settings"],
  useHubSettings: () => ({ data: [], isLoading: false, error: null, refetch: vi.fn() }),
  useUpdateHubSetting: () => ({ mutateAsync: updateAsync }),
  useResetHubSetting: () => ({ mutateAsync: resetAsync }),
}));

import { HubSettingDialog } from "./HubConfigPane";

afterEach(() => {
  cleanup();
  updateAsync.mockReset();
  resetAsync.mockReset();
});

const base = {
  description: "",
  updatedAt: null,
  updatedBy: null,
};

const INTERVAL: HubSetting = {
  ...base,
  key: "jobs.semanticIndexIntervalMs",
  group: "jobs",
  label: "Search index interval",
  description: "How often changed rows are embedded for search.",
  type: "duration",
  value: 60_000,
  default: 300_000,
  isDefault: false,
  min: 10_000,
  max: 86_400_000,
};

const UNSET_INTERVAL: HubSetting = { ...INTERVAL, value: null, isDefault: true };

const NO_BOUNDS: HubSetting = { ...INTERVAL, min: undefined, max: undefined };

const TIMEOUT: HubSetting = {
  ...INTERVAL,
  key: "general.requestTimeout",
  group: "general",
  label: "Request timeout",
  value: 300_000,
  isDefault: true,
};

const PARTICIPANTS: HubSetting = {
  ...base,
  key: "chat.maxParticipants",
  group: "chat",
  label: "Chat size limit",
  description: "The most people one chat can hold.",
  type: "integer",
  value: 64,
  default: 32,
  isDefault: false,
  min: 2,
  max: 500,
};

const CAP: HubSetting = {
  ...base,
  key: "limits.dailyRequests",
  group: "limits",
  label: "Daily request cap",
  type: "integer",
  value: null,
  default: null,
  isDefault: true,
  nullable: true,
  min: 1,
  max: 1_000_000,
};

const SYNC: HubSetting = {
  ...base,
  key: "integrations.syncEnabled",
  group: "integrations",
  label: "Sync integrations",
  description: "Whether connected integrations sync in the background.",
  type: "boolean",
  value: true,
  default: true,
  isDefault: true,
};

const PRICE: HubSetting = {
  ...base,
  key: "usage.unknownPricePolicy",
  group: "usage",
  label: "Model with no known price",
  description: "How to bill a model whose price is not on file.",
  type: "choice",
  value: "ceiling",
  default: "ceiling",
  isDefault: true,
  choices: ["ceiling", "refuse", "free"],
};

const NAME: HubSetting = {
  ...base,
  key: "general.siteName",
  group: "general",
  label: "Site name",
  type: "text",
  value: "Hub",
  default: "Hub",
  isDefault: true,
  minLength: 2,
  maxLength: 10,
};

const KEY_SET: HubSetting = {
  ...base,
  key: "webSearch.apiKey",
  group: "webSearch",
  label: "Web search API key",
  description: "The key for the MCP web search provider.",
  type: "secret",
  isSet: true,
  isDefault: false,
};

const KEY_UNSET: HubSetting = { ...KEY_SET, isSet: false, isDefault: true };

function show(setting: HubSetting, onClose = vi.fn(), onNavigate = vi.fn()) {
  render(
    <HubSettingDialog
      open
      setting={setting}
      onClose={onClose}
      onNavigate={onNavigate}
    />,
  );
  return { onClose, onNavigate };
}

function saveButton() {
  return screen.getByRole("button", { name: "Save" }) as HTMLButtonElement;
}

function input(name: string) {
  return screen.getByLabelText(name) as HTMLInputElement;
}

function type(name: string, value: string) {
  fireEvent.change(input(name), { target: { value } });
}

describe("the header", () => {
  it("shows the label as the title, the key beside it and the description under it", () => {
    show(INTERVAL);
    expect(screen.getByRole("heading", { name: "Search index interval" })).toBeTruthy();
    expect(screen.getByText("jobs.semanticIndexIntervalMs")).toBeTruthy();
    expect(screen.getByText("How often changed rows are embedded for search.")).toBeTruthy();
  });
});

describe("a duration", () => {
  it("is labelled Run every for a key ending IntervalMs", () => {
    show(INTERVAL);
    expect(screen.getByText("Run every")).toBeTruthy();
    expect(input("Run every")).toBeTruthy();
  });

  it("is labelled Duration for any other key", () => {
    show(TIMEOUT);
    expect(screen.getByText("Duration")).toBeTruthy();
    expect(screen.queryByText("Run every")).toBeNull();
  });

  it("opens on the value split into an amount and its largest whole unit", () => {
    show(INTERVAL);
    expect(input("Run every").value).toBe("1");
    expect((screen.getByLabelText("Unit") as HTMLSelectElement).value).toBe("minutes");
  });

  it("offers seconds, minutes, hours and days", () => {
    show(INTERVAL);
    const options = Array.from((screen.getByLabelText("Unit") as HTMLSelectElement).options);
    expect(options.map((o) => o.value)).toEqual(["seconds", "minutes", "hours", "days"]);
  });

  it("hints the default and the allowed range", () => {
    show(INTERVAL);
    expect(screen.getByText("Default: 5 minutes. Allowed: 10 seconds to 1 day.")).toBeTruthy();
  });

  it("keeps Save disabled while unchanged", () => {
    show(INTERVAL);
    expect(saveButton().disabled).toBe(true);
  });

  it("an untouched duration with no stored value is not dirty", () => {
    show(UNSET_INTERVAL);
    expect(input("Run every").value).toBe("5");
    expect(saveButton().disabled).toBe(true);
  });

  it("saves the amount times the unit, in milliseconds", async () => {
    updateAsync.mockResolvedValue({});
    const { onClose } = show(INTERVAL);
    type("Run every", "5");
    expect(saveButton().disabled).toBe(false);
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({
      key: "jobs.semanticIndexIntervalMs",
      value: 300_000,
    });
    await waitFor(() => expect(onClose).toHaveBeenCalled());
  });

  it("changing the unit converts the amount and keeps the value", () => {
    show(INTERVAL);
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "seconds" } });
    expect(input("Run every").value).toBe("60");
    expect(saveButton().disabled).toBe(true);
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "hours" } });
    expect(Number(input("Run every").value)).toBeCloseTo(1 / 60, 6);
    expect(saveButton().disabled).toBe(true);
  });

  it("converting 90 seconds to minutes reads 1.5", () => {
    updateAsync.mockResolvedValue({});
    show(INTERVAL);
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "seconds" } });
    type("Run every", "90");
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "minutes" } });
    expect(input("Run every").value).toBe("1.5");
    type("Run every", "2");
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({
      key: "jobs.semanticIndexIntervalMs",
      value: 120_000,
    });
  });

  it("accepts a fractional amount that comes to whole milliseconds", () => {
    updateAsync.mockResolvedValue({});
    show(INTERVAL);
    type("Run every", "1.5");
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({
      key: "jobs.semanticIndexIntervalMs",
      value: 90_000,
    });
  });

  it("refuses a value under the minimum, in words", () => {
    show(INTERVAL);
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "seconds" } });
    type("Run every", "5");
    expect(screen.getByText("Must be between 10 seconds and 1 day.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
  });

  it("refuses a value over the maximum", () => {
    show(INTERVAL);
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "days" } });
    type("Run every", "2");
    expect(screen.getByText("Must be between 10 seconds and 1 day.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
  });

  it("refuses a negative amount even when the registry sends no minimum", () => {
    show(NO_BOUNDS);
    type("Run every", "-5");
    expect(screen.getByText("Must not be negative.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
  });

  it("refuses an empty amount", () => {
    show(INTERVAL);
    type("Run every", "");
    expect(screen.getByText("Must be between 10 seconds and 1 day.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
  });

  it("refuses an amount that is not whole milliseconds, without a range message", () => {
    show(INTERVAL);
    fireEvent.change(screen.getByLabelText("Unit"), { target: { value: "seconds" } });
    type("Run every", "10.0005");
    expect(screen.getByText("Must be a whole number of milliseconds.")).toBeTruthy();
    expect(screen.queryByText("Must be between 10 seconds and 1 day.")).toBeNull();
    expect(saveButton().disabled).toBe(true);
  });
});

describe("an integer", () => {
  it("is labelled Value and opens on the value", () => {
    show(PARTICIPANTS);
    expect(screen.getByText("Value")).toBeTruthy();
    expect(input("Value").value).toBe("64");
  });

  it("hints the default and the allowed range", () => {
    show(PARTICIPANTS);
    expect(screen.getByText("Default: 32. Allowed: 2 to 500.")).toBeTruthy();
  });

  it("refuses a value out of range", () => {
    show(PARTICIPANTS);
    type("Value", "0");
    expect(screen.getByText("Must be between 2 and 500.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
    type("Value", "501");
    expect(saveButton().disabled).toBe(true);
  });

  it("refuses a fraction as not whole, not as out of range", () => {
    show(PARTICIPANTS);
    type("Value", "64.5");
    expect(screen.getByText("Must be a whole number.")).toBeTruthy();
    expect(screen.queryByText("Must be between 2 and 500.")).toBeNull();
    expect(saveButton().disabled).toBe(true);
  });

  it("refuses an empty box rather than reading it as zero", () => {
    show(PARTICIPANTS);
    type("Value", "");
    expect(saveButton().disabled).toBe(true);
  });

  it("saves a valid value as a number", () => {
    updateAsync.mockResolvedValue({});
    show(PARTICIPANTS);
    type("Value", "100");
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "chat.maxParticipants", value: 100 });
  });

  it("puts the bounds through the count formatter", () => {
    show(CAP);
    expect(screen.getByText("Default: No cap. Allowed: 1 to 1,000,000.")).toBeTruthy();
  });

  it("has no No cap box when it is not nullable", () => {
    show(PARTICIPANTS);
    expect(screen.queryByRole("checkbox", { name: "No cap" })).toBeNull();
  });
});

describe("a nullable integer", () => {
  it("opens with No cap ticked and the number box disabled when the value is null", () => {
    show(CAP);
    const box = screen.getByRole("checkbox", { name: "No cap" });
    expect(box.getAttribute("aria-checked")).toBe("true");
    expect(input("Value").disabled).toBe(true);
    expect(saveButton().disabled).toBe(true);
  });

  it("unticking No cap and typing a number saves the number", () => {
    updateAsync.mockResolvedValue({});
    show(CAP);
    fireEvent.click(screen.getByRole("checkbox", { name: "No cap" }));
    expect(input("Value").disabled).toBe(false);
    type("Value", "5000");
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "limits.dailyRequests", value: 5000 });
  });

  it("unticking No cap with the box still empty cannot be saved", () => {
    show(CAP);
    fireEvent.click(screen.getByRole("checkbox", { name: "No cap" }));
    expect(saveButton().disabled).toBe(true);
  });

  it("ticking No cap on a capped value saves null", () => {
    updateAsync.mockResolvedValue({});
    show({ ...CAP, value: 50, isDefault: false });
    fireEvent.click(screen.getByRole("checkbox", { name: "No cap" }));
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "limits.dailyRequests", value: null });
  });
});

describe("a boolean", () => {
  it("shows a switch with On beside it, and the default", () => {
    show(SYNC);
    const toggle = screen.getByRole("switch", { name: "Sync integrations" });
    expect(toggle.getAttribute("aria-checked")).toBe("true");
    expect(screen.getByText("On")).toBeTruthy();
    expect(screen.getByText("Default: On.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
  });

  it("switching it off reads Off and saves false", () => {
    updateAsync.mockResolvedValue({});
    show(SYNC);
    fireEvent.click(screen.getByRole("switch", { name: "Sync integrations" }));
    expect(screen.getByText("Off")).toBeTruthy();
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "integrations.syncEnabled", value: false });
  });
});

describe("a choice", () => {
  it("lists each choice by its label and description, marking the default", () => {
    show(PRICE);
    expect(screen.getByRole("radio", { name: "Charge the ceiling price" })).toBeTruthy();
    expect(screen.getByRole("radio", { name: "Refuse the request" })).toBeTruthy();
    expect(screen.getByRole("radio", { name: "Free" })).toBeTruthy();
    expect(screen.getByText("Bill at the highest configured price. (Default)")).toBeTruthy();
    expect(screen.getByText("The call fails until a price is added.")).toBeTruthy();
    expect(screen.getByText("Do not bill it.")).toBeTruthy();
  });

  it("opens on the current value", () => {
    show(PRICE);
    expect(
      screen.getByRole("radio", { name: "Charge the ceiling price" }).getAttribute("aria-checked"),
    ).toBe("true");
    expect(saveButton().disabled).toBe(true);
  });

  it("picking another choice saves its raw value", () => {
    updateAsync.mockResolvedValue({});
    show(PRICE);
    fireEvent.click(screen.getByRole("radio", { name: "Free" }));
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "usage.unknownPricePolicy", value: "free" });
  });

  it("shows an unmapped value raw, with no description", () => {
    show({ ...PRICE, choices: ["ceiling", "mystery"] });
    expect(screen.getByRole("radio", { name: "mystery" })).toBeTruthy();
  });

  it("uses the visitor screening labels", () => {
    show({
      ...PRICE,
      key: "visitor.screenFailurePolicy",
      group: "visitor",
      label: "When screening fails",
      value: "closed",
      default: "closed",
      choices: ["closed", "open"],
    });
    expect(screen.getByRole("radio", { name: "Refuse the message" })).toBeTruthy();
    expect(screen.getByRole("radio", { name: "Let it through" })).toBeTruthy();
    expect(
      screen.getByText("A message that cannot be screened is not sent. (Default)"),
    ).toBeTruthy();
    expect(screen.getByText("A message that cannot be screened is sent unscreened.")).toBeTruthy();
  });
});

describe("text", () => {
  it("is labelled Value, opens on the value and hints the default", () => {
    show(NAME);
    expect(input("Value").value).toBe("Hub");
    expect(screen.getByText("Default: Hub.")).toBeTruthy();
  });

  it("refuses a length outside the bounds", () => {
    show(NAME);
    type("Value", "a");
    expect(screen.getByText("Must be 2 to 10 characters.")).toBeTruthy();
    expect(saveButton().disabled).toBe(true);
  });

  it("saves the typed text", () => {
    updateAsync.mockResolvedValue({});
    show(NAME);
    type("Value", "New name");
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "general.siteName", value: "New name" });
  });
});

describe("a secret", () => {
  it("says a key is set, never prefills, and hints that empty keeps it", () => {
    show(KEY_SET);
    expect(
      screen.getByText(
        "A key is set. It is stored encrypted and cannot be shown. Type a new key to replace it.",
      ),
    ).toBeTruthy();
    expect(input("New key").value).toBe("");
    expect(input("New key").type).toBe("password");
    expect(screen.getByText("Leave empty to keep the current key.")).toBeTruthy();
  });

  it("says no key is set when none is", () => {
    show(KEY_UNSET);
    expect(
      screen.getByText(
        "No key is set. Type one to set it. It is stored encrypted and cannot be shown.",
      ),
    ).toBeTruthy();
  });

  it("keeps Save disabled until something is typed", () => {
    show(KEY_SET);
    expect(saveButton().disabled).toBe(true);
    type("New key", "sk-123");
    expect(saveButton().disabled).toBe(false);
  });

  it("saves the typed key", () => {
    updateAsync.mockResolvedValue({});
    show(KEY_SET);
    type("New key", "sk-123");
    fireEvent.click(saveButton());
    expect(updateAsync).toHaveBeenCalledWith({ key: "webSearch.apiKey", value: "sk-123" });
  });

  it("offers Remove key when one is set, and no Reset to default", async () => {
    resetAsync.mockResolvedValue({});
    const { onClose } = show(KEY_SET);
    expect(screen.queryByRole("button", { name: "Reset to default" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Remove key" }));
    expect(resetAsync).toHaveBeenCalledWith("webSearch.apiKey");
    await waitFor(() => expect(onClose).toHaveBeenCalled());
  });

  it("offers no Remove key when none is set", () => {
    show(KEY_UNSET);
    expect(screen.queryByRole("button", { name: "Remove key" })).toBeNull();
  });
});

describe("Reset to default", () => {
  it("is offered when the setting is changed, and DELETEs then closes", async () => {
    resetAsync.mockResolvedValue({});
    const { onClose } = show(INTERVAL);
    fireEvent.click(screen.getByRole("button", { name: "Reset to default" }));
    expect(resetAsync).toHaveBeenCalledWith("jobs.semanticIndexIntervalMs");
    await waitFor(() => expect(onClose).toHaveBeenCalled());
    expect(updateAsync).not.toHaveBeenCalled();
  });

  it("is not offered when the setting is at its default", () => {
    show(TIMEOUT);
    expect(screen.queryByRole("button", { name: "Reset to default" })).toBeNull();
  });

  it("shows the failure and stays open when the reset fails", async () => {
    resetAsync.mockRejectedValue(new AuthHttpError(500, "Reset failed on the server"));
    const { onClose } = show(PARTICIPANTS);
    fireEvent.click(screen.getByRole("button", { name: "Reset to default" }));
    expect(await screen.findByText("Reset failed on the server")).toBeTruthy();
    expect(onClose).not.toHaveBeenCalled();
  });
});

describe("a rejected save", () => {
  it("shows the backend's 422 message under the control and stays open", async () => {
    updateAsync.mockRejectedValue(new AuthHttpError(422, "Must be at most 400 participants."));
    const { onClose } = show(PARTICIPANTS);
    type("Value", "450");
    fireEvent.click(saveButton());
    expect(await screen.findByText("Must be at most 400 participants.")).toBeTruthy();
    expect(onClose).not.toHaveBeenCalled();
  });

  it("drops the backend's message once the value is edited again", async () => {
    updateAsync.mockRejectedValue(new AuthHttpError(422, "Must be at most 400 participants."));
    show(PARTICIPANTS);
    type("Value", "450");
    fireEvent.click(saveButton());
    await screen.findByText("Must be at most 400 participants.");
    type("Value", "300");
    expect(screen.queryByText("Must be at most 400 participants.")).toBeNull();
  });
});

describe("dirty reporting and the hidden submit", () => {
  /** Whether the dialog's unsaved-changes guard is armed: it vetoes a page unload when it is. */
  function guardArmed(): boolean {
    const event = new Event("beforeunload", { cancelable: true });
    window.dispatchEvent(event);
    return event.defaultPrevented;
  }

  it("arms the unsaved-changes guard once the form holds a change, and disarms it when undone", () => {
    show(PARTICIPANTS);
    expect(guardArmed()).toBe(false);
    type("Value", "100");
    expect(guardArmed()).toBe(true);
    type("Value", "64");
    expect(guardArmed()).toBe(false);
  });

  it("drops the guard when the dialog unmounts while dirty", () => {
    const { unmount } = render(
      <HubSettingDialog open setting={PARTICIPANTS} onClose={vi.fn()} onNavigate={vi.fn()} />,
    );
    type("Value", "100");
    expect(guardArmed()).toBe(true);
    unmount();
    expect(guardArmed()).toBe(false);
  });

  it("the hidden default button is disabled while unchanged, so Enter cannot submit", () => {
    show(PARTICIPANTS);
    const hidden = input("Value")
      .closest("form")!
      .querySelector('button[type="submit"]') as HTMLButtonElement;
    expect(hidden.disabled).toBe(true);
    fireEvent.click(hidden);
    expect(updateAsync).not.toHaveBeenCalled();
  });

  it("does not fire a second write while a save is in flight", () => {
    updateAsync.mockImplementation(() => new Promise(() => {}));
    show(PARTICIPANTS);
    type("Value", "100");
    const hidden = input("Value")
      .closest("form")!
      .querySelector('button[type="submit"]') as HTMLButtonElement;
    fireEvent.click(hidden);
    expect(updateAsync).toHaveBeenCalledTimes(1);
    fireEvent.click(hidden);
    expect(updateAsync).toHaveBeenCalledTimes(1);
  });
});
