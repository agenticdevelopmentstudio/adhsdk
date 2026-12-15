/**
 * The primary flows of a site's Data and Files topics and of the Archived sites pane, in a real
 * browser over the real data tier. jsdom proves each pane's logic against mocked hooks; this opens
 * the fixture host with the panes wired to the toolkit query client and answers their HTTP calls
 * from a small in-memory backend (`page.route`), so a flow runs end to end: the read, the button
 * bar on the selected row, the confirm, the write, and the list redrawn from the refetch.
 *
 *   Data:     view a key's value, view a log stream's lines, clear a key after the confirm, edit a
 *             bound prop into its key and a literal prop into the layout (3.4).
 *   Files:    upload a file (one PUT of the bytes) after the dialog that asks where the page
 *             shows it, see it listed with its thumbnail read from the content route, delete it
 *             after the confirm; a refused file is never sent; a file's Edit… puts it in a File
 *             list, saved as the layout, and its Shown in column says so (4.4.26); an upload
 *             with a File list checked lands, then the layout holds it (4.5).
 *   Archived: activate a site, permanently delete one after the confirm, change the retention.
 *   Settings: the Settings topic's cards; General, Access and Lifespan saved as one update; Cancel;
 *             archive after the confirm; a delete confirm that Escape closes alone; a delete after
 *             the typed slug.
 *   Design:   Layout and Preview side by side at 1024 and 1440 with no sideways scroll in Layout,
 *             two tabs below 64rem, the unsaved draft previewed with the site's data, and Save.
 */
import { expect, test, type Page, type Route } from "@playwright/test";

const SITES = "/api/ecosystem/sites/eco-1";
const SITE = `${SITES}/narratives-run`;

function site(slug: string, title: string, state: string) {
  return {
    id: slug,
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    address: { ecosystem: "acme", site: slug, path: `/acme/sites/${slug}` },
    slug,
    title,
    description: "",
    templateKey: "run-monitor",
    themeKey: null,
    colorMode: "system",
    visibility: "ecosystem",
    state,
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: new Date(Date.now() - 86_400_000).toISOString(),
    schedule: {
      inactivatesAt: null,
      archivesAt: null,
      deletesAt: state === "archived" ? new Date(Date.now() + 6 * 86_400_000 + 3_600_000).toISOString() : null,
    },
    createdBy: "u1",
    createdAt: null,
    updatedAt: null,
  };
}

interface StoredFile {
  id: string;
  path: string;
  contentType: string;
  sizeBytes: number;
  status: string;
  updatedAt: string | null;
}

/** The backend the panes talk to: one ecosystem's sites, one site's data, logs and files. */
class FakeBackend {
  sites = [site("narratives-run", "Narratives run", "active")];
  data: Record<string, unknown> = { status: { phase: "running", step: 3 } };
  logs = [
    { seq: 1, kind: "start", text: "Build started", at: null },
    { seq: 2, kind: "ok", text: "Build finished", at: null },
  ];
  files: StoredFile[] = [
    {
      id: "f1",
      path: "/files/run-diagram.png",
      contentType: "image/png",
      sizeBytes: 184 * 1024,
      status: "ready",
      updatedAt: null,
    },
  ];
  /** Every bytes PUT to the upload route, by file id. */
  uploaded = new Map<string, number>();
  /** Every file whose bytes were read from the content route, by id. */
  read: string[] = [];
  settings = { archivedDeleteAfterDays: 7 };
  /** Every write, as "<METHOD> <path>", in order. */
  writes: string[] = [];
  nextId = 2;

