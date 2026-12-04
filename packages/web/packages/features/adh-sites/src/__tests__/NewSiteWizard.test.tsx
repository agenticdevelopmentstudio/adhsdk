// @vitest-environment jsdom
// NewSiteWizard: a template walks Starting point, Name, Access and Done with no Arrange in the track
// and sends `templateKey` only; Custom lists Arrange and sends `document`; a taken slug disables
// Next; a 409 `slug_taken` stays on Access and lifespan with its error above the footer and marks
// the slug taken on Name; Done is "Site created" with Close and Open site. The data hooks and the
// validator are mocked, and the gallery's thumbnails are not drawn.
import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite, AdhManagedSiteCreate } from "@adh-sdk/data/adh-sites";

type MutateOptions = {
  onSuccess?: (site: AdhManagedSite) => void;
  onError?: (err: Error) => void;
};

const hooks = vi.hoisted(() => ({
  create: {
    mutate: vi.fn(),
    reset: vi.fn(),
    isPending: false,
    error: null as Error | null,
  },
  validate: vi.fn(),
  railExitGuard: vi.fn(),
}));

vi.mock("@adh-sdk/resource", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/resource")>()),
  useRailExitGuard: hooks.railExitGuard,
}));

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useAdhSiteMutations: () => ({ create: hooks.create }),
    useSitesSettings: () => ({ data: { archivedDeleteAfterDays: 7 } }),
    validateManagedSiteDocument: hooks.validate,
  };
});

vi.mock("@adh-sdk/site-renderer", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/site-renderer")>();
  return { ...actual, SiteRenderer: () => null };
});

import { createdSiteUrl, NewSiteWizard } from "../NewSiteWizard";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

const navigate = vi.fn();
const onClose = vi.fn();
const onCreated = vi.fn();

function created(body: AdhManagedSiteCreate): AdhManagedSite {
  return {
    id: "s1",
    ecosystemId: "eco-1",
    owner: { kind: "customer", id: "c1" },
    // The backend's answer, under the ecosystem's handle (never the workspace's `acme`).
    address: {
      ecosystem: "acme-docs",
      site: body.slug ?? "site",
      path: `/acme-docs/sites/${body.slug ?? "site"}`,
    },
    slug: body.slug ?? "site",
    title: body.title,
    description: body.description ?? "",
    templateKey: body.templateKey ?? null,
    themeKey: null,
    colorMode: "system",
    visibility: body.visibility ?? "ecosystem",
    state: "active",
    revision: 1,
    lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    lastActivityAt: null,
    stateChangedAt: null,
    schedule: { inactivatesAt: null, archivesAt: null, deletesAt: null },
    createdBy: "u1",
    createdAt: "2026-12-01T12:00:00Z",
    updatedAt: "2026-12-01T12:00:00Z",
  } as AdhManagedSite;
}

function renderWizard(
  props: { initialTemplateKey?: string; takenSlugs?: string[]; siteHandle?: string | null } = {},
) {
  const scope: SitesScopeValue = {
    ecosystemId: "eco-1",
    canManage: true,
    owner: "acme",
    // The ecosystem's handle, which is not the workspace's; `null` here is "not read yet".
    siteHandle: props.siteHandle === null ? undefined : (props.siteHandle ?? "acme-docs"),
    workspaceSlug: "acme",
    navigate,
    now: Date.parse("2026-12-01T12:00:00Z"),
  };
  return render(
    <SitesScopeContext.Provider value={scope}>
      <NewSiteWizard
        initialTemplateKey={props.initialTemplateKey}
        takenSlugs={new Set(props.takenSlugs ?? [])}
        onClose={onClose}
        onCreated={onCreated}
      />
    </SitesScopeContext.Provider>,
  );
}

/** The track's labels, without their numbers or checks. */
function trackLabels(): string[] {
  const track = screen.getByRole("dialog").querySelector('[data-slot="step-track"]') as HTMLElement;
  return [...track.querySelectorAll("li[data-state]")].map((li) =>
    [...li.childNodes]
      .filter((node) => !(node instanceof HTMLElement && (node.getAttribute("aria-hidden") === "true" || node.classList.contains("sr-only"))))
      .map((node) => node.textContent ?? "")
      .join("")
      .trim(),
  );
}

