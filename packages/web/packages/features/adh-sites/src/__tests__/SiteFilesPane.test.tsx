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
//
// adh-sites-ux-fixes phase 4: a file is listed under its name exactly (4.1.11); the `Shown in`
// column and each row's `Edit…` (4.3); the Edit dialog, the shared CheckboxListDialog, with a row per
// File list, File link and Image, Save writing the layout and Cancel changing nothing (4.4); and an
// upload asking the same question before anything is sent (4.5). Since then an upload goes through
// the dialog: the tests that only care about the upload confirm it with nothing checked.
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite, AdhSiteFile } from "@adh-sdk/data/adh-sites";
import type { SiteDocument } from "@adh-sdk/site-renderer";

const hooks = vi.hoisted(() => {
  const mutation = () => ({
    mutate: vi.fn(),
    mutateAsync: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
  });
  return {
    mutations: { uploadFile: mutation(), deleteFile: mutation(), update: mutation() },
    site: { current: null as AdhManagedSite | null },
    files: { current: [] as AdhSiteFile[] },
    fetchContent: vi.fn(async (_target: unknown, fileId: string) => new Blob([fileId], { type: "image/png" })),
    validate: vi.fn(async (_eco: string, _doc: unknown) => ({ valid: true }) as { valid: boolean; errors?: { pointer: string; code: string; message: string }[] }),
  };
});

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => hooks.mutations,
    fetchSiteFileContent: hooks.fetchContent,
    validateManagedSiteDocument: hooks.validate,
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

/** A page with nothing on it that can show a file. */
const PLAIN_PAGE: SiteDocument = {
  schemaVersion: 1,
  root: ["heading-1"],
  elements: { "heading-1": { type: "heading", props: { text: "Narratives run" } } },
};

/**
 * A page with one of each kind that shows a file: a File list titled Downloads holding the brief,
 * a File link to the brief, and an Image of the diagram.
 */
const FILE_PAGE: SiteDocument = {
  schemaVersion: 1,
  root: ["heading-1", "file-list-1", "file-link-1", "image-1"],
  elements: {
    "heading-1": { type: "heading", props: { text: "Narratives run" } },
    "file-list-1": { type: "file-list", props: { title: "Downloads", files: ["/files/narratives-brief.pdf"] } },
    "file-link-1": { type: "file-link", props: { file: "/files/narratives-brief.pdf" } },
    "image-1": { type: "image", props: { src: "/files/run-diagram.png", alt: "The run" } },
  },
};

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
    document: PLAIN_PAGE,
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

function renderPane(siteHandle: string | null = "mikefullerton") {
  return render(paneTree(siteHandle));
}

/** The pane in its scope, for `render` and `rerender`. */
function paneTree(siteHandle: string | null = "mikefullerton") {
  const value: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: siteHandle ?? undefined,
    workspaceSlug: "mikefullerton",
    navigate: vi.fn(),
    now: Date.parse("2026-12-01T12:00:00Z"),
  };
  return (
    <SitesScopeContext.Provider value={value}>
      <SiteFilesPane slug="narratives-run" />
    </SitesScopeContext.Provider>
  );
}

function choose(...files: File[]) {
  fireEvent.change(screen.getByLabelText("Choose files"), { target: { files } });
}

const button = (name: string) => screen.getByRole("button", { name }) as HTMLButtonElement;
/** The open Edit dialog. */
const dialog = () => screen.getByRole("dialog");
/** A checkbox row of the open dialog, by the element's name. */
const box = (name: string) => within(dialog()).getByRole("checkbox", { name });
/** The dialog's rows' names, in order. */
const boxNames = () =>
  within(dialog())
    .queryAllByRole("checkbox")
    .map((el) => {
      const id = el.getAttribute("aria-labelledby");
      return id ? (document.getElementById(id)?.textContent ?? "") : "";
    });
