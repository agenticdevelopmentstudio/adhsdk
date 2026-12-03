import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

// The auth-aware fetchers are the seam every data module goes through, so mock those rather
// than global fetch — that is what the module actually depends on.
const authedJson = vi.fn();
vi.mock("../http", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../http")>()),
  authedJson,
}));

import { configureData } from "../config";

const { workspacePrefsApi, readCachedWorkspace, writeCachedWorkspace } = await import(
  "../workspace-prefs"
);

const base64url = (json: string) =>
  btoa(json).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
/** Sign in as the user with token subject `sub` (the access token `readTokenSubject()` reads). */
const signInAs = (sub: string) =>
  localStorage.setItem(
    "auth_tokens",
    JSON.stringify({ accessToken: `x.${base64url(JSON.stringify({ sub }))}.y` }),
  );

beforeEach(() => {
  localStorage.clear();
  signInAs("user-a");
  authedJson.mockReset();
  authedJson.mockResolvedValue({});
});
afterEach(() => {
  vi.restoreAllMocks();
});

describe("workspacePrefsApi", () => {
  it("get() reads the workspace_prefs include of /v1/account and unwraps { prefs }", async () => {
    authedJson.mockResolvedValue({ object: "account", workspace_prefs: { prefs: { slug: "acme" } } });
    await expect(workspacePrefsApi.get()).resolves.toEqual({ slug: "acme" });
    expect(authedJson).toHaveBeenCalledWith("/api/v1/account?include%5B%5D=workspace_prefs");
  });

  it("get() returns {} for a user who has never chosen (never a 404 to handle)", async () => {
    authedJson.mockResolvedValue({ workspace_prefs: { prefs: {} } });
    await expect(workspacePrefsApi.get()).resolves.toEqual({});
  });

  it("get() returns {} when the account answers without the include", async () => {
    authedJson.mockResolvedValue({ object: "account" });
    await expect(workspacePrefsApi.get()).resolves.toEqual({});
  });

  it("put() POSTs the whole shape under workspace_prefs", async () => {
    await workspacePrefsApi.put({ slug: "globex" });
    expect(authedJson).toHaveBeenCalledWith("/api/v1/account", {
      method: "POST",
      body: JSON.stringify({ workspace_prefs: { slug: "globex" } }),
    });
  });
});

describe("the localStorage mirror", () => {
  it("round-trips the slug", () => {
    expect(readCachedWorkspace()).toBeNull();
    writeCachedWorkspace("acme");
    expect(readCachedWorkspace()).toBe("acme");
  });

  it("resource-data-106 answers only the user it was written for", () => {
    writeCachedWorkspace("acme");
    signInAs("user-b");
    expect(readCachedWorkspace()).toBeNull();
    signInAs("user-a");
    expect(readCachedWorkspace()).toBe("acme");
  });

  it("resource-data-107 answers null when nobody is signed in, and writes nothing then", () => {
    writeCachedWorkspace("acme");
    localStorage.removeItem("auth_tokens");
    expect(readCachedWorkspace()).toBeNull();
    writeCachedWorkspace("globex");
    signInAs("user-a");
    expect(readCachedWorkspace()).toBe("acme");
  });

  it("resource-data-108 reads the old bare-slug format as an unknown owner: null", () => {
    localStorage.setItem("adh:home:workspace", "acme");
    expect(readCachedWorkspace()).toBeNull();
    writeCachedWorkspace("acme");
    expect(readCachedWorkspace()).toBe("acme");
  });

  it("survives a storage failure rather than throwing (private mode / quota)", () => {
    // The workspace-root vitest.setup.ts replaces window.localStorage with a plain-object
    // in-memory shim (Node 24's experimental built-in localStorage otherwise leaves jsdom's
    // version with missing methods), so its getItem/setItem are the shim's OWN properties,
    // never inherited from Storage.prototype. Spying on Storage.prototype has no effect on
    // this object — the throw has to be injected on the shim instance itself.
    const boom = vi.spyOn(window.localStorage, "getItem").mockImplementation(() => {
      throw new Error("SecurityError");
    });
    expect(readCachedWorkspace()).toBeNull();
    boom.mockRestore();

    const boom2 = vi.spyOn(window.localStorage, "setItem").mockImplementation(() => {
      throw new Error("QuotaExceededError");
    });
    expect(() => writeCachedWorkspace("acme")).not.toThrow();
    boom2.mockRestore();
  });
});