/** The step showing: the track's current label. */
function currentStep(): string {
  const li = screen.getByRole("dialog").querySelector('[aria-current="step"]') as HTMLElement;
  return [...li.childNodes]
    .filter((node) => !(node instanceof HTMLElement))
    .map((node) => node.textContent ?? "")
    .join("")
    .trim();
}

/** The error line above the footer, or null. */
const footerError = () => document.querySelector('[data-slot="dialog-footer-error"]');
const button = (name: string | RegExp) => screen.getByRole("button", { name });
/**
 * Done's footer Close. The dialog's × is also named "Close" (its aria-label), so the footer's is
 * the one whose visible text says it.
 */
const footerClose = () => {
  const closes = screen.getAllByRole("button", { name: "Close" }).filter((b) => b.textContent?.trim() === "Close");
  expect(closes).toHaveLength(1);
  return closes[0]!;
};

function enterTitle(title: string) {
  fireEvent.change(screen.getByLabelText("Title"), { target: { value: title } });
}

beforeEach(() => {
  hooks.create.mutate.mockReset();
  hooks.create.mutate.mockImplementation((body: AdhManagedSiteCreate, opts?: MutateOptions) => {
    opts?.onSuccess?.(created(body));
  });
  hooks.validate.mockReset();
  hooks.validate.mockResolvedValue({ valid: true });
  hooks.railExitGuard.mockReset();
  navigate.mockReset();
  onClose.mockReset();
  onCreated.mockReset();
});

// A test that stubs the clipboard defines it on `navigator` itself; put back what was there, so
// the stub never reaches a later test in this file.
const clipboardBefore = Object.getOwnPropertyDescriptor(navigator, "clipboard");

afterEach(() => {
  cleanup();
  if (clipboardBefore) Object.defineProperty(navigator, "clipboard", clipboardBefore);
  else Reflect.deleteProperty(navigator, "clipboard");
});