  async install(page: Page) {
    await page.route(/\/api\/ecosystem\/sites\//, (route) => this.handle(route));
  }

  private json(route: Route, body: unknown, status = 200) {
    return route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) });
  }

  /** A file's bytes from the content route: a 1x1 PNG. */
  private content(route: Route, id: string) {
    this.read.push(id);
    return route.fulfill({
      status: 200,
      contentType: "image/png",
      body: Buffer.from(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
        "base64",
      ),
    });
  }

  private handle(route: Route) {
    const request = route.request();
    const method = request.method();
    const url = new URL(request.url());
    const path = decodeURIComponent(url.pathname);
    if (method !== "GET") this.writes.push(`${method} ${path}`);
    const body = () => (request.postData() ? JSON.parse(request.postData()!) : {});

    // The ecosystem's list, and its settings.
    if (path === SITES && method === "GET") {
      const state = url.searchParams.get("state");
      const rows = this.sites.filter((s) => (state ? s.state === state : s.state !== "archived"));
      return this.json(route, { sites: rows, nextCursor: null });
    }
    if (path === `${SITES}/settings`) {
      if (method === "PUT") this.settings = body();
      return this.json(route, { settings: this.settings });
    }
    if (path === `${SITES}/address`) return this.json(route, { address: { handle: "acme" } });
    // The layout check: every layout these specs save is valid.
    if (path === `${SITES}/validate` && method === "POST") return this.json(route, { valid: true });

    const match = path.match(/^\/api\/ecosystem\/sites\/eco-1\/([^/]+)(\/.*)?$/);
    if (!match) return this.json(route, { error: "not_found" }, 404);
    const slug = match[1]!;
    const rest = match[2] ?? "";
    const found = this.sites.find((s) => s.slug === slug);
    if (!found) return this.json(route, { error: "not_found", message: "Not found" }, 404);

    if (rest === "" && method === "GET") return this.json(route, { site: found });
    if (rest === "" && method === "PATCH") {
      // As the backend does: `lifespan` carries only its changed fields, merged into the site's.
      const { lifespan, ...patch } = body();
      Object.assign(found, patch);
      if (lifespan) found.lifespan = { ...found.lifespan, ...lifespan };
      return this.json(route, { site: found });
    }
    if (rest === "" && method === "DELETE") {
      this.sites = this.sites.filter((s) => s !== found);
      return route.fulfill({ status: 204 });
    }
    if (rest === "/state" && method === "POST") {
      found.state = body().state;
      found.schedule = { inactivatesAt: null, archivesAt: null, deletesAt: null };
      return this.json(route, { site: found });
    }

    if (rest === "/data" && method === "GET") {
      const documents = Object.keys(this.data).map((key) => ({
        key,
        format: "json",
        revision: 1,
        bytes: JSON.stringify(this.data[key]).length,
        updatedAt: null,
      }));
      return this.json(route, { data: this.data, documents });
    }
    if (rest.startsWith("/data/") && method === "PUT") {
      this.data[rest.slice("/data/".length)] = body().value;
      return this.json(route, { document: { key: rest.slice("/data/".length), format: body().format ?? "json" } });
    }
    if (rest.startsWith("/data/") && method === "DELETE") {
      delete this.data[rest.slice("/data/".length)];
      return route.fulfill({ status: 204 });
    }
    if (rest === "/logs" && method === "GET") {
      return this.json(route, { streams: [{ stream: "build", lastSeq: this.logs.length, updatedAt: null }] });
    }
    if (rest === "/logs/build" && method === "GET") return this.json(route, { stream: "build", lines: this.logs });

    if (rest === "/files" && method === "GET") return this.json(route, { files: this.files });
    if (rest === "/uploads" && method === "PUT") {
      const id = `f${this.nextId++}`;
      const sizeBytes = request.postDataBuffer()?.length ?? 0;
      const contentType = request.headers()["content-type"] ?? "application/octet-stream";
      const file = { id, path: url.searchParams.get("path")!, contentType, sizeBytes, status: "ready", updatedAt: null };
      this.uploaded.set(id, sizeBytes);
      this.files = [...this.files, file];
      return this.json(route, { file }, 201);
    }
    const content = rest.match(/^\/files\/([^/]+)\/content$/);
    if (content && method === "GET") return this.content(route, content[1]!);
    const fileDelete = rest.match(/^\/files\/([^/]+)$/);
    if (fileDelete && method === "DELETE") {
      this.files = this.files.filter((f) => f.id !== fileDelete[1]);
      return route.fulfill({ status: 204 });
    }
    return this.json(route, { error: "not_found" }, 404);
  }
}

async function open(
  page: Page,
  pane: "data" | "files" | "archived" | "settings" | "design" | "cli",
  backend = new FakeBackend(),
) {
  await backend.install(page);
  await page.goto(`/?pane=${pane}`);
  return backend;
}

/** Select a table row by its checkbox. */
async function select(page: Page, name: string) {
  await page.getByRole("checkbox", { name: `Select ${name}` }).check();
}

