// @vitest-environment jsdom
//
// 22.7(e): a persona somebody runs and does not control. It is in the hub's list and opens, with its prompt,
// voice, character and examples to read, in a view with nothing to type in and nothing to save. The data client is the
// mocked boundary; the two leaf panels are stubs, and the rail and the runner's view run for real.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen, waitFor } from "@testing-library/react";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/personas", () => ({
  api: { personas: { list: vi.fn(), runnable: vi.fn(), runnableOne: vi.fn(), create: vi.fn(), update: vi.fn() } },
}));
vi.mock("./PersonaEditor", () => ({
  PersonaEditor: ({ persona }: { persona: { id: string } }) => (
    <div data-testid="persona-editor" data-persona-id={persona.id} />
  ),
}));
vi.mock("./AbilitiesPanel", () => ({
  AbilitiesPanel: ({ personaId, readOnly }: { personaId: string; readOnly?: boolean }) => (
    <div data-testid="abilities" data-persona-id={personaId} data-read-only={String(readOnly ?? false)} />
  ),
}));
vi.mock("@adh-sdk/ai-settings", () => ({
  PERSONA_SERVICES_CACHE_KEY: "persona-services",
  useUserServices: () => ({ items: [], error: null, reload: vi.fn() }),
}));

import { RailHostBoundary } from "@adh-sdk/resource";
import { ToolkitQueryProvider, getToolkitQueryClient } from "@adh-sdk/data/query";
import { api, type Persona, type RunnablePersona } from "@adh-sdk/data/personas";
import { PersonasSection } from "./PersonasSection";

const MINE = { id: "p1", name: "Bob", slug: "bob", modelPrompt: "You are Bob." } as unknown as Persona;
const RUN: RunnablePersona = {
  id: "p2",
  name: "Ada",
  slug: "ada",
  description: "Counts things.",
  visibility: "private",
  avatarAttachmentId: null,
  ownerKind: "organization",
  ownerId: "o1",
  sharedBy: null,
  sharedByName: null,
  createdAt: "2026-12-26T00:00:00Z",
  updatedAt: "2026-12-26T00:00:00Z",
};

function open(personaId?: string, subtab?: string) {
  return render(
    <ToolkitQueryProvider>
      <RailHostBoundary>
        <PersonasSection
          workspaceSlug="acme"
          urlSelection={{ personaId, subtab, onSelectPersona: vi.fn(), onSelectSubtab: vi.fn() }}
        />
      </RailHostBoundary>
    </ToolkitQueryProvider>,
  );
}

/** Nothing on the page changes the persona: no editor, no text field but the list's search, no Save. */
function readOnly() {
  expect(screen.queryByTestId("persona-editor")).toBeNull();
  expect(screen.queryByRole("button", { name: "Save" })).toBeNull();
  expect(
    screen.queryByRole("textbox", { name: /purpose|prompt|voice|character|examples|name|slug|description/i }),
  ).toBeNull();
}

beforeEach(() => {
  vi.clearAllMocks();
  getToolkitQueryClient().clear();
  vi.mocked(api.personas.list).mockResolvedValue([MINE]);
  vi.mocked(api.personas.runnable).mockResolvedValue([RUN]);
  vi.mocked(api.personas.runnableOne).mockResolvedValue({
    ...RUN,
    modelPrompt: "You are Ada.\nCount.",
    character: "Precise.",
    voice: null,
    examples: "Q: 1+1\nA: 2",
  });
});
afterEach(cleanup);