/** Confirm the open dialog with its named button (Save or Upload). */
const confirmDialog = (name: string) => fireEvent.click(within(dialog()).getByRole("button", { name }));
/** A file row's Edit… button. */
const edit = (name: string) => fireEvent.click(screen.getByRole("button", { name: `Edit… ${name}` }));
/** The table row of a file, by its name. */
const fileRow = (name: string) => screen.getByText(name, { selector: "span" }).closest('[role="row"]') as HTMLElement;
/** The layout the n-th update sent. */
const savedLayout = (n = 0) =>
  (hooks.mutations.update.mutateAsync.mock.calls[n]![0] as { slug: string; patch: { document: SiteDocument } }).patch
    .document;
/** Choose files, then confirm the upload dialog with nothing changed. */
function chooseAndUpload(...files: File[]) {
  choose(...files);
  confirmDialog("Upload");
}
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
  hooks.mutations.update.mutateAsync.mockResolvedValue({});
  hooks.validate.mockReset();
  hooks.validate.mockResolvedValue({ valid: true });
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

  it("uploads an accepted file with a progress row that tracks the upload", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderPane();
    const png = new File(["png"], "mark.png", { type: "image/png" });
    chooseAndUpload(png, new File(["zip"], "app.zip", { type: "application/zip" }));
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    const vars = uploadVars();
    expect(vars.slug).toBe("narratives-run");
    expect(vars.file).toBe(png);
    expect(vars.contentType).toBe("image/png");
    const bar = screen.getByRole("progressbar", { name: "Uploading mark.png" });
    expect(screen.getByText("Uploading…")).toBeTruthy();
    act(() => vars.onProgress(50, 100));
    expect(bar.getAttribute("aria-valuenow")).toBe("50");
  });

  it("uploads a file dropped on the pane", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    const { container } = renderPane();
    const png = new File(["png"], "mark.png", { type: "image/png" });
    fireEvent.drop(container.firstElementChild!, { dataTransfer: { files: [png] } });
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    expect(uploadVars().file).toBe(png);
  });

  // A file accepted by its extension is sent under that extension's type.
  it("sends a .md the browser gave no type as text/markdown", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderPane();
    const md = new File(["# Notes"], "notes.md", { type: "" });
    chooseAndUpload(md);
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    expect(uploadVars().file).toBe(md);
    expect(uploadVars().contentType).toBe("text/markdown");
  });

  it("drops the progress row when the upload lands", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockResolvedValue({});
    renderPane();
    chooseAndUpload(new File(["png"], "mark.png", { type: "image/png" }));
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    await waitFor(() => expect(screen.queryByRole("progressbar", { name: "Uploading mark.png" })).toBeNull());
  });

  it("shows a server refusal as a sentence on its row", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockRejectedValue(
      Object.assign(new Error("quota"), { code: "quota_exceeded" }),
    );
    renderPane();
    chooseAndUpload(new File(["png"], "mark.png", { type: "image/png" }));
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
    chooseAndUpload(new File(["png"], "mark.png", { type: "image/png" }));
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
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
    renderPane(null);
    const openSite = button("Open Site");
    expect(openSite.disabled).toBe(true);
    fireEvent.click(openSite);
    expect(open).not.toHaveBeenCalled();
    open.mockRestore();
  });
});

/** A stored file of the site. */
function stored(id: string, name: string, contentType: string): AdhSiteFile {
  return { id, path: `/files/${name}`, contentType, sizeBytes: 1024, status: "ready", updatedAt: null };
}

/** A logo the page does not show yet, beside the two files FILE_PAGE shows. */
const LOGO = stored("f3", "logo.png", "image/png");

/** The site with this page, and the update resolving. */
function onPage(doc: SiteDocument) {
  hooks.site.current = managed({ document: doc });
}

/** One element of a saved layout. */
const savedElement = (id: string, n = 0) => savedLayout(n).elements[id]!;