test.describe("Data", () => {
  test("views a key's value and a log stream's lines", async ({ page }) => {
    await open(page, "data");
    await expect(page.getByRole("heading", { name: "Data (Narratives run)" })).toBeVisible();
    await expect(page.getByText(/2 entries/)).toBeVisible();

    await page.getByRole("button", { name: "View status" }).click();
    const dialog = page.getByRole("dialog");
    await expect(dialog.locator("pre")).toContainText('"phase": "running"');
    await page.keyboard.press("Escape");
    await expect(dialog).toBeHidden();

    await page.getByRole("button", { name: "View log: build" }).click();
    await expect(page.getByRole("dialog").locator("pre")).toHaveText("Build started\nBuild finished");
  });

  test("clears a key only after the confirm, and the table redraws without it", async ({ page }) => {
    const backend = await open(page, "data");
    // A log stream is appended to: it has View and no Clear.
    await expect(page.getByRole("button", { name: "View log: build" })).toBeVisible();
    await expect(page.getByRole("button", { name: /^Clear log/ })).toHaveCount(0);

    await page.getByRole("button", { name: "Clear status…" }).click();
    const confirm = page.getByRole("dialog");
    await expect(confirm.getByText("Clear status?")).toBeVisible();
    expect(backend.writes).toEqual([]);
    await confirm.getByRole("button", { name: "Clear", exact: true }).click();

    await expect(confirm).toBeHidden();
    expect(backend.writes).toEqual([`DELETE ${SITE}/data/status`]);
    await expect(page.getByRole("button", { name: "View status" })).toHaveCount(0);
    await expect(page.getByText(/1 entry/)).toBeVisible();
  });

  // 3.4: a row per element that holds content, each with Edit. A prop bound to a data key writes the
  // key (no layout save); a prop with no key writes the layout.
  test("3.4 edits a bound prop into its data key and a literal prop into the layout", async ({ page }) => {
    const backend = new FakeBackend();
    backend.data = { headline: "Old headline" };
    Object.assign(backend.sites[0]!, {
      document: {
        schemaVersion: 1,
        root: ["heading-1", "description-1", "divider-1"],
        elements: {
          "heading-1": { type: "heading", props: { text: { $data: "/headline" } } },
          "description-1": { type: "description", props: { text: "Old words" } },
          "divider-1": { type: "divider", props: {} },
        },
      },
    });
    await open(page, "data", backend);

    await expect(page.getByRole("button", { name: "Edit Heading (heading-1)" })).toBeVisible();
    await expect(page.getByRole("button", { name: "Edit Description (description-1)" })).toBeVisible();
    // A divider with no label holds no content: no row.
    await expect(page.getByRole("button", { name: /divider-1/ })).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Copy push command" })).toHaveCount(0);

    await page.getByRole("button", { name: "Edit Heading (heading-1)" }).click();
    let dialog = page.getByRole("dialog", { name: "Edit Heading (heading-1)" });
    await expect(dialog.getByLabel("Text")).toHaveValue("Old headline");
    await dialog.getByLabel("Text").fill("New headline");
    await dialog.getByRole("button", { name: "Save" }).click();
    await expect(dialog).toBeHidden();
    expect(backend.writes).toEqual([`PUT ${SITE}/data/headline`]);
    expect(backend.data.headline).toBe("New headline");

    await page.getByRole("button", { name: "Edit Description (description-1)" }).click();
    dialog = page.getByRole("dialog", { name: "Edit Description (description-1)" });
    await expect(dialog.getByLabel("Text")).toHaveValue("Old words");
    await dialog.getByLabel("Text").fill("New words");
    await dialog.getByRole("button", { name: "Save" }).click();
    await expect(dialog).toBeHidden();
    expect(backend.writes).toEqual([`PUT ${SITE}/data/headline`, `PATCH ${SITE}`]);
    const saved = backend.sites[0] as unknown as {
      document: { elements: Record<string, { props: Record<string, unknown> }> };
    };
    expect(saved.document.elements["description-1"]!.props.text).toBe("New words");
    expect(saved.document.elements["heading-1"]!.props.text).toMatchObject({ $data: "/headline" });
  });
});