describe("22.7(e) a persona the person runs and does not control", () => {
  it("is in the list beside the ones they control, asked for the same workspace", async () => {
    open();
    expect((await screen.findAllByText("Ada")).length).toBeGreaterThan(0);
    expect(screen.getAllByText("Bob").length).toBeGreaterThan(0);
    expect(api.personas.runnable).toHaveBeenCalledWith({ workspace: "acme" });
  });

  it("opens to read, whichever topic is open: no field to type in, no Save, and none of what only its controllers see", async () => {
    open("p2", "identity");
    expect(await screen.findByText("Counts things.")).not.toBeNull();
    readOnly();
    for (const facet of ["Memory", "LLM Settings", "Permissions", "Access"]) {
      expect(screen.queryByText(facet), facet).toBeNull();
    }
    expect(api.personas.update).not.toHaveBeenCalled();
  });

  it("shows its prompt, and its character, voice and examples, read when it is opened and as they were written", async () => {
    open("p2", "purpose");
    const prompt = await screen.findByText(/You are Ada\./);
    expect(prompt.textContent).toBe("You are Ada.\nCount.");
    expect(api.personas.runnableOne).toHaveBeenCalledWith("p2");
    readOnly();
    cleanup();
    open("p2", "personality");
    expect(await screen.findByText("Precise.")).not.toBeNull();
    expect(screen.getByText(/Q: 1\+1/)).not.toBeNull();
    expect(screen.getByText("None")).not.toBeNull(); // no voice
    readOnly();
  });

  it("a prompt that could not be read says so, and is not shown as empty", async () => {
    vi.mocked(api.personas.runnableOne).mockRejectedValue(new Error("404 Not Found"));
    open("p2", "purpose");
    expect(await screen.findByText(/404 Not Found/, {}, { timeout: 10_000 })).not.toBeNull();
    expect(screen.queryByText("None")).toBeNull();
  }, 15_000);

  it("the list alone reads no prompt", async () => {
    open();
    await screen.findAllByText("Ada");
    expect(api.personas.runnableOne).not.toHaveBeenCalled();
  });

  it("22.5(a) shows its abilities to read, and says who changes them", async () => {
    open("p2", "abilities");
    const { personaId, readOnly: locked } = (await screen.findByTestId("abilities")).dataset;
    expect({ personaId, locked }).toEqual({ personaId: "p2", locked: "true" });
    cleanup();
    open("p2", "identity");
    expect(await screen.findByText(/You can run this persona and see its abilities\./)).not.toBeNull();
  });

  it("one another person shares is in their own workspace's list, marked with whose it is, and a direct link opens it", async () => {
    vi.mocked(api.personas.runnable).mockResolvedValue([
      { ...RUN, ownerKind: "customer", ownerId: "u9", sharedBy: "olive", sharedByName: "Olive O" },
    ]);
    open();
    expect((await screen.findAllByText("Shared by Olive O")).length).toBeGreaterThan(0);
    // Theirs are not marked, and it is there once.
    expect(screen.getAllByText("bob").length).toBeGreaterThan(0);
    expect(screen.getAllByText("Shared by Olive O")).toHaveLength(screen.getAllByText("Ada").length);
    cleanup();
    open("p2", "identity");
    expect(await screen.findByText("Olive O (olive)")).not.toBeNull();
    readOnly();
  });

  it("one that is in neither list opens nothing", async () => {
    open("p9", "identity");
    await screen.findAllByText("Ada");
    expect(screen.queryByText("Counts things.")).toBeNull();
    expect(screen.queryByTestId("persona-editor")).toBeNull();
    expect(api.personas.runnableOne).not.toHaveBeenCalled();
  });

  it("one they control opens the editor, though both lists should name it", async () => {
    vi.mocked(api.personas.runnable).mockResolvedValue([{ ...RUN, id: "p1", name: "Bob" }]);
    open("p1");
    expect((await screen.findByTestId("persona-editor")).dataset.personaId).toBe("p1");
    await waitFor(() => expect(api.personas.runnable).toHaveBeenCalled());
  });

  it("a link to one waits for the second list instead of showing nothing open", async () => {
    let land: (rows: RunnablePersona[]) => void = () => {};
    vi.mocked(api.personas.runnable).mockReturnValue(new Promise((r) => (land = r)));
    open("p2", "identity");
    await waitFor(() => expect(api.personas.list).toHaveBeenCalled());
    expect((await screen.findAllByText("Loading…")).length).toBeGreaterThan(0);
    land([RUN]);
    expect(await screen.findByText("Counts things.")).not.toBeNull();
  });
});