/** Whether a span of the page reads exactly this text, nothing normalised. */
function hasExactText(container: HTMLElement, selector: string, text: string): boolean {
  return Array.from(container.querySelectorAll(selector)).some((el) => el.textContent === text);
}

describe("SiteFilesPane: names (4.1.11)", () => {
  // The narrow no-break space macOS puts before PM is U+202F.
  const SCREENSHOT = "Screenshot 2026-05-18 at 3.49.36 PM.png";
  const ODD = ".résumé ?#%& 🎉 notes.pdf";

  it("4.1.11 lists a macOS screenshot under its exact name, narrow no-break space included", () => {
    hooks.files.current = [stored("s1", SCREENSHOT, "image/png")];
    const { container } = renderPane();
    expect(hasExactText(container, "span", SCREENSHOT)).toBe(true);
    expect(hasExactText(container, "code", `/files/${SCREENSHOT}`)).toBe(true);
    expect(hasExactText(container, "span", SCREENSHOT.replace(" ", " "))).toBe(false);
  });

  it("4.1.11 lists a name with ?#%&, accents, emoji and a leading dot under its exact name", () => {
    hooks.files.current = [stored("s2", ODD, "application/pdf")];
    const { container } = renderPane();
    expect(hasExactText(container, "span", ODD)).toBe(true);
    expect(hasExactText(container, "code", `/files/${ODD}`)).toBe(true);
  });

  it("4.1.11 Open saves such a file under its exact name", () => {
    hooks.site.current = managed({ visibility: "public" });
    hooks.files.current = [stored("s2", ODD, "application/pdf")];
    const clicked: string[] = [];
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(function (this: HTMLAnchorElement) {
      clicked.push(this.download);
    });
    renderPane();
    select(ODD);
    fireEvent.click(button("Open"));
    expect(clicked).toEqual([ODD]);
  });

  it("4.1.11 uploads such a file under its exact name", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockReturnValue(new Promise(() => {}));
    renderPane();
    const file = new File(["png"], SCREENSHOT, { type: "image/png" });
    chooseAndUpload(file);
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    expect(uploadVars().file.name).toBe(SCREENSHOT);
  });
});

describe("SiteFilesPane: Shown in (4.3)", () => {
  it("4.3.1 has a Shown in column", () => {
    onPage(FILE_PAGE);
    renderPane();
    expect(screen.getByText("Shown in")).toBeTruthy();
  });

  it("4.3.2 names a File list that references the file", () => {
    onPage(FILE_PAGE);
    renderPane();
    expect(within(fileRow("narratives-brief.pdf")).getByText(/Downloads/)).toBeTruthy();
  });

  it("4.3.3 names a File link that references the file", () => {
    onPage(FILE_PAGE);
    renderPane();
    expect(within(fileRow("narratives-brief.pdf")).getByText(/File link/)).toBeTruthy();
  });

  it("4.3.4 names an Image that references the file", () => {
    onPage(FILE_PAGE);
    renderPane();
    expect(within(fileRow("run-diagram.png")).getByText("Image")).toBeTruthy();
  });

  it("4.3.5 names each of several elements that reference the file", () => {
    onPage({
      schemaVersion: 1,
      root: ["file-list-1", "file-list-2"],
      elements: {
        "file-list-1": { type: "file-list", props: { files: ["/files/run-diagram.png"] } },
        "file-list-2": { type: "file-list", props: { files: ["/files/run-diagram.png"] } },
      },
    });
    renderPane();
    expect(within(fileRow("run-diagram.png")).getByText("File list 1, File list 2")).toBeTruthy();
  });

  it("4.3.6 names a File list, a File link and an Image that all reference the file", () => {
    onPage({
      schemaVersion: 1,
      root: ["file-list-1", "file-link-1", "image-1"],
      elements: {
        "file-list-1": { type: "file-list", props: { title: "Downloads", files: ["/files/run-diagram.png"] } },
        "file-link-1": { type: "file-link", props: { file: "/files/run-diagram.png" } },
        "image-1": { type: "image", props: { src: "/files/run-diagram.png", alt: "Run" } },
      },
    });
    renderPane();
    expect(within(fileRow("run-diagram.png")).getByText("Downloads, File link, Image")).toBeTruthy();
  });

  it("4.3.7 reads Not shown on the page for a file no element references", () => {
    renderPane();
    expect(within(fileRow("run-diagram.png")).getByText("Not shown on the page")).toBeTruthy();
    expect(within(fileRow("narratives-brief.pdf")).getByText("Not shown on the page")).toBeTruthy();
  });

  it("4.3.8 has an Edit… button on each file row", () => {
    renderPane();
    for (const name of ["run-diagram.png", "narratives-brief.pdf"]) {
      const edit = within(fileRow(name)).getByRole("button", { name: `Edit… ${name}` });
      expect(edit.textContent).toContain("Edit…");
    }
  });

  it("4.3.9 a row's Edit… opens the Edit dialog for that row's file", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    expect(within(dialog()).getByText("Where the page shows narratives-brief.pdf")).toBeTruthy();
  });

  it("4.3.10 does not name elements that reference other files", () => {
    onPage(FILE_PAGE);
    renderPane();
    const row = fileRow("run-diagram.png");
    expect(within(row).queryByText(/Downloads/)).toBeNull();
    expect(within(row).queryByText(/File link/)).toBeNull();
    expect(within(fileRow("narratives-brief.pdf")).queryByText(/Image/)).toBeNull();
  });

  it("4.3.11 with no files, shows no rows and no error", () => {
    onPage(FILE_PAGE);
    hooks.files.current = [];
    renderPane();
    expect(screen.getByText("No files yet")).toBeTruthy();
    expect(screen.queryAllByRole("button", { name: /^Edit…/ })).toHaveLength(0);
    expect(screen.queryByRole("alert")).toBeNull();
  });
});