test.describe("Files", () => {
  /** The site's page: a heading and an empty File list titled Downloads. */
  function filesBackend() {
    const backend = new FakeBackend();
    Object.assign(backend.sites[0]!, {
      document: {
        schemaVersion: 1,
        root: ["heading-1", "file-list-1"],
        elements: {
          "heading-1": { type: "heading", props: { text: "Narratives run" } },
          "file-list-1": { type: "file-list", props: { title: "Downloads", files: [] } },
        },
      },
    });
    return backend;
  }

  /** The layout the backend holds now. */
  function savedLayout(backend: FakeBackend) {
    return (backend.sites[0] as unknown as { document: { root: string[]; elements: Record<string, { type: string; props: Record<string, unknown> }> } }).document;
  }

  /** The Files table's row for a file. */
  const fileRow = (page: Page, name: string) => page.getByRole("row").filter({ hasText: name });

  test("uploads a chosen file and lists it once it lands", async ({ page }) => {
    const backend = await open(page, "files", filesBackend());
    await expect(page.getByRole("heading", { name: "Files (Narratives run)" })).toBeVisible();
    await expect(page.getByText(/1 file/)).toBeVisible();
    await expect(page.locator("img")).toHaveAttribute("src", /^blob:/);
    expect(backend.read).toEqual(["f1"]);

    await page.getByLabel("Choose files").setInputFiles({
      name: "notes.md",
      mimeType: "",
      buffer: Buffer.from("# Notes\n"),
    });
    // The dialog asks first; nothing is sent until it is confirmed.
    const ask = page.getByRole("dialog", { name: "Upload notes.md" });
    await expect(ask).toBeVisible();
    expect(backend.writes).toEqual([]);
    await ask.getByRole("button", { name: "Upload", exact: true }).click();

    await expect(page.getByText("/files/notes.md")).toBeVisible();
    await expect(page.getByText(/2 files/)).toBeVisible();
    expect(backend.writes).toEqual([`PUT ${SITE}/uploads`]);
    expect(backend.uploaded.get("f2")).toBe(8);
    expect(backend.files.find((f) => f.id === "f2")?.contentType).toBe("text/markdown");
  });

  test("never sends a refused file, and says why on its row", async ({ page }) => {
    const backend = await open(page, "files", filesBackend());
    await page.getByLabel("Choose files").setInputFiles({
      name: "app.zip",
      mimeType: "application/zip",
      buffer: Buffer.from("zip"),
    });
    await expect(page.getByText("app.zip isn't an image, PDF or text file.")).toBeVisible();
    expect(backend.writes).toEqual([]);
  });

  test("deletes a file only after the confirm", async ({ page }) => {
    const backend = await open(page, "files");
    await select(page, "run-diagram.png");
    await page.getByRole("button", { name: "Delete…" }).click();
    const confirm = page.getByRole("dialog");
    await expect(confirm.getByText("Delete run-diagram.png?")).toBeVisible();
    expect(backend.writes).toEqual([]);
    await confirm.getByRole("button", { name: "Delete", exact: true }).click();

    await expect(confirm).toBeHidden();
    expect(backend.writes).toEqual([`DELETE ${SITE}/files/f1`]);
    await expect(page.getByText("No files yet")).toBeVisible();
  });

  test("4.4.26 a file's Edit… puts it in a File list: the layout is saved and Shown in says so", async ({ page }) => {
    const backend = await open(page, "files", filesBackend());
    await expect(fileRow(page, "run-diagram.png").getByText("Not shown on the page")).toBeVisible();

    await page.getByRole("button", { name: "Edit… run-diagram.png" }).click();
    const dialog = page.getByRole("dialog", { name: "Where the page shows run-diagram.png" });
    const downloads = dialog.getByRole("checkbox", { name: "Downloads" });
    await expect(downloads).toHaveAttribute("aria-checked", "false");
    await downloads.click();
    await expect(downloads).toHaveAttribute("aria-checked", "true");
    expect(backend.writes).toEqual([]);
    await dialog.getByRole("button", { name: "Save", exact: true }).click();

    await expect(dialog).toBeHidden();
    expect(backend.writes).toEqual([`POST ${SITES}/validate`, `PATCH ${SITE}`]);
    expect(savedLayout(backend).elements["file-list-1"]!.props.files).toEqual(["/files/run-diagram.png"]);
    // The site's read is refetched: the topic shows the change.
    await expect(fileRow(page, "run-diagram.png").getByText("Downloads")).toBeVisible();
    await expect(fileRow(page, "run-diagram.png").getByText("Not shown on the page")).toHaveCount(0);
  });

  test("4.4.17 Cancel in the Edit dialog changes nothing", async ({ page }) => {
    const backend = await open(page, "files", filesBackend());
    await page.getByRole("button", { name: "Edit… run-diagram.png" }).click();
    const dialog = page.getByRole("dialog", { name: "Where the page shows run-diagram.png" });
    await dialog.getByRole("checkbox", { name: "Downloads" }).click();
    await dialog.getByRole("button", { name: "Cancel" }).click();
    await expect(dialog).toBeHidden();
    expect(backend.writes).toEqual([]);
    await expect(fileRow(page, "run-diagram.png").getByText("Not shown on the page")).toBeVisible();
  });

  test("4.5 an upload with a File list checked lands, then the layout holds it", async ({ page }) => {
    const backend = await open(page, "files", filesBackend());
    await page.getByLabel("Choose files").setInputFiles({
      name: "Screenshot 2026-05-18 at 3.49.36\u202fPM.png",
      mimeType: "image/png",
      buffer: Buffer.from("png"),
    });
    const ask = page.getByRole("dialog");
    await ask.getByRole("checkbox", { name: "Downloads" }).click();
    expect(backend.writes).toEqual([]);
    await ask.getByRole("button", { name: "Upload", exact: true }).click();

    await expect.poll(() => backend.writes).toEqual([`PUT ${SITE}/uploads`, `POST ${SITES}/validate`, `PATCH ${SITE}`]);
    const path = "/files/Screenshot 2026-05-18 at 3.49.36\u202fPM.png";
    expect(backend.files.map((f) => f.path)).toContain(path);
    expect(savedLayout(backend).elements["file-list-1"]!.props.files).toEqual([path]);
  });

  test("holds Upload… on a site that is not active", async ({ page }) => {
    const backend = new FakeBackend();
    backend.sites[0]!.state = "inactive";
    await open(page, "files", backend);
    await expect(page.getByRole("button", { name: "Upload…" })).toBeDisabled();
    await expect(page.getByText(/Activate the site to add files/)).toBeVisible();
  });
});

