// @vitest-environment jsdom
// Hub Config at the http boundary: each call hits the legacy admin path with the documented
// method and body, the list unwraps `settings`, keys are encoded, and both mutations refresh the list.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { createElement, type ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";

const { authedJson } = vi.hoisted(() => ({ authedJson: vi.fn() }));
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
}));

const {
  HUB_SETTINGS_KEY,
  fetchHubSettings,
  hubSettingPath,
  resetHubSetting,
  updateHubSetting,
  useHubSettings,
  useResetHubSetting,
  useUpdateHubSetting,
} = await import("../hub-settings");

const setting = (key: string) => ({
  key,
  group: "auth",
  label: key,
  description: "",
  type: "integer",
  value: 1,
  default: 1,
  isDefault: true,
  updatedAt: null,
  updatedBy: null,
});

function harness() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const invalidate = vi.spyOn(client, "invalidateQueries");
  const wrapper = ({ children }: { children: ReactNode }) =>
    createElement(QueryClientProvider, { client }, children);
  return { invalidate, wrapper };
}

function invalidatedSettings(invalidate: ReturnType<typeof harness>["invalidate"]): boolean {
  return invalidate.mock.calls.some(
    ([filters]) => JSON.stringify(filters?.queryKey) === JSON.stringify(HUB_SETTINGS_KEY),
  );
}

describe("hub settings api", () => {
  beforeEach(() => {
    authedJson.mockReset();
  });

  it("encodes the key in the item path", () => {
    expect(hubSettingPath("auth.session/ttl")).toBe("/api/admin/hub-settings/auth.session%2Fttl");
  });

  it("fetchHubSettings GETs the collection and unwraps settings", async () => {
    authedJson.mockResolvedValue({ settings: [setting("a.b"), setting("c.d")] });
    const rows = await fetchHubSettings();
    expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings");
    expect(rows.map((r) => r.key)).toEqual(["a.b", "c.d"]);
  });

  it("updateHubSetting PUTs { value } to the encoded key path", async () => {
    authedJson.mockResolvedValue(setting("a.b"));
    await updateHubSetting("a.b", null);
    expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/a.b", {
      method: "PUT",
      body: JSON.stringify({ value: null }),
    });
  });

  it("resetHubSetting DELETEs the key path", async () => {
    authedJson.mockResolvedValue(setting("a.b"));
    await resetHubSetting("a.b");
    expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/a.b", { method: "DELETE" });
  });

  it("useHubSettings returns the unwrapped list", async () => {
    authedJson.mockResolvedValue({ settings: [setting("a.b")] });
    const { wrapper } = harness();
    const { result } = renderHook(() => useHubSettings(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data).toHaveLength(1);
  });

  it("useUpdateHubSetting sends the PUT and refreshes the list", async () => {
    authedJson.mockResolvedValue(setting("a.b"));
    const { invalidate, wrapper } = harness();
    const { result } = renderHook(() => useUpdateHubSetting(), { wrapper });
    await result.current.mutateAsync({ key: "a.b", value: 5 });
    expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/a.b", {
      method: "PUT",
      body: JSON.stringify({ value: 5 }),
    });
    await waitFor(() => expect(invalidatedSettings(invalidate)).toBe(true));
  });

  it("useResetHubSetting sends the DELETE and refreshes the list", async () => {
    authedJson.mockResolvedValue(setting("a.b"));
    const { invalidate, wrapper } = harness();
    const { result } = renderHook(() => useResetHubSetting(), { wrapper });
    await result.current.mutateAsync("a.b");
    expect(authedJson).toHaveBeenCalledWith("/api/admin/hub-settings/a.b", { method: "DELETE" });
    await waitFor(() => expect(invalidatedSettings(invalidate)).toBe(true));
  });

  it("does not refresh the list when the PUT fails", async () => {
    authedJson.mockRejectedValue(new Error("422"));
    const { invalidate, wrapper } = harness();
    const { result } = renderHook(() => useUpdateHubSetting(), { wrapper });
    await expect(result.current.mutateAsync({ key: "a.b", value: 5 })).rejects.toThrow("422");
    expect(invalidatedSettings(invalidate)).toBe(false);
  });
});