describe("SiteFilesPane: the Edit dialog (4.4)", () => {
  it("4.4.1 lists a File list row with a checkbox", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    expect(box("Downloads")).toBeTruthy();
  });

  it("4.4.2 checking a File list row adds the file to the list", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("Downloads"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-list-1").props.files).toEqual(["/files/narratives-brief.pdf", "/files/run-diagram.png"]);
  });

  it("4.4.3 unchecking a File list row removes the file from the list", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    fireEvent.click(box("Downloads"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-list-1").props.files).toEqual([]);
  });

  it("4.4.4 lists a File link row with a checkbox", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    expect(box("File link")).toBeTruthy();
  });

  it("4.4.5 checking a File link row makes it link this file", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("File link"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-link-1").props.file).toBe("/files/run-diagram.png");
  });

  it("4.4.6 unchecking a File link row clears its link", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    fireEvent.click(box("File link"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-link-1").props.file).toBeUndefined();
  });

  it("4.4.7 a File link row that links another file says that file will be replaced", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    expect(within(dialog()).getByText("Links narratives-brief.pdf now; checking this replaces it.")).toBeTruthy();
  });

  it("4.4.8 offers an Image row for an image file", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    expect(box("Image")).toBeTruthy();
  });

  it("4.4.9 offers no Image row for a file that is not an image", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    expect(within(dialog()).queryByRole("checkbox", { name: "Image" })).toBeNull();
    expect(boxNames()).toEqual(["Downloads", "File link"]);
  });

  it("4.4.10 checking an Image row makes it show this file", async () => {
    onPage(FILE_PAGE);
    hooks.files.current = [...FILES, LOGO];
    renderPane();
    edit("logo.png");
    fireEvent.click(box("Image"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("image-1").props.src).toBe("/files/logo.png");
  });

  it("4.4.11 unchecking an Image row clears it", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("Image"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("image-1").props.src).toBeUndefined();
  });

  it("4.4.12 an Image row that shows another file says that file will be replaced", () => {
    onPage(FILE_PAGE);
    hooks.files.current = [...FILES, LOGO];
    renderPane();
    edit("logo.png");
    expect(within(dialog()).getByText("Shows run-diagram.png now; checking this replaces it.")).toBeTruthy();
  });

  it("4.4.13 the boxes open checked for the elements that already show the file", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    expect(box("Downloads")).toHaveAttribute("aria-checked", "true");
    expect(box("File link")).toHaveAttribute("aria-checked", "true");
  });

  it("4.4.14 the boxes open unchecked for the elements that do not show the file", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    expect(box("Downloads")).toHaveAttribute("aria-checked", "false");
    expect(box("File link")).toHaveAttribute("aria-checked", "false");
    expect(box("Image")).toHaveAttribute("aria-checked", "true");
  });

  it("4.4.15 Save checks the layout with the backend and writes it as the site's document", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("Downloads"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(hooks.validate).toHaveBeenCalledTimes(1);
    expect(hooks.validate.mock.calls[0]![1]).toEqual(savedLayout());
    const vars = hooks.mutations.update.mutateAsync.mock.calls[0]![0] as { slug: string };
    expect(vars.slug).toBe("narratives-run");
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
  });

  it("4.4.16 after saving, the topic shows the change", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.update.mutateAsync.mockImplementation(async ({ patch }: { patch: { document: SiteDocument } }) => {
      hooks.site.current = managed({ document: patch.document });
      return hooks.site.current;
    });
    const view = renderPane();
    expect(within(fileRow("run-diagram.png")).getByText("Image")).toBeTruthy();
    edit("run-diagram.png");
    fireEvent.click(box("Downloads"));
    confirmDialog("Save");
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    view.rerender(paneTree());
    expect(within(fileRow("run-diagram.png")).getByText("Downloads, Image")).toBeTruthy();
  });

  it("4.4.17 Cancel changes nothing", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("Downloads"));
    fireEvent.click(within(dialog()).getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(hooks.validate).not.toHaveBeenCalled();
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
    expect(within(fileRow("run-diagram.png")).getByText("Image")).toBeTruthy();
  });

  it("4.4.18 on a page with no File list, File link or Image, the dialog says so", () => {
    renderPane();
    edit("run-diagram.png");
    expect(within(dialog()).getByText("This page has no file list, file link or image.")).toBeTruthy();
    expect(within(dialog()).queryAllByRole("checkbox")).toHaveLength(0);
  });

  it("4.4.19 on such a page the dialog offers Add a file list", () => {
    renderPane();
    edit("run-diagram.png");
    expect(within(dialog()).getByRole("button", { name: "Add a file list" })).toBeTruthy();
  });

  it("on a page whose only File list is bound to data, the dialog offers Add a file list", () => {
    onPage({
      schemaVersion: 1,
      root: ["heading-1", "file-list-1"],
      elements: {
        "heading-1": { type: "heading", props: { text: "Narratives run" } },
        "file-list-1": { type: "file-list", props: { title: "Downloads", files: { $data: "/files" } } },
      },
    });
    renderPane();
    edit("run-diagram.png");
    expect(within(dialog()).queryAllByRole("checkbox")).toHaveLength(0);
    expect(within(dialog()).getByRole("button", { name: "Add a file list" })).toBeTruthy();
  });

  it("4.4.20 Add a file list adds a file list at the end of the page with this file in it", async () => {
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(within(dialog()).getByRole("button", { name: "Add a file list" }));
    expect(box("New file list")).toHaveAttribute("aria-checked", "true");
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    const doc = savedLayout();
    expect(doc.root.slice(0, -1)).toEqual(PLAIN_PAGE.root);
    const added = doc.elements[doc.root.at(-1)!]!;
    expect(added.type).toBe("file-list");
    expect(added.props.files).toEqual(["/files/run-diagram.png"]);
  });

  it("4.4.21 the dialog is the shared checkbox-list dialog from @adh-sdk/ui", () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    expect(dialog()).toHaveAttribute("data-checkbox-list-dialog");
  });

  it("4.4.23 several File lists are separate rows, and checking one changes only that list", async () => {
    onPage({
      schemaVersion: 1,
      root: ["file-list-1", "file-list-2"],
      elements: {
        "file-list-1": { type: "file-list", props: { files: [] } },
        "file-list-2": { type: "file-list", props: { files: [] } },
      },
    });
    renderPane();
    edit("run-diagram.png");
    expect(boxNames()).toEqual(["File list 1", "File list 2"]);
    fireEvent.click(box("File list 2"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-list-1").props.files).toEqual([]);
    expect(savedElement("file-list-2").props.files).toEqual(["/files/run-diagram.png"]);
  });

  it("4.4.24 Save with no box changed leaves the layout unchanged", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("narratives-brief.pdf");
    confirmDialog("Save");
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(hooks.validate).not.toHaveBeenCalled();
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.4.25 a failed save shows its error and leaves the layout unchanged", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.update.mutateAsync.mockRejectedValue(new Error("The hub couldn't save the layout."));
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("Downloads"));
    confirmDialog("Save");
    expect(await within(dialog()).findByText("The hub couldn't save the layout.")).toBeTruthy();
    expect(hooks.site.current!.document).toBe(FILE_PAGE);
    expect(within(fileRow("run-diagram.png")).getByText("Image")).toBeTruthy();
    expect(within(fileRow("run-diagram.png")).queryByText(/Downloads/)).toBeNull();
  });
});