describe("NewSiteWizard", () => {
  it("names the ecosystem, not the workspace, in the address prefix", () => {
    renderWizard();
    fireEvent.click(screen.getByRole("radio", { name: /^Progress/ }));
    fireEvent.click(button("Next"));
    enterTitle("Narratives run");
    expect(screen.getByText(`${window.location.host}/acme-docs/sites/`)).toBeInTheDocument();
    expect(screen.queryByText(`${window.location.origin}/acme/sites/narratives-run`)).not.toBeInTheDocument();
  });

  it("prefixes the slug with … until the ecosystem's handle is known, and shows the slug hint", () => {
    renderWizard({ siteHandle: null });
    fireEvent.click(screen.getByRole("radio", { name: /^Progress/ }));
    fireEvent.click(button("Next"));
    enterTitle("Narratives run");
    expect(screen.getByText(`${window.location.host}/…/sites/`)).toBeInTheDocument();
    expect(screen.queryByText(new RegExp("/acme/sites/"))).not.toBeInTheDocument();
    expect(
      screen.getByText("Lower-case letters, numbers and dashes. This is the address, and the name you push data to."),
    ).toBeInTheDocument();
  });

  it("walks a template through Name and Access without Arrange, sends templateKey only, and shows Done", () => {
    renderWizard();
    expect(screen.getByRole("dialog", { name: "New site" })).toBeInTheDocument();
    expect(currentStep()).toBe("Starting point");
    expect(
      screen.getByText("Pick what the page starts as. You can change the layout later in Settings."),
    ).toBeInTheDocument();
    expect(button("Next")).toBeDisabled();
    expect(screen.queryByRole("button", { name: "Back" })).toBeNull();

    fireEvent.click(screen.getByRole("radio", { name: /^Progress/ }));
    // A template removes Arrange from the track and its numbering.
    expect(trackLabels()).toEqual(["Starting point", "Name", "Access and lifespan", "Done"]);
    fireEvent.click(button("Next"));
    expect(currentStep()).toBe("Name");
    expect(screen.getByText("What the site is called and where it lives.")).toBeInTheDocument();

    enterTitle("Narratives run");
    expect(screen.getByLabelText("Slug")).toHaveValue("narratives-run");
    fireEvent.click(button("Next"));

    expect(currentStep()).toBe("Access and lifespan");
    fireEvent.click(button("Create site"));

    expect(hooks.create.mutate).toHaveBeenCalledTimes(1);
    const body = hooks.create.mutate.mock.calls[0]![0] as AdhManagedSiteCreate;
    expect(body).toMatchObject({
      title: "Narratives run",
      slug: "narratives-run",
      visibility: "ecosystem",
      templateKey: "progress",
      lifespan: { inactiveAfterMinutes: 1440, restartOnPush: true, archiveAfterMinutes: 1440 },
    });
    expect(body).not.toHaveProperty("document");
    expect(body).not.toHaveProperty("description");

    expect(screen.getByRole("dialog", { name: "Site created" })).toBeInTheDocument();
    expect(currentStep()).toBe("Done");
    expect(screen.getByText("Narratives run is live and waiting for data.")).toBeInTheDocument();
    expect(screen.getByText(`${window.location.origin}/acme-docs/sites/narratives-run`)).toBeInTheDocument();
    expect(screen.getByText(/^adh sites data put -E eco-1 narratives-run /)).toBeInTheDocument();
    expect(screen.getByText("A model connected through MCP can do the same with its sites tools.")).toBeInTheDocument();
    expect(screen.getByText(/It goes inactive/).textContent).toBe(
      "It goes inactive 24 hours after the last push, and is archived 24 hours after that.",
    );
    // Close and Open site only: no Back, no Cancel, no Settings.
    expect(footerClose()).toBeInTheDocument();
    for (const name of ["Back", "Cancel", "Settings"]) expect(screen.queryByRole("button", { name })).toBeNull();

    fireEvent.click(button("Open site"));
    expect(onCreated).toHaveBeenCalledWith(expect.objectContaining({ slug: "narratives-run" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
  });

  it("opens the new site on Close from Done", () => {
    renderWizard({ initialTemplateKey: "progress" });
    enterTitle("Narratives run");
    fireEvent.click(button("Next"));
    fireEvent.click(button("Create site"));
    fireEvent.click(footerClose());
    expect(onCreated).toHaveBeenCalledTimes(1);
    expect(navigate).toHaveBeenCalledWith({ kind: "site", slug: "narratives-run" });
    expect(onClose).not.toHaveBeenCalled();
  });

  // wizard-dialog: the dialog carries the same size classes on every step, the step under it sits
  // in the scrolling DialogBody, and the track's labels are the short ones.
  it("keeps one size from Starting point to Done and scrolls the step inside the body", () => {
    renderWizard();
    const sizeOf = () => {
      const dialog = screen.getByRole("dialog");
      expect(dialog.querySelector('[data-slot="dialog-body"]')).not.toBeNull();
      return dialog.className;
    };
    const start = sizeOf();
    for (const c of ["flex", "flex-col", "sm:h-[min(46rem,90dvh)]", "sm:w-[min(60rem,calc(100vw-2rem))]", "sm:max-w-none"]) {
      expect(start.split(/\s+/)).toContain(c);
    }
    // Nothing chosen yet: Arrange is listed only while Custom is chosen, so it is not listed.
    expect(trackLabels()).toEqual(["Starting point", "Name", "Access and lifespan", "Done"]);

    fireEvent.click(screen.getByRole("radio", { name: /^Custom/ }));
    expect(trackLabels()).toEqual(["Starting point", "Name", "Arrange", "Access and lifespan", "Done"]);
    fireEvent.click(button("Next"));
    expect(sizeOf()).toBe(start);
    enterTitle("My page");
    fireEvent.click(button("Next"));
    expect(currentStep()).toBe("Arrange");
    expect(screen.getByText("Drag elements into the page and set what each one reads.")).toBeInTheDocument();
    expect(sizeOf()).toBe(start);
    expect(screen.getByRole("region", { name: "Elements" }).closest('[data-slot="dialog-body"]')).not.toBeNull();
  });

  // wizard-done, push-markdown: the Docs page's command is a heredoc with real line breaks and no
  // sample text, wrapped inside its box, and Copy copies exactly what is shown.
  it("shows the Docs page command wrapped, with real line breaks, and copies it whole", async () => {
    const writeText = vi.fn().mockResolvedValue(undefined);
    Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
    renderWizard({ initialTemplateKey: "docs-page" });
    const before = screen.getByRole("dialog").className;
    enterTitle("Team notes");
    fireEvent.click(button("Next"));
    fireEvent.click(button("Create site"));
    expect(currentStep()).toBe("Done");
    expect(screen.getByRole("dialog").className).toBe(before);

    const command = [
      "adh sites data put -E eco-1 team-notes content --markdown <<'EOF'",
      "# <heading>",
      "",
      "<your Markdown>",
      "EOF",
    ].join("\n");
    const snippets = [...document.querySelectorAll('[data-slot="code-snippet"]')] as HTMLElement[];
    expect(snippets.length).toBeGreaterThanOrEqual(2);
    for (const snippet of snippets) {
      expect(snippet.closest('[data-slot="dialog-body"]')).not.toBeNull();
      expect(snippet.querySelector("pre")).toHaveClass("whitespace-pre-wrap");
      expect(snippet.querySelector("pre")).not.toHaveClass("overflow-x-auto");
      expect(snippet.querySelector("code")!.textContent).not.toContain("\\n");
    }
    const data = snippets.find((s) => s.querySelector("code")!.textContent!.startsWith("adh sites data put"))!;
    expect(data.querySelector("code")!.textContent).toBe(command);
    fireEvent.click(within(data).getByRole("button", { name: "Copy code" }));
    await vi.waitFor(() => expect(writeText).toHaveBeenCalledWith(command));
  });

  it("opens on Name with the template chosen", () => {
    renderWizard({ initialTemplateKey: "run-monitor" });
    expect(currentStep()).toBe("Name");
    expect(trackLabels()).toEqual(["Starting point", "Name", "Access and lifespan", "Done"]);
  });

  it("shows Arrange for Custom, checks the layout, and sends the document only", async () => {
    renderWizard({ initialTemplateKey: "custom" });
    enterTitle("My page");
    fireEvent.click(button("Next"));

    expect(currentStep()).toBe("Arrange");
    expect(button("Next")).toBeDisabled();
    const palette = within(screen.getByRole("region", { name: "Elements" }));
    fireEvent.click(palette.getByRole("button", { name: "Title" }));
    expect(button("Next")).toBeEnabled();
    fireEvent.click(button("Next"));

    await vi.waitFor(() => expect(currentStep()).toBe("Access and lifespan"));
    expect(hooks.validate).toHaveBeenCalledWith("eco-1", expect.objectContaining({ root: ["title-1"] }));

    fireEvent.click(button("Create site"));
    const body = hooks.create.mutate.mock.calls[0]![0] as AdhManagedSiteCreate;
    expect(body.document).toEqual(expect.objectContaining({ root: ["title-1"] }));
    expect(body).not.toHaveProperty("templateKey");
  });

  // Review fix f2: Arrange is read-only while the layout is checked, so the document created is
  // the one that was checked.
  it("holds Arrange read-only while the layout is checked and creates the checked document", async () => {
    let finishCheck: (result: { valid: boolean }) => void = () => {};
    hooks.validate.mockReturnValue(
      new Promise<{ valid: boolean }>((resolve) => {
        finishCheck = resolve;
      }),
    );
    renderWizard({ initialTemplateKey: "custom" });
    enterTitle("My page");
    fireEvent.click(button("Next"));
    const palette = within(screen.getByRole("region", { name: "Elements" }));
    fireEvent.click(palette.getByRole("button", { name: "Title" }));
    fireEvent.click(button("Next"));

    expect(currentStep()).toBe("Arrange");
    expect(button("Checking…")).toBeDisabled();
    // The wizard is a Dialog, which portals to document.body, so the arranger's fieldset is not
    // inside the render container: find it as the fieldset that holds the arranger's palette.
    const arranger = screen.getByRole("region", { name: "Elements" }).closest("fieldset");
    expect(arranger).not.toBeNull();
    expect(arranger!.getAttribute("aria-busy")).toBe("true");
    expect(palette.getByRole("button", { name: "Card" })).toBeDisabled();
    expect(screen.getByRole("button", { name: "Remove Title" })).toBeDisabled();
    fireEvent.click(palette.getByRole("button", { name: "Card" }));
    fireEvent.click(screen.getByRole("button", { name: "Remove Title" }));

    await act(async () => {
      finishCheck({ valid: true });
    });
    await vi.waitFor(() => expect(currentStep()).toBe("Access and lifespan"));
    expect(hooks.validate).toHaveBeenCalledWith("eco-1", expect.objectContaining({ root: ["title-1"] }));

    fireEvent.click(button("Create site"));
    const body = hooks.create.mutate.mock.calls[0]![0] as AdhManagedSiteCreate;
    expect(body.document).toEqual(expect.objectContaining({ root: ["title-1"] }));
    expect(Object.keys((body.document as { elements: object }).elements)).toEqual(["title-1"]);
  });

  // Review finding f5: the check is busy for the whole dialog, so Back and Cancel cannot move the
  // wizard while it runs, and its result cannot jump forward from another step.
  it("holds Back and Cancel while the layout is checked", async () => {
    let finishCheck: (result: { valid: boolean }) => void = () => {};
    hooks.validate.mockReturnValue(
      new Promise<{ valid: boolean }>((resolve) => {
        finishCheck = resolve;
      }),
    );
    renderWizard({ initialTemplateKey: "custom" });
    enterTitle("My page");
    fireEvent.click(button("Next"));
    fireEvent.click(within(screen.getByRole("region", { name: "Elements" })).getByRole("button", { name: "Title" }));
    fireEvent.click(button("Next"));

    expect(button("Back")).toBeDisabled();
    expect(button("Cancel")).toBeDisabled();
    fireEvent.click(button("Back"));
    expect(currentStep()).toBe("Arrange");

    await act(async () => {
      finishCheck({ valid: true });
    });
    await vi.waitFor(() => expect(currentStep()).toBe("Access and lifespan"));
    expect(button("Back")).toBeEnabled();
  });

  it("stays on Arrange and names the element when the layout is invalid", async () => {
    hooks.validate.mockResolvedValue({
      valid: false,
      errors: [{ pointer: "/elements/title-1/props/text", code: "missing_prop", message: "text is required" }],
    });
    renderWizard({ initialTemplateKey: "custom" });
    enterTitle("My page");
    fireEvent.click(button("Next"));
    fireEvent.click(within(screen.getByRole("region", { name: "Elements" })).getByRole("button", { name: "Title" }));
    fireEvent.click(button("Next"));

    expect(await screen.findByText("text is required")).toBeInTheDocument();
    expect(screen.getByText("Title (title-1):")).toBeInTheDocument();
    expect(footerError()).toHaveTextContent("The page can't be saved yet:");
    expect(currentStep()).toBe("Arrange");
  });

  it("shows a failed check above the footer", async () => {
    hooks.validate.mockRejectedValue(new Error(""));
    renderWizard({ initialTemplateKey: "custom" });
    enterTitle("My page");
    fireEvent.click(button("Next"));
    fireEvent.click(within(screen.getByRole("region", { name: "Elements" })).getByRole("button", { name: "Title" }));
    fireEvent.click(button("Next"));
    await vi.waitFor(() => expect(footerError()).toHaveTextContent("Couldn't check the layout."));
    expect(currentStep()).toBe("Arrange");
  });

  it("disables Next when the slug is taken", () => {
    renderWizard({ initialTemplateKey: "progress", takenSlugs: ["narratives-run"] });
    enterTitle("Narratives run");
    expect(screen.getByText("A site already uses that address.")).toBeInTheDocument();
    expect(button("Next")).toBeDisabled();
  });

  it("stays on Access with the error above the footer on a 409 slug_taken, and marks the slug on Name", () => {
    hooks.create.mutate.mockImplementation((_body: AdhManagedSiteCreate, opts?: MutateOptions) => {
      opts?.onError?.(Object.assign(new Error("Slug taken"), { code: "slug_taken", status: 409 }));
    });
    renderWizard({ initialTemplateKey: "progress" });
    enterTitle("Narratives run");
    fireEvent.click(button("Next"));
    fireEvent.click(button("Create site"));

    expect(currentStep()).toBe("Access and lifespan");
    expect(footerError()).toHaveTextContent(
      "The site was not created: the slug narratives-run was taken a moment ago. Go back to Name and choose another.",
    );
    // The refused slug is not sent again.
    expect(button("Create site")).toBeDisabled();
    fireEvent.click(button("Create site"));
    expect(hooks.create.mutate).toHaveBeenCalledTimes(1);

    fireEvent.click(button("Back"));
    expect(currentStep()).toBe("Name");
    expect(screen.getByText("A site already uses that address.")).toBeInTheDocument();
    expect(button("Next")).toBeDisabled();

    // A new slug returns to Access with no word of the old one, and Create site armed.
    fireEvent.change(screen.getByLabelText("Slug"), { target: { value: "narratives-run-2" } });
    fireEvent.click(button("Next"));
    expect(currentStep()).toBe("Access and lifespan");
    expect(footerError()).toBeNull();
    expect(button("Create site")).toBeEnabled();
  });

  it("shows any other failed create's message above the footer, with every choice kept", () => {
    hooks.create.mutate.mockImplementation((_body: AdhManagedSiteCreate, opts?: MutateOptions) => {
      opts?.onError?.(new Error("The hub is unavailable."));
    });
    renderWizard({ initialTemplateKey: "progress" });
    enterTitle("Narratives run");
    fireEvent.click(button("Next"));
    fireEvent.click(button("Create site"));
    expect(currentStep()).toBe("Access and lifespan");
    expect(footerError()).toHaveTextContent("The hub is unavailable.");
    fireEvent.click(button("Back"));
    expect(screen.getByLabelText("Title")).toHaveValue("Narratives run");
  });

  // Review fix f6: leaving by the host's Back or breadcrumb asks first, through the rail exit
  // guard, while something has been entered and no site has been created.
  it("registers a dirty rail exit guard only while something is entered and nothing is created", () => {
    const lastGuard = () => {
      const call = hooks.railExitGuard.mock.calls.at(-1);
      if (!call) throw new Error("useRailExitGuard was not called");
      return call[0] as { isDirty: () => boolean } | null;
    };

    renderWizard({ initialTemplateKey: "progress" });
    expect(hooks.railExitGuard).toHaveBeenCalled();
    for (const [guard] of hooks.railExitGuard.mock.calls) expect(guard).toBeNull();

    enterTitle("Narratives run");
    const guard = lastGuard();
    expect(guard).not.toBeNull();
    expect(guard!.isDirty()).toBe(true);

    fireEvent.click(button("Next"));
    expect(lastGuard()).not.toBeNull();
    fireEvent.click(button("Create site"));

    expect(currentStep()).toBe("Done");
    expect(lastGuard()).toBeNull();
  });

  it("asks before closing when something was entered", () => {
    renderWizard({ initialTemplateKey: "progress" });
    enterTitle("Narratives run");
    fireEvent.click(button("Back"));
    fireEvent.click(button("Cancel"));
    expect(onClose).not.toHaveBeenCalled();
    expect(screen.getByText("The new site has not been created.")).toBeInTheDocument();
    fireEvent.click(button("Discard"));
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it("closes at once when nothing was entered", () => {
    renderWizard();
    fireEvent.click(button("Cancel"));
    expect(onClose).toHaveBeenCalledTimes(1);
  });
});

// The Done step's address: never a half-built one.
describe("createdSiteUrl", () => {
  const origin = "https://hub.test";
  const site = created({ title: "Docs", slug: "docs" } as AdhManagedSiteCreate);

  it("is the address the backend answered, whatever handle the scope has", () => {
    expect(createdSiteUrl(origin, site, "other")).toBe("https://hub.test/acme-docs/sites/docs");
    expect(createdSiteUrl(origin, site, undefined)).toBe("https://hub.test/acme-docs/sites/docs");
  });

  it("is made from the ecosystem's handle when the backend named no address", () => {
    expect(createdSiteUrl(origin, { ...site, address: null }, "acme-docs")).toBe(
      "https://hub.test/acme-docs/sites/docs",
    );
  });

  it("is null, never `//sites/<slug>`, when neither is known", () => {
    expect(createdSiteUrl(origin, { ...site, address: null }, undefined)).toBeNull();
    expect(createdSiteUrl(origin, { ...site, address: undefined }, "")).toBeNull();
  });
});
