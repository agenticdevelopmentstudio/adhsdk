// @vitest-environment jsdom
// SiteFilesPane: the Files topic. The table's rows (name over path, size, a thumbnail for an
// image), the empty state, Copy reference and Open on the selected file, Upload… held on a site
// that is not active, a refused file never uploaded, an accepted one uploaded with a progress row
// (by the chooser or a drop), a `.md` sent as text/markdown, a server refusal as a sentence on its
// row, Cancel upload, and Delete only after the confirm. Ported from the SiteFilesSection cases the
// pane replaced. Since adh-sites-storage phase 7 (cases 7.1.6, 7.2.6) a thumbnail and Open read the
// bytes from the public route on an active public site, else as a blob URL fetched with the bearer;
// no file carries a storage URL. Open Site opens the site's public address in a new tab (case 1.4.6)
// and is held while the address is not known (1.4.11). The data hooks and the bytes' fetch are mocked.
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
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
    site: { current: null as AdhManagedSite | null },
    files: { current: [] as AdhSiteFile[] },
    fetchContent: vi.fn(async (_target: unknown, fileId: string) => new Blob([fileId], { type: "image/png" })),
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    fetchSiteFileContent: hooks.fetchContent,
    useManagedSite: () => ({
      data: hooks.site.current ?? undefined,
      isError: false,
      error: null,
      isPending: hooks.site.current === null,
      refetch: vi.fn(),
    }),
    useManagedSiteFiles: () => ({
      data: hooks.files.current,
      isPending: false,
      isError: false,
      error: null,
      refetch: vi.fn(),
    }),
  };
});

import { SiteFilesPane } from "../SiteFilesPane";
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
  },
  {
    id: "f2",
    path: "/files/narratives-brief.pdf",
    contentType: "application/pdf",
    sizeBytes: 412 * 1024,
    status: "ready",
    updatedAt: null,
  },
];

function renderPane(siteHandle: string | undefined = "mikefullerton") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle,
    workspaceSlug: "mikefullerton",
    navigate: vi.fn(),
    now: Date.parse("2026-12-01T12:00:00Z"),
  };
  return render(
    <SitesScopeContext.Provider value={value}>
      <SiteFilesPane slug="narratives-run" />
    </SitesScopeContext.Provider>,
  );
}

function choose(...files: File[]) {
  fireEvent.change(screen.getByLabelText("Choose files"), { target: { files } });
}

const button = (name: string) => screen.getByRole("button", { name }) as HTMLButtonElement;
const select = (name: string) => fireEvent.click(screen.getByRole("checkbox", { name: `Select ${name}` }));

/** The variables of the n-th upload call. */
function uploadVars(n = 0) {
  return hooks.mutations.uploadFile.mutateAsync.mock.calls[n]![0] as {
    slug: string;
    file: File;
    contentType: string | undefined;
    signal: AbortSignal;
    onProgress: (loaded: number, total: number) => void;
  };
}

const writeText = vi.fn(async () => undefined);

/** The public content address of a file of the active public site. */
const PUBLIC = (id: string) => `/api/public/sites/mikefullerton/narratives-run/files/${id}/content`;

const createObjectURL = URL.createObjectURL;
const revokeObjectURL = URL.revokeObjectURL;
let blobCount = 0;

beforeEach(() => {
  hooks.site.current = managed();
  hooks.files.current = FILES;
  for (const m of Object.values(hooks.mutations)) {
    m.mutate.mockReset();
    m.mutateAsync.mockReset();
    m.reset.mockReset();
    m.isPending = false;
    m.error = null;
  }
  writeText.mockClear();
  Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
  hooks.fetchContent.mockClear();
  blobCount = 0;
  URL.createObjectURL = vi.fn(() => `blob:hub/${++blobCount}`);
  URL.revokeObjectURL = vi.fn();
});
afterEach(() => {
  cleanup();
  URL.createObjectURL = createObjectURL;
  URL.revokeObjectURL = revokeObjectURL;
  vi.restoreAllMocks();
});