describe("SiteFilesPane: uploading asks first (4.5)", () => {
  const png = (name = "mark.png") => new File(["png"], name, { type: "image/png" });
  const pdf = (name = "notes.pdf") => new File(["pdf"], name, { type: "application/pdf" });
  const drop = (container: HTMLElement, ...files: File[]) =>
    fireEvent.drop(container.firstElementChild!, { dataTransfer: { files } });
  /** An upload landing: the site stores the file under `/files/<its name>` and returns it. */
  const landed = async ({ file }: { file: File }): Promise<AdhSiteFile> =>
    stored(`up-${file.name}`, file.name, file.type);

  it("4.5.1 choosing a file with Upload… opens the dialog before anything is sent", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png());
    expect(dialog()).toHaveAttribute("data-checkbox-list-dialog");
    expect(within(dialog()).getByText("Upload mark.png")).toBeTruthy();
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.2 dropping a file on the pane opens the same dialog before anything is sent", () => {
    onPage(FILE_PAGE);
    const { container } = renderPane();
    drop(container, png());
    expect(dialog()).toHaveAttribute("data-checkbox-list-dialog");
    expect(within(dialog()).getByText("Upload mark.png")).toBeTruthy();
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.3 confirming uploads the file", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockResolvedValue({});
    renderPane();
    const file = png();
    choose(file);
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    expect(uploadVars().file).toBe(file);
  });

  it("4.5.4 after the upload lands, the checked elements are applied", async () => {
    onPage(FILE_PAGE);
    let land: () => void = () => {};
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(
      (vars: { file: File }) => new Promise<AdhSiteFile>((resolve) => (land = () => void landed(vars).then(resolve))),
    );
    renderPane();
    choose(png());
    fireEvent.click(box("Downloads"));
    fireEvent.click(box("Image"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    // Nothing is applied while the file is still going up.
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
    await act(async () => land());
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-list-1").props.files).toEqual(["/files/narratives-brief.pdf", "/files/mark.png"]);
    expect(savedElement("image-1").props.src).toBe("/files/mark.png");
  });

  it("4.5.5 confirming with nothing checked uploads the file", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockResolvedValue({});
    renderPane();
    choose(png());
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
  });

  it("4.5.6 confirming with nothing checked shows the file nowhere: the layout is unchanged", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockResolvedValue({});
    renderPane();
    choose(png());
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(1));
    await waitFor(() => expect(screen.queryByRole("progressbar", { name: "Uploading mark.png" })).toBeNull());
    expect(hooks.validate).not.toHaveBeenCalled();
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.7 Cancel uploads nothing", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png());
    fireEvent.click(within(dialog()).getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
    expect(screen.queryByText("mark.png")).toBeNull();
  });

  it("4.5.8 Cancel changes no layout", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png());
    fireEvent.click(box("Downloads"));
    fireEvent.click(within(dialog()).getByRole("button", { name: "Cancel" }));
    expect(hooks.validate).not.toHaveBeenCalled();
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.9 several files chosen at once get one dialog", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png(), pdf());
    expect(screen.getAllByRole("dialog")).toHaveLength(1);
    expect(within(dialog()).getByText("Upload 2 files")).toBeTruthy();
    expect(hooks.mutations.uploadFile.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.10 in a batch, a File list row takes the whole batch", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(landed);
    renderPane();
    choose(png(), pdf());
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(2);
    expect(savedElement("file-list-1").props.files).toEqual([
      "/files/narratives-brief.pdf",
      "/files/mark.png",
      "/files/notes.pdf",
    ]);
  });

  it("4.5.11 in a batch, no File link row is offered", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png(), pdf());
    expect(within(dialog()).queryByRole("checkbox", { name: "File link" })).toBeNull();
  });

  it("4.5.12 in a batch, no Image row is offered, even when every file is an image", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png("a.png"), png("b.png"));
    expect(within(dialog()).queryByRole("checkbox", { name: "Image" })).toBeNull();
    expect(boxNames()).toEqual(["Downloads"]);
  });

  it("4.5.13 several files dropped at once get one dialog", () => {
    onPage(FILE_PAGE);
    const { container } = renderPane();
    drop(container, png(), pdf());
    expect(screen.getAllByRole("dialog")).toHaveLength(1);
    expect(within(dialog()).getByText("Upload 2 files")).toBeTruthy();
    expect(boxNames()).toEqual(["Downloads"]);
  });

  it("4.5.14 a failed upload leaves the layout unchanged", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockRejectedValue(
      Object.assign(new Error("quota"), { code: "quota_exceeded" }),
    );
    renderPane();
    choose(png());
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    expect(await screen.findByText("mark.png would put this site over its storage limit.")).toBeTruthy();
    expect(hooks.validate).not.toHaveBeenCalled();
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.15 a failed upload shows its error on its row", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockRejectedValue(new Error("The hub is down."));
    renderPane();
    choose(png());
    confirmDialog("Upload");
    expect(await within(fileRow("mark.png")).findByText("The hub is down.")).toBeTruthy();
    expect(within(fileRow("mark.png")).getByText("Failed")).toBeTruthy();
  });

  it("4.5.16 when one file of a batch fails, the layout is not changed for the batch", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(async ({ file }: { file: File }) => {
      if (file.name === "notes.pdf") throw new Error("The hub refused notes.pdf.");
      return {};
    });
    renderPane();
    choose(png(), pdf());
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    expect(await screen.findByText("The hub refused notes.pdf.")).toBeTruthy();
    expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(2);
    expect(hooks.mutations.update.mutateAsync).not.toHaveBeenCalled();
  });

  it("4.5.17 an image upload offers Image rows; a file that is not an image does not", () => {
    onPage(FILE_PAGE);
    renderPane();
    choose(png());
    expect(box("Image")).toBeTruthy();
    fireEvent.click(within(dialog()).getByRole("button", { name: "Cancel" }));
    choose(pdf());
    expect(within(dialog()).queryByRole("checkbox", { name: "Image" })).toBeNull();
    expect(boxNames()).toEqual(["Downloads", "File link"]);
  });

  it("4.5.18 on a page with no such element, Add a file list adds one holding the uploaded file", async () => {
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(landed);
    renderPane();
    choose(png());
    expect(within(dialog()).getByText("This page has no file list, file link or image.")).toBeTruthy();
    fireEvent.click(within(dialog()).getByRole("button", { name: "Add a file list" }));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    const doc = savedLayout();
    const added = doc.elements[doc.root.at(-1)!]!;
    expect(added.type).toBe("file-list");
    expect(added.props.files).toEqual(["/files/mark.png"]);
  });

  it("4.5.19 uploading a name that exists replaces it, and the checked elements still apply", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(landed);
    renderPane();
    const again = png("run-diagram.png");
    choose(again);
    // The Image already shows run-diagram.png, so it opens checked.
    expect(box("Image")).toHaveAttribute("aria-checked", "true");
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(uploadVars().file).toBe(again);
    expect(savedElement("file-list-1").props.files).toEqual(["/files/narratives-brief.pdf", "/files/run-diagram.png"]);
    expect(savedElement("image-1").props.src).toBe("/files/run-diagram.png");
  });
});

