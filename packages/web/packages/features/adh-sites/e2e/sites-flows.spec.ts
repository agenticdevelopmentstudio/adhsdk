/**
 * The primary flows of a site's Data and Files topics and of the Archived sites pane, in a real
 * browser over the real data tier. jsdom proves each pane's logic against mocked hooks; this opens
 * the fixture host with the panes wired to the toolkit query client and answers their HTTP calls
 * from a small in-memory backend (`page.route`), so a flow runs end to end: the read, the button
 * bar on the selected row, the confirm, the write, and the list redrawn from the refetch.
 *
 *   Data:     view a key's value, view a log stream's lines, clear a key after the confirm.
 *   Files:    upload a file (start, PUT, complete), see it listed, delete it after the confirm;
 *             a refused file is never sent.
 *   Archived: activate a site, permanently delete one after the confirm, change the retention.
 *   Settings: edit and save, the guard on a dirty Cancel, a Danger zone confirm that Escape closes
 *             alone (the settings dialog stays, unguarded), and a delete after the typed slug.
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
  url: string;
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
      url: "/storage/run-diagram.png",
    },
  ];
  pendingUploads = new Map<string, StoredFile>();
  /** Every bytes PUT to storage, by file id. */
  uploaded = new Map<string, number>();
  settings = { archivedDeleteAfterDays: 7 };
  /** Every write, as "<METHOD> <path>", in order. */
  writes: string[] = [];
  nextId = 2;

  async install(page: Page) {
    await page.route(/\/api\/ecosystem\/sites\//, (route) => this.handle(route));
    await page.route(/\/storage\//, (route) => this.storage(route));
  }

  private json(route: Route, body: unknown, status = 200) {
    return route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) });
  }

  private storage(route: Route) {
    const request = route.request();
    if (request.method() === "PUT") {
      const id = new URL(request.url()).pathname.split("/").pop()!;
      this.uploaded.set(id, request.postDataBuffer()?.length ?? 0);
      return route.fulfill({ status: 200, body: "" });
    }
    // A thumbnail: a 1x1 PNG.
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

    const match = path.match(/^\/api\/ecosystem\/sites\/eco-1\/([^/]+)(\/.*)?$/);
    if (!match) return this.json(route, { error: "not_found" }, 404);
    const slug = match[1]!;
    const rest = match[2] ?? "";
    const found = this.sites.find((s) => s.slug === slug);
    if (!found) return this.json(route, { error: "not_found", message: "Not found" }, 404);

    if (rest === "" && method === "GET") return this.json(route, { site: found });
    if (rest === "" && method === "PATCH") {
      Object.assign(found, body());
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
    if (rest.startsWith("/data/") && method === "DELETE") {
      delete this.data[rest.slice("/data/".length)];
      return route.fulfill({ status: 204 });
    }
    if (rest === "/logs" && method === "GET") {
      return this.json(route, { streams: [{ stream: "build", lastSeq: this.logs.length, updatedAt: null }] });
    }
    if (rest === "/logs/build" && method === "GET") return this.json(route, { stream: "build", lines: this.logs });

    if (rest === "/files" && method === "GET") return this.json(route, { files: this.files });
    if (rest === "/files" && method === "POST") {
      const { path: filePath, contentType, sizeBytes } = body();
      const id = `f${this.nextId++}`;
      const file = { id, path: filePath, contentType, sizeBytes, status: "pending", updatedAt: null, url: "" };
      this.pendingUploads.set(id, file);
      return this.json(route, { file, uploadUrl: `${url.origin}/storage/upload/${id}` }, 201);
    }
    const complete = rest.match(/^\/files\/([^/]+)\/complete$/);
    if (complete && method === "POST") {
      const file = this.pendingUploads.get(complete[1]!)!;
      this.pendingUploads.delete(file.id);
      const ready = { ...file, status: "ready", url: `/storage/${file.id}` };
      this.files = [...this.files, ready];
      return this.json(route, { file: ready });
    }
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
  pane: "data" | "files" | "archived" | "settings",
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
    await expect(page.getByText(/2 keys and logs/)).toBeVisible();

    await select(page, "status");
    await page.getByRole("button", { name: "View" }).click();
    const dialog = page.getByRole("dialog");
    await expect(dialog.locator("pre")).toContainText('"phase": "running"');
    await page.keyboard.press("Escape");
    await expect(dialog).toBeHidden();

    await select(page, "log: build");
    await page.getByRole("button", { name: "View" }).click();
    await expect(page.getByRole("dialog").locator("pre")).toHaveText("Build started\nBuild finished");
  });

  test("clears a key only after the confirm, and the table redraws without it", async ({ page }) => {
    const backend = await open(page, "data");
    await select(page, "log: build");
    await expect(page.getByRole("button", { name: "Clear…" })).toBeDisabled();

    await select(page, "status");
    await page.getByRole("button", { name: "Clear…" }).click();
    const confirm = page.getByRole("dialog");
    await expect(confirm.getByText("Clear status?")).toBeVisible();
    expect(backend.writes).toEqual([]);
    await confirm.getByRole("button", { name: "Clear", exact: true }).click();

    await expect(confirm).toBeHidden();
    expect(backend.writes).toEqual([`DELETE ${SITE}/data/status`]);
    await expect(page.getByRole("checkbox", { name: "Select status" })).toHaveCount(0);
    await expect(page.getByText(/1 key and log/)).toBeVisible();
  });
});

