// @vitest-environment jsdom
//
// 22.7: a persona somebody runs and does not control. It is in the hub's list and opens, in a view that is
// given no prompt and can save nothing, so an empty prompt never reaches a field. The data client is the
// mocked boundary; the two leaf panels are stubs, and the rail and the runner's view run for real.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen, waitFor } from "@testing-library/react";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/personas", () => ({
  api: { personas: { list: vi.fn(), runnable: vi.fn(), create: vi.fn(), update: vi.fn() } },
}));
vi.mock("./PersonaEditor", () => ({
  PersonaEditor: ({ persona }: { persona: { id: string } }) => (
    <div data-testid="persona-editor" data-persona-id={persona.id} />
  ),
}));
vi.mock("./AbilitiesPanel", () => ({
  AbilitiesPanel: ({ personaId }: { personaId: string }) => (
    <div data-testid="abilities" data-persona-id={personaId} />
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

beforeEach(() => {
  vi.clearAllMocks();
  getToolkitQueryClient().clear();
  vi.mocked(api.personas.list).mockResolvedValue([MINE]);
  vi.mocked(api.personas.runnable).mockResolvedValue([RUN]);
});
afterEach(cleanup);

describe("22.7 a persona the person runs and does not control", () => {
  it("is in the list beside the ones they control, asked for the same workspace", async () => {
    open();
    expect((await screen.findAllByText("Ada")).length).toBeGreaterThan(0);
    expect(screen.getAllByText("Bob").length).toBeGreaterThan(0);
    expect(api.personas.runnable).toHaveBeenCalledWith({ workspace: "acme" });
  });

  it("opens to read, with no field to type in, no Save, and no word of a prompt but whose it is", async () => {
    open("p2", "identity");
    expect(await screen.findByText("Counts things.")).not.toBeNull();
    expect(screen.queryByTestId("persona-editor")).toBeNull();
    expect(screen.queryByRole("button", { name: "Save" })).toBeNull();
    expect(screen.queryByRole("textbox", { name: /purpose|prompt|name|slug|description/i })).toBeNull();
    for (const facet of ["Purpose", "Personality", "Memory", "LLM Settings", "Permissions", "Access"]) {
      expect(screen.queryByText(facet), facet).toBeNull();
    }
    expect(api.personas.update).not.toHaveBeenCalled();
  });

  it("has its abilities, which a runner sets", async () => {
    open("p2", "abilities");
    expect((await screen.findByTestId("abilities")).dataset.personaId).toBe("p2");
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