test.describe("Archived", () => {
  function archivedBackend() {
    const backend = new FakeBackend();
    backend.sites = [site("docs-run", "Docs run", "archived"), site("old-run", "Old run", "archived")];
    return backend;
  }

  test("activates an archived site, which leaves the list", async ({ page }) => {
    const backend = await open(page, "archived", archivedBackend());
    await expect(page.getByText(/2 archived sites/)).toBeVisible();
    await expect(page.getByText(/Each is deleted 7 days after it was archived/)).toBeVisible();

    await select(page, "Docs run");
    await page.getByRole("button", { name: "Activate" }).click();

    await expect(page.getByRole("checkbox", { name: "Select Docs run" })).toHaveCount(0);
    expect(backend.writes).toEqual([`POST ${SITES}/docs-run/state`]);
    expect(backend.sites.find((s) => s.slug === "docs-run")?.state).toBe("active");
    await expect(page.getByText(/1 archived site/)).toBeVisible();
  });

  test("permanently deletes a site only after the confirm", async ({ page }) => {
    const backend = await open(page, "archived", archivedBackend());
    await select(page, "Old run");
    await page.getByRole("button", { name: "Delete…" }).click();
    const confirm = page.getByRole("dialog");
    await expect(confirm.getByText("Permanently delete Old run?")).toBeVisible();
    expect(backend.writes).toEqual([]);
    await confirm.getByRole("button", { name: "Permanently delete" }).click();

    await expect(confirm).toBeHidden();
    expect(backend.writes).toEqual([`DELETE ${SITES}/old-run`]);
    await expect(page.getByRole("checkbox", { name: "Select Old run" })).toHaveCount(0);
  });

  test("changes how long archived sites are kept", async ({ page }) => {
    const backend = await open(page, "archived", archivedBackend());
    await page.getByRole("button", { name: "Delete after: 7 days…" }).click();
    const dialog = page.getByRole("dialog");
    await expect(dialog.getByText("Applies to every archived site in this ecosystem.")).toBeVisible();
    await dialog.getByLabel("Days").fill("14");
    await dialog.getByRole("button", { name: "Save" }).click();

    await expect(dialog).toBeHidden();
    expect(backend.writes).toEqual([`PUT ${SITES}/settings`]);
    expect(backend.settings).toEqual({ archivedDeleteAfterDays: 14 });
    await expect(page.getByRole("button", { name: "Delete after: 14 days…" })).toBeVisible();
  });
});