test.describe("Files", () => {
  test("uploads a chosen file and lists it once it lands", async ({ page }) => {
    const backend = await open(page, "files");
    await expect(page.getByRole("heading", { name: "Files (Narratives run)" })).toBeVisible();
    await expect(page.getByText(/1 file/)).toBeVisible();

    await page.getByLabel("Choose files").setInputFiles({
      name: "notes.md",
      mimeType: "",
      buffer: Buffer.from("# Notes\n"),
    });

    await expect(page.getByText("/files/notes.md")).toBeVisible();
    await expect(page.getByText(/2 files/)).toBeVisible();
    expect(backend.writes).toEqual([`POST ${SITE}/files`, `POST ${SITE}/files/f2/complete`]);
    expect(backend.uploaded.get("f2")).toBe(8);
    expect(backend.files.find((f) => f.id === "f2")?.contentType).toBe("text/markdown");
  });

  test("never sends a refused file, and says why on its row", async ({ page }) => {
    const backend = await open(page, "files");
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

  async function openSettings(page: Page, backend = new FakeBackend()) {
    await open(page, "settings", backend);
    const dialog = page.getByRole("dialog", { name: "Site settings" });
    await expect(dialog.getByLabel("Title")).toHaveValue("Narratives run");
    return { backend, dialog };
  }

  test("edits the title and saves it, then goes to the site", async ({ page }) => {
    const { backend, dialog } = await openSettings(page);
    const save = dialog.getByRole("button", { name: "Save", exact: true });
    await expect(save).toBeDisabled();
    await dialog.getByLabel("Title").fill("Narratives run 2");
    await expect(dialog.getByRole("img", { name: "unsaved changes" })).toBeVisible();
    await save.click();

    await expect(navigated(page)).toHaveText(JSON.stringify({ kind: "site", slug: "narratives-run" }));
    expect(backend.writes).toEqual([`PATCH ${SITE}`]);
    expect(backend.sites[0]!.title).toBe("Narratives run 2");
  });

  test("guards a dirty Cancel, and Discard leaves without saving", async ({ page }) => {
    const { backend, dialog } = await openSettings(page);
    await dialog.getByLabel("Title").fill("Changed");
    await dialog.getByRole("button", { name: "Cancel" }).click();
    const guard = page.getByRole("dialog", { name: "Discard unsaved changes?" });
    await guard.getByRole("button", { name: "Stay" }).click();
    await expect(dialog.getByLabel("Title")).toHaveValue("Changed");
    await expect(navigated(page)).toHaveText("");

    await dialog.getByRole("button", { name: "Cancel" }).click();
    await guard.getByRole("button", { name: "Discard" }).click();
    await expect(navigated(page)).toHaveText(JSON.stringify({ kind: "site", slug: "narratives-run" }));
    expect(backend.writes).toEqual([]);
  });

  // The confirms are drawn beside the settings dialog, not inside it. Escape on one must close that
  // confirm alone: the settings dialog stays, raises no guard and asks for no navigation.
  for (const dirty of [false, true]) {
    test(`Escape in a Danger zone confirm closes only the confirm${dirty ? ", with unsaved edits" : ""}`, async ({
      page,
    }) => {
      const { backend, dialog } = await openSettings(page);
      if (dirty) await dialog.getByLabel("Title").fill("Changed");
      await dialog.getByRole("button", { name: "Danger zone" }).click();

      await dialog.getByRole("button", { name: "Delete…" }).click();
      const remove = page.getByRole("dialog", { name: "Permanently delete “Narratives run”?" });
      await expect(remove.getByLabel("Type narratives-run to confirm")).toBeFocused();
      await page.keyboard.press("Escape");
      await expect(remove).toBeHidden();
      await expect(dialog.getByRole("button", { name: "Delete…" })).toBeFocused();

      await dialog.getByRole("button", { name: "Archive…" }).click();
      const archive = page.getByRole("dialog", { name: "Archive “Narratives run”?" });
      await expect(archive).toBeVisible();
      // A destructive AlertModal ignores Escape by its own contract: it stays open, and so does
      // the settings dialog under it. Its Cancel closes it alone.
      await page.keyboard.press("Escape");
      await expect(archive).toBeVisible();
      await expect(page.getByRole("dialog", { name: "Discard unsaved changes?" })).toHaveCount(0);
      await archive.getByRole("button", { name: "Cancel" }).click();
      await expect(archive).toBeHidden();

      await expect(dialog).toBeVisible();
      await expect(page.getByRole("dialog", { name: "Discard unsaved changes?" })).toHaveCount(0);
      await expect(navigated(page)).toHaveText("");
      expect(backend.writes).toEqual([]);
    });
  }

  test("deletes the site only once its slug is typed, then goes to the list", async ({ page }) => {
    const { backend, dialog } = await openSettings(page);
    await dialog.getByRole("button", { name: "Danger zone" }).click();
    await dialog.getByRole("button", { name: "Delete…" }).click();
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