describe("the row's identity in the shared item cache", () => {
  it("resource-data-102 is cache key 'workspace-prefs', id 'me', the key every reader and writer builds", async () => {
    const { WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID } = await import("../workspace-prefs");
    const { resourceItemQueryKey } = await import("../use-resource-item");
    expect(WORKSPACE_PREFS_CACHE_KEY).toBe("workspace-prefs");
    expect(WORKSPACE_PREFS_ID).toBe("me");
    expect(resourceItemQueryKey("t1", WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID)).toEqual([
      "resource-item",
      "t1",
      "workspace-prefs",
      "me",
    ]);
  });

  it("resource-data-103 loads through workspacePrefsApi.get()", async () => {
    const { loadWorkspacePrefs } = await import("../workspace-prefs");
    authedJson.mockResolvedValue({ workspace_prefs: { prefs: { slug: "acme" } } });
    await expect(loadWorkspacePrefs()).resolves.toEqual({ slug: "acme" });
    expect(authedJson).toHaveBeenCalledWith("/api/v1/account?include%5B%5D=workspace_prefs");
  });

  it("is what the package index exports, so /home's route and the header read one entry", async () => {
    const index = await import("../index");
    const prefs = await import("../workspace-prefs");
    expect(index.WORKSPACE_PREFS_CACHE_KEY).toBe(prefs.WORKSPACE_PREFS_CACHE_KEY);
    expect(index.WORKSPACE_PREFS_ID).toBe(prefs.WORKSPACE_PREFS_ID);
    expect(index.loadWorkspacePrefs).toBe(prefs.loadWorkspacePrefs);
  });
});

// Conformance vectors for resource-data (cookbook/data/services/resource-data).
describe("workspace-prefs conformance", () => {
  it("resource-data-072 caches the workspace under '<prefix>:home:workspace'", () => {
    configureData({ storageKeyPrefix: "x" });
    try {
      writeCachedWorkspace("acme");
      expect(JSON.parse(localStorage.getItem("x:home:workspace")!)).toEqual({
        slug: "acme",
        sub: "user-a",
      });
    } finally {
      configureData({ storageKeyPrefix: "adh" });
    }
  });

  it("resource-data-073 reading the cached workspace with no window is null", () => {
    writeCachedWorkspace("acme");
    vi.stubGlobal("window", undefined);
    try {
      expect(readCachedWorkspace()).toBeNull();
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it("resource-data-074 caching the workspace swallows a storage failure", () => {
    vi.spyOn(window.localStorage, "setItem").mockImplementation(() => {
      throw new Error("QuotaExceededError");
    });
    expect(() => writeCachedWorkspace("acme")).not.toThrow();
  });

  it("resource-data-075 get() resolves {} when the account carries no workspace prefs", async () => {
    authedJson.mockResolvedValue({ object: "account" });
    await expect(workspacePrefsApi.get()).resolves.toEqual({});
  });

  it("resource-data-076 get() resolves the stored prefs", async () => {
    authedJson.mockResolvedValue({ workspace_prefs: { prefs: { slug: "acme" } } });
    await expect(workspacePrefsApi.get()).resolves.toEqual({ slug: "acme" });
  });

  it("resource-data-077 put() POSTs the full prefs under workspace_prefs on /api/v1/account", async () => {
    await workspacePrefsApi.put({ slug: "acme" });
    expect(authedJson).toHaveBeenCalledWith("/api/v1/account", {
      method: "POST",
      body: JSON.stringify({ workspace_prefs: { slug: "acme" } }),
    });
  });
});