test.describe("Settings", () => {
  function navigated(page: Page) {
    return page.locator('output[name="navigated"]');
  }

  /** The Settings topic: one pane of cards, the bar's Cancel and Save over them. */
  async function openSettings(page: Page, backend = new FakeBackend()) {
    await open(page, "settings", backend);
    await expect(page.getByRole("heading", { name: "Settings (Narratives run)" })).toBeVisible();
    const general = page.getByRole("region", { name: "General" });
    await expect(general.getByLabel("Title")).toHaveValue("Narratives run");
    return { backend, general };
  }

  test("3.2(a) is one scrolling pane of the cards General, Access, Lifespan and Danger zone, no dialog", async ({
    page,
  }) => {
    await openSettings(page);
    const cards = page.locator("[data-settings-card]");
    await expect(cards).toHaveCount(4);
    expect(await cards.evaluateAll((els) => els.map((el) => el.getAttribute("data-settings-card")))).toEqual([
      "General",
      "Access",
      "Lifespan",
      "Danger zone",
    ]);
    await expect(page.getByRole("dialog")).toHaveCount(0);
    // The Danger zone is reached by scrolling the pane, below the other three.
    const danger = page.getByRole("region", { name: "Danger zone" });
    await danger.scrollIntoViewIfNeeded();
    await expect(danger.getByRole("button", { name: "Delete…" })).toBeVisible();
    const lifespan = await page.getByRole("region", { name: "Lifespan" }).boundingBox();
    const dangerBox = await danger.boundingBox();
    expect(dangerBox!.y).toBeGreaterThan(lifespan!.y);
  });

  test("3.2(b) saves General, Access and Lifespan together as one update, and stays on the topic", async ({
    page,
  }) => {
    const { backend, general } = await openSettings(page);
    const save = page.getByRole("button", { name: "Save", exact: true });
    await expect(save).toBeDisabled();
    await general.getByLabel("Title").fill("Narratives run 2");
    await page.getByRole("region", { name: "Access" }).getByText("Public", { exact: true }).click();
    await page.getByRole("switch", { name: "Make inactive after a time" }).click();
    await save.click();

    await expect(save).toBeDisabled();
    expect(backend.writes).toEqual([`PATCH ${SITE}`]);
    expect(backend.sites[0]!.title).toBe("Narratives run 2");
    expect(backend.sites[0]!.visibility).toBe("public");
    expect(backend.sites[0]!.lifespan).toMatchObject({ inactiveAfterMinutes: null });
    await expect(navigated(page)).toHaveText("");
  });

  test("Cancel drops the draft without saving", async ({ page }) => {
    const { backend, general } = await openSettings(page);
    await general.getByLabel("Title").fill("Changed");
    await page.getByRole("button", { name: "Cancel" }).click();
    await expect(general.getByLabel("Title")).toHaveValue("Narratives run");
    expect(backend.writes).toEqual([]);
  });

  test("3.2(c) archives only after the confirm, then goes to the list", async ({ page }) => {
    const { backend } = await openSettings(page);
    const danger = page.getByRole("region", { name: "Danger zone" });
    await danger.getByRole("button", { name: "Archive…" }).click();
    const archive = page.getByRole("dialog", { name: "Archive “Narratives run”?" });
    await expect(archive).toBeVisible();
    expect(backend.writes).toEqual([]);
    await archive.getByRole("button", { name: "Cancel" }).click();
    await expect(archive).toBeHidden();
    expect(backend.writes).toEqual([]);

    await danger.getByRole("button", { name: "Archive…" }).click();
    await archive.getByRole("button", { name: "Archive", exact: true }).click();
    await expect(navigated(page)).toHaveText(JSON.stringify({ kind: "list" }));
    expect(backend.writes).toEqual([`POST ${SITE}/state`]);
  });

  test("Escape in the delete confirm closes only the confirm", async ({ page }) => {
    const { backend } = await openSettings(page);
    const danger = page.getByRole("region", { name: "Danger zone" });
    await danger.getByRole("button", { name: "Delete…" }).click();
    const remove = page.getByRole("dialog", { name: "Permanently delete “Narratives run”?" });
    await expect(remove.getByLabel("Type narratives-run to confirm")).toBeFocused();
    await page.keyboard.press("Escape");
    await expect(remove).toBeHidden();
    await expect(page.getByRole("heading", { name: "Settings (Narratives run)" })).toBeVisible();
    await expect(navigated(page)).toHaveText("");
    expect(backend.writes).toEqual([]);
  });

  test("3.2(c) deletes the site only once its slug is typed, then goes to the list", async ({ page }) => {
    const { backend } = await openSettings(page);
    await page.getByRole("region", { name: "Danger zone" }).getByRole("button", { name: "Delete…" }).click();
    const remove = page.getByRole("dialog", { name: "Permanently delete “Narratives run”?" });
    const confirm = remove.getByRole("button", { name: "Permanently delete" });
    await remove.getByLabel("Type narratives-run to confirm").fill("narratives");
    await expect(confirm).toBeDisabled();
    await remove.getByLabel("Type narratives-run to confirm").fill("narratives-run");
    await confirm.click();

    await expect(navigated(page)).toHaveText(JSON.stringify({ kind: "list" }));
    expect(backend.writes).toEqual([`DELETE ${SITE}`]);
  });
});