describe("SiteFilesPane: layout changes in order (phase6-review U2, U3)", () => {
  const png = (name = "mark.png") => new File(["png"], name, { type: "image/png" });
  const landed = async ({ file }: { file: File }): Promise<AdhSiteFile> =>
    stored(`up-${file.name}`, file.name, file.type);

  it("a second upload batch landing before the save's refetch keeps the first batch's change", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(landed);
    renderPane();
    choose(png("a.png"));
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    // The site's read still holds the page as it was before that save.
    choose(png("b.png"));
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(2));
    expect(savedElement("file-list-1", 1).props.files).toEqual([
      "/files/narratives-brief.pdf",
      "/files/a.png",
      "/files/b.png",
    ]);
  });

  it("two batches landing at once save one after the other, the second on top of the first", async () => {
    onPage(FILE_PAGE);
    let finishFirst: () => void = () => {};
    hooks.mutations.update.mutateAsync
      .mockImplementationOnce(() => new Promise((resolve) => (finishFirst = () => resolve({}))))
      .mockResolvedValue({});
    hooks.mutations.uploadFile.mutateAsync.mockImplementation(landed);
    renderPane();
    choose(png("a.png"));
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    choose(png("b.png"));
    fireEvent.click(box("Downloads"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.uploadFile.mutateAsync).toHaveBeenCalledTimes(2));
    // The second save waits for the first.
    expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1);
    await act(async () => finishFirst());
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(2));
    expect(savedElement("file-list-1", 1).props.files).toEqual([
      "/files/narratives-brief.pdf",
      "/files/a.png",
      "/files/b.png",
    ]);
  });

  it("Edit… right after a Save starts from the saved layout", async () => {
    onPage(FILE_PAGE);
    renderPane();
    edit("run-diagram.png");
    fireEvent.click(box("Downloads"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    edit("run-diagram.png");
    // The save put the diagram in Downloads, so its box opens checked.
    expect(box("Downloads")).toHaveAttribute("aria-checked", "true");
    fireEvent.click(box("File link"));
    confirmDialog("Save");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(2));
    expect(savedElement("file-list-1", 1).props.files).toEqual([
      "/files/narratives-brief.pdf",
      "/files/run-diagram.png",
    ]);
    expect(savedElement("file-link-1", 1).props.file).toBe("/files/run-diagram.png");
  });

  it("places an uploaded file under the path the site stored it at", async () => {
    onPage(FILE_PAGE);
    hooks.mutations.uploadFile.mutateAsync.mockResolvedValue(stored("f9", "mark-stored.png", "image/png"));
    renderPane();
    choose(png("mark.png"));
    fireEvent.click(box("Downloads"));
    fireEvent.click(box("Image"));
    confirmDialog("Upload");
    await waitFor(() => expect(hooks.mutations.update.mutateAsync).toHaveBeenCalledTimes(1));
    expect(savedElement("file-list-1").props.files).toEqual(["/files/narratives-brief.pdf", "/files/mark-stored.png"]);
    expect(savedElement("image-1").props.src).toBe("/files/mark-stored.png");
  });
});
