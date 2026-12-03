// @vitest-environment jsdom
// SiteFilesSection: the table rows, the reference Copy writes, the disabled dropzone on an inactive
// site, a refused file never uploaded, an accepted one uploaded, a server refusal in a sentence,
// and delete only after the confirm. The data hooks are mocked.
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite, AdhSiteFile } from "@adh-sdk/data/adh-sites";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    mutateAsync: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
  });
  return {
    mutations: { uploadFile: mutation(), deleteFile: mutation() },
    files: [] as AdhSiteFile[],
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    useManagedSiteFiles: () => ({ data: hooks.files, isPending: false, isError: false, error: null }),
  };
});

import { SiteFilesSection } from "../SiteFilesSection";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

function managed(over: Partial<AdhManagedSite> = {}): AdhManagedSite {
  return {
    id: "s1",
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: { ecosystem: "mikefullerton", site: "narratives-run", path: "/mikefullerton/sites/narratives-run" },
    slug: "narratives-run",
    title: "Narratives run",
    description: "",
    templateKey: "run-monitor",
    themeKey: "fishlamp",
    colorMode: "dark",
    visibility: "ecosystem",
    state: "active",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
    ...over,
  };
}

const FILES: AdhSiteFile[] = [
  {
    id: "f1",
    path: "/files/run-diagram.png",
    contentType: "image/png",
    sizeBytes: 184 * 1024,
    status: "ready",
    updatedAt: null,
    url: "https://storage.example/run-diagram.png",
  },
  {
    id: "f2",
    path: "/files/narratives-brief.pdf",
    contentType: "application/pdf",
    sizeBytes: 412 * 1024,
    status: "ready",
    updatedAt: null,
    url: "https://storage.example/narratives-brief.pdf",
  },
];

function renderSection(site = managed()) {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate: vi.fn(),
    now: Date.parse("2026-12-01T12:00:00Z"),
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteFilesSection site={site} />
    </SitesScopeContext.Provider>,
  );
}

function choose(...files: File[]) {
  fireEvent.change(screen.getByLabelText("Choose files"), { target: { files } });
}

const writeText = vi.fn(async () => undefined);

beforeEach(() => {
  hooks.files = FILES;
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.mutateAsync.mockReset();
    m.reset.mockReset();
    m.error = null;
  }
  writeText.mockClear();
  Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
});
afterEach(cleanup);

describe("SiteFilesSection", () => {
  it("lists each file with its name over its path, its size, and a thumbnail for an image", () => {
    const { container } = renderSection();
    expect(screen.getByText("run-diagram.png")).toBeTruthy();
    expect(screen.getByText("/files/run-diagram.png")).toBeTruthy();
    expect(screen.getByText("narratives-brief.pdf")).toBeTruthy();
    expect(screen.getByText("/files/narratives-brief.pdf")).toBeTruthy();
    expect(screen.getByText(/2 files ·/)).toBeTruthy();
    const images = container.querySelectorAll("img");
    expect(images).toHaveLength(1);
    expect(images[0]!.getAttribute("src")).toBe("https://storage.example/run-diagram.png");
  });

  it("says so when there are no files", () => {
    hooks.files = [];
    renderSection();
    expect(screen.getByText("No files yet.")).toBeTruthy();
  });

  it("copies the file's path as its reference", async () => {
    renderSection();
    fireEvent.click(screen.getByRole("button", { name: "Copy reference /files/run-diagram.png" }));
    await waitFor(() => expect(writeText).toHaveBeenCalledWith("/files/run-diagram.png"));
  });

  it("disables the dropzone on a site that is not active", () => {
    renderSection(managed({ state: "inactive" }));
    expect(screen.getByText("Activate the site to add files")).toBeTruthy();
    expect((screen.getByLabelText("Choose files") as HTMLInputElement).disabled).toBe(true);
    expect(screen.queryByText(/Drop files here/)).toBeNull();
  });

  it("never uploads a refused file, and says why", () => {
    renderSection();
    choose(new File(["zip"], "app.zip", { type: "application/zip" }));
    expect(screen.getByText("app.zip isn't an image, PDF or text file.")).toBeTruthy();
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
  });

  it("uploads an accepted file with a progress row", () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderSection();
    const png = new File(["png"], "mark.png", { type: "image/png" });
    choose(png, new File(["zip"], "app.zip", { type: "application/zip" }));
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1);
    const vars = hooks.mutations.uploadFile.mutateAsync.mock.calls[0]![0];
    expect(vars.slug).toBe("narratives-run");
    expect(vars.file).toBe(png);
    expect(vars.contentType).toBe("image/png");
    expect(screen.getByRole("progressbar", { name: "Uploading mark.png" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Cancel mark.png" })).toBeTruthy();
  });

  // Review fix f4: a file accepted by its extension is sent under that extension's type.
  it("sends a .md the browser gave no type as text/markdown", () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderSection();
    const md = new File(["# Notes"], "notes.md", { type: "" });
    choose(md);
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1);
    const vars = hooks.mutations.uploadFile.mutateAsync.mock.calls[0]![0];
    expect(vars.file).toBe(md);
    expect(vars.contentType).toBe("text/markdown");
  });

  it("shows a server refusal as a sentence on its row", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockRejectedValue(
      Object.assign(new Error("quota"), { code: "quota_exceeded" }),
    );
    renderSection();
    choose(new File(["png"], "mark.png", { type: "image/png" }));
    expect(await screen.findByText("mark.png would put this site over its storage limit.")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Dismiss mark.png" }));
    expect(screen.queryByText("mark.png would put this site over its storage limit.")).toBeNull();
  });

  it("deletes a file only after the confirm", () => {
    renderSection();
    fireEvent.click(screen.getByRole("button", { name: "Delete run-diagram.png" }));
    expect(hooks.mutations.deleteFile.mutate).not.toHaveBeenCalled();
    const dialog = screen.getByRole("dialog");
    fireEvent.click(within(dialog).getByRole("button", { name: "Delete" }));
    expect(hooks.mutations.deleteFile.mutate).toHaveBeenCalledWith(
      { slug: "narratives-run", fileId: "f1" },
      expect.anything(),
    );
  });
});