test.describe("Design", () => {
  /** The site's page: a heading bound to `headline`, which the backend holds. */
  function designBackend() {
    const backend = new FakeBackend();
    backend.data = { headline: "Live headline" };
    Object.assign(backend.sites[0]!, {
      document: {
        schemaVersion: 1,
        root: ["h"],
        elements: { h: { type: "heading", props: { text: { $data: "/headline" } } } },
      },
    });
    return backend;
  }

  // 3.3(f): side by side at 1024px wide, the Layout pane has no horizontal scrollbar; and at 1440.
  for (const width of [1024, 1440]) {
    test(`3.3(c) 3.3(f) at ${width}px side by side, the Layout pane does not scroll sideways`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await open(page, "design", designBackend());
      await expect(page.getByRole("heading", { name: "Design (Narratives run)" })).toBeVisible();
      await expect(page.getByLabel("Side by side view")).toBeVisible();
      await expect(page.locator('[data-split-layout="split"]')).toBeVisible();
      const layout = page.locator('[data-slot="design-layout"]');
      await expect(layout.getByRole("region", { name: "Elements" })).toBeVisible();
      const overflow = await layout.evaluate((el) => {
        const all = [el, ...el.querySelectorAll<HTMLElement>("*")];
        return all
          .filter((node) => node.scrollWidth > node.clientWidth + 1 && getComputedStyle(node).overflowX !== "visible")
          .map((node) => node.tagName)
          .concat(el.scrollWidth > el.clientWidth + 1 ? ["layout pane"] : []);
      });
      expect(overflow).toEqual([]);
      await expect(page.locator('[data-slot="design-preview"]')).toContainText("Live headline");
    });
  }

  test("3.3(b) below 64rem it is two tabs, Layout and Preview", async ({ page }) => {
    await page.setViewportSize({ width: 900, height: 900 });
    await open(page, "design", designBackend());
    await expect(page.getByLabel("Side by side view")).toHaveCount(0);
    const control = page.locator('[data-slot="split-view-control"]');
    await expect(control.getByText("Layout")).toBeVisible();
    await control.getByText("Preview").click();
    await expect(page.locator('[data-slot="design-preview"]')).toContainText("Live headline");
    await expect(page.locator('[data-slot="design-layout"]')).toHaveCount(0);
  });

  test("3.3(d) 3.3(e) the preview draws the unsaved layout with the site's data, and Save sends it", async ({
    page,
  }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    const backend = designBackend();
    await open(page, "design", backend);
    const preview = page.locator('[data-slot="design-preview"]');
    await expect(preview).toContainText("Live headline");
    // Add a Divider from the palette: the preview draws it before anything is saved.
    const separators = preview.locator('[data-slot="separator"]');
    const before = await separators.count();
    await page.locator('[data-slot="design-layout"]').getByRole("button", { name: "Divider", exact: true }).click();
    await expect(separators).toHaveCount(before + 1);
    expect(backend.writes.filter((w) => w.startsWith("PATCH"))).toEqual([]);

    await page.getByRole("button", { name: "Save", exact: true }).click();
    await expect.poll(() => backend.writes.filter((w) => w.startsWith("PATCH"))).toEqual([`PATCH ${SITE}`]);
    const saved = backend.sites[0] as unknown as { document: { root: string[] } };
    expect(saved.document.root.length).toBe(2);
  });
});