describe("SiteFilesPane", () => {
  it("3.5 names neither the command line nor MCP", async () => {
    const { container } = renderPane();
    expect(await screen.findByText("run-diagram.png")).toBeTruthy();
    const text = container.textContent ?? "";
    expect(text).not.toContain("adh ");
    expect(text).not.toContain("CLI");
    expect(text).not.toContain("MCP");
  });

  it("titles the topic and lists each file with its name over its path, its size, and a thumbnail for an image", async () => {
    const { container } = renderPane();
    expect(screen.getByRole("heading", { name: "Files (Narratives run)" })).toBeTruthy();
    expect(screen.getByText("run-diagram.png")).toBeTruthy();
    expect(screen.getByText("/files/run-diagram.png")).toBeTruthy();
    expect(screen.getByText("narratives-brief.pdf")).toBeTruthy();
    expect(screen.getByText("/files/narratives-brief.pdf")).toBeTruthy();
    expect(screen.getByText(/2 files/)).toBeTruthy();
    expect(screen.getByText(/Drop files anywhere on this pane to upload them/)).toBeTruthy();
    // An ecosystem site: the image's bytes are fetched with the bearer, once, and shown as a blob URL.
    await waitFor(() => expect(container.querySelectorAll("img")).toHaveLength(1));
    expect(container.querySelector("img")!.getAttribute("src")).toBe("blob:hub/1");
    expect(hooks.fetchContent).toHaveBeenCalledTimes(1);
    expect(hooks.fetchContent.mock.calls[0]!.slice(0, 2)).toEqual([
      { kind: "manager", ecosystemId: "eco-1", slug: "narratives-run" },
      "f1",
    ]);
  });

  it("draws an active public site's thumbnail from the public route, fetching nothing (7.2.6)", () => {
    hooks.site.current = managed({ visibility: "public" });
    const { container } = renderPane();
    const images = container.querySelectorAll("img");
    expect(images).toHaveLength(1);
    expect(images[0]!.getAttribute("src")).toBe(PUBLIC("f1"));
    expect(hooks.fetchContent).not.toHaveBeenCalled();
  });

  it("revokes a thumbnail's blob URL when the pane goes", async () => {
    const { container, unmount } = renderPane();
    await waitFor(() => expect(container.querySelector("img")).toBeTruthy());
    unmount();
    expect(URL.revokeObjectURL).toHaveBeenCalledWith("blob:hub/1");
  });

  it("says so when there are no files", () => {
    hooks.files.current = [];
    renderPane();
    expect(screen.getByText("No files yet")).toBeTruthy();
    expect(button("Upload…").disabled).toBe(false);
  });

  it("holds Copy reference, Open and Delete… until a file is selected", () => {
    renderPane();
    expect(button("Copy reference").disabled).toBe(true);
    expect(button("Open").disabled).toBe(true);
    expect(button("Delete…").disabled).toBe(true);
    select("run-diagram.png");
    expect(button("Copy reference").disabled).toBe(false);
    expect(button("Open").disabled).toBe(false);
    expect(button("Delete…").disabled).toBe(false);
  });

  it("copies the selected file's path as its reference", async () => {
    renderPane();
    select("run-diagram.png");
    fireEvent.click(button("Copy reference"));
    await waitFor(() => expect(writeText).toHaveBeenCalledWith("/files/run-diagram.png"));
  });

  /** Records each `<a download>` click as "<download> <href>", without navigating. */
  function spyDownloads(): string[] {
    const clicked: string[] = [];
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(function (this: HTMLAnchorElement) {
      clicked.push(`${this.download} ${this.getAttribute("href")}`);
    });
    return clicked;
  }

  it("opens an active public site's inline-safe file at its public address in a new tab (7.2.6)", () => {
    hooks.site.current = managed({ visibility: "public" });
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane();
    select("run-diagram.png");
    fireEvent.click(button("Open"));
    expect(open).toHaveBeenCalledWith(PUBLIC("f1"), "_blank", "noopener");
    expect(hooks.fetchContent).not.toHaveBeenCalled();
  });

  it("downloads an active public site's file that is not inline-safe, opening no tab", () => {
    hooks.site.current = managed({ visibility: "public" });
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    const downloads = spyDownloads();
    renderPane();
    select("narratives-brief.pdf");
    fireEvent.click(button("Open"));
    expect(open).not.toHaveBeenCalled();
    expect(downloads).toEqual([`narratives-brief.pdf ${PUBLIC("f2")}`]);
    expect(hooks.fetchContent).not.toHaveBeenCalled();
  });

  it("opens any other site's inline-safe file in a tab opened on the click, then sent to its blob URL", async () => {
    const tab = { opener: {} as unknown, closed: false, location: { href: "" }, close: vi.fn() };
    const open = vi.spyOn(window, "open").mockReturnValue(tab as unknown as Window);
    renderPane();
    await waitFor(() => expect(hooks.fetchContent).toHaveBeenCalledTimes(1)); // the thumbnail
    select("run-diagram.png");
    fireEvent.click(button("Open"));
    expect(open).toHaveBeenCalledWith("", "_blank");
    expect(tab.opener).toBeNull();
    // The thumbnail's blob is shared, so Open fetches nothing more.
    await waitFor(() => expect(tab.location.href).toBe("blob:hub/1"));
    expect(hooks.fetchContent).toHaveBeenCalledTimes(1);
  });

  it("downloads any other site's file that is not inline-safe once its blob loads, opening no blank tab", async () => {
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    const downloads = spyDownloads();
    renderPane();
    await waitFor(() => expect(hooks.fetchContent).toHaveBeenCalledTimes(1)); // the thumbnail
    select("narratives-brief.pdf");
    fireEvent.click(button("Open"));
    await waitFor(() => expect(downloads).toEqual(["narratives-brief.pdf blob:hub/2"]));
    expect(open).not.toHaveBeenCalled();
    expect(hooks.fetchContent.mock.calls[1]![1]).toBe("f2");
  });

  it("holds Upload… and the chooser on a site that is not active, and says why", () => {
    hooks.site.current = managed({ state: "inactive" });
    renderPane();
    expect(button("Upload…").disabled).toBe(true);
    expect((screen.getByLabelText("Choose files") as HTMLInputElement).disabled).toBe(true);
    expect(screen.getByText(/Activate the site to add files/)).toBeTruthy();
    expect(screen.queryByText(/Drop files anywhere/)).toBeNull();
  });

  it("ignores a drop on a site that is not active", () => {
    hooks.site.current = managed({ state: "inactive" });
    const { container } = renderPane();
    const png = new File(["png"], "mark.png", { type: "image/png" });
    fireEvent.drop(container.firstElementChild!, { dataTransfer: { files: [png] } });
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
    expect(screen.queryByText("mark.png")).toBeNull();
  });

  it("never uploads a refused file, says why on its row, and Dismiss drops the row", () => {
    renderPane();
    choose(new File(["zip"], "app.zip", { type: "application/zip" }));
    expect(screen.getByText("app.zip isn't an image, PDF or text file.")).toBeTruthy();
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
    select("app.zip");
    fireEvent.click(button("Dismiss"));
    expect(screen.queryByText("app.zip isn't an image, PDF or text file.")).toBeNull();
  });

  it("uploads an accepted file with a progress row that tracks the upload", () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderPane();
    const png = new File(["png"], "mark.png", { type: "image/png" });
    choose(png, new File(["zip"], "app.zip", { type: "application/zip" }));
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1);
    const vars = uploadVars();
    expect(vars.slug).toBe("narratives-run");
    expect(vars.file).toBe(png);
    expect(vars.contentType).toBe("image/png");
    const bar = screen.getByRole("progressbar", { name: "Uploading mark.png" });
    expect(screen.getByText("Uploading…")).toBeTruthy();
    act(() => vars.onProgress(50, 100));
    expect(bar.getAttribute("aria-valuenow")).toBe("50");
  });

  it("uploads a file dropped on the pane", () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    const { container } = renderPane();
    const png = new File(["png"], "mark.png", { type: "image/png" });
    fireEvent.drop(container.firstElementChild!, { dataTransfer: { files: [png] } });
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1);
    expect(uploadVars().file).toBe(png);
  });

  // A file accepted by its extension is sent under that extension's type.
  it("sends a .md the browser gave no type as text/markdown", () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderPane();
    const md = new File(["# Notes"], "notes.md", { type: "" });
    choose(md);
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1);
    expect(uploadVars().file).toBe(md);
    expect(uploadVars().contentType).toBe("text/markdown");
  });

  it("drops the progress row when the upload lands", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockResolvedValue({});
    renderPane();
    choose(new File(["png"], "mark.png", { type: "image/png" }));
    await waitFor(() => expect(screen.queryByRole("progressbar", { name: "Uploading mark.png" })).toBeNull());
  });

  it("shows a server refusal as a sentence on its row", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockRejectedValue(
      Object.assign(new Error("quota"), { code: "quota_exceeded" }),
    );
    renderPane();
    choose(new File(["png"], "mark.png", { type: "image/png" }));
    expect(await screen.findByText("mark.png would put this site over its storage limit.")).toBeTruthy();
    expect(screen.getByText("Failed")).toBeTruthy();
    select("mark.png");
    fireEvent.click(button("Dismiss"));
    expect(screen.queryByText("mark.png would put this site over its storage limit.")).toBeNull();
  });

  it("Cancel upload aborts an upload in flight, and the row goes", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(
      ({ signal }: { signal: AbortSignal }) =>
        new Promise((_, reject) => {
          signal.addEventListener("abort", () => reject(Object.assign(new Error("aborted"), { name: "AbortError" })));
        }),
    );
    renderPane();
    choose(new File(["png"], "mark.png", { type: "image/png" }));
    select("mark.png");
    fireEvent.click(button("Cancel upload"));
    expect(uploadVars().signal.aborted).toBe(true);
    await waitFor(() => expect(screen.queryByText("mark.png")).toBeNull());
  });

  it("deletes a file only after the confirm", () => {
    renderPane();
    select("run-diagram.png");
    fireEvent.click(button("Delete…"));
    expect(hooks.mutations.deleteFile.mutate).not.toHaveBeenCalled();
    const dialog = screen.getByRole("dialog");
    expect(within(dialog).getByText("Delete run-diagram.png?")).toBeTruthy();
    fireEvent.click(within(dialog).getByRole("button", { name: "Delete" }));
    expect(hooks.mutations.deleteFile.mutate).toHaveBeenCalledWith(
      { slug: "narratives-run", fileId: "f1" },
      expect.anything(),
    );
  });

  it("cancelling the confirm deletes nothing", () => {
    renderPane();
    select("run-diagram.png");
    fireEvent.click(button("Delete…"));
    fireEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Cancel" }));
    expect(hooks.mutations.deleteFile.mutate).not.toHaveBeenCalled();
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  it("keeps a failed delete's message in the confirm", () => {
    hooks.mutations.deleteFile.error = new Error("File is in use");
    renderPane();
    select("run-diagram.png");
    fireEvent.click(button("Delete…"));
    expect(within(screen.getByRole("dialog")).getByText("File is in use")).toBeTruthy();
  });

  it("1.4.6 1.4.13 has an Open Site button that opens the site's address in a new tab", () => {
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane();
    const openSite = button("Open Site");
    expect(openSite.disabled).toBe(false);
    fireEvent.click(openSite);
    expect(open).toHaveBeenCalledWith(
      `${window.location.origin}/mikefullerton/sites/narratives-run`,
      "_blank",
      "noopener",
    );
    open.mockRestore();
  });

  it("1.4.6 1.4.13 keeps Open Site enabled with no row selected (it is the site's, not a file's)", () => {
    renderPane();
    expect(button("Open Site").disabled).toBe(false);
  });

  it("1.4.11 1.4.14 holds Open Site while the site's address is not known, and opens nothing", () => {
    hooks.site.current = managed({ address: null });
    const open = vi.spyOn(window, "open").mockReturnValue(null);
    renderPane(undefined);
    const openSite = button("Open Site");
    expect(openSite.disabled).toBe(true);
    fireEvent.click(openSite);
    expect(open).not.toHaveBeenCalled();
    open.mockRestore();
  });
});
