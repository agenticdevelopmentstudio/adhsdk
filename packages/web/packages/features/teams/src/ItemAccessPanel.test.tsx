// @vitest-environment jsdom
//
// Component test for ItemAccessPanel — the per-item share panel. This package's
// vitest config is jsdom (see vitest.config.ts) and drives React with
// @testing-library/react. Only the data boundary (@adh-sdk/data/access) and
// the host-injected subjectsDirectory are mocked, so the mode row, assignment rows +
// role selects, add flow, the M-gate quiet state, and the explainer are exercised —
// not the transport. Unlike TeamMembersPane the panel publishes NO stack level (it
// renders inline), so no Rail/RailHost harness is needed.
import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import { render, screen, fireEvent, waitFor, cleanup } from "@testing-library/react";

vi.mock("@adh-sdk/data/access", () => ({
  accessApi: {
    listAssignments: vi.fn(),
    listRoles: vi.fn(),
    putAssignment: vi.fn(),
    deleteAssignment: vi.fn(),
    restrictItem: vi.fn(),
    restoreItem: vi.fn(),
    effective: vi.fn(),
  },
}));

import { ItemAccessPanel, type AccessSubject } from "./ItemAccessPanel";
import {
  accessApi,
  type AccessAssignmentRow,
  type AccessRoleRow,
  type EffectiveAccessRow,
} from "@adh-sdk/data/access";

const listAssignments = vi.mocked(accessApi.listAssignments);
const listRoles = vi.mocked(accessApi.listRoles);
const putAssignment = vi.mocked(accessApi.putAssignment);
const restrictItem = vi.mocked(accessApi.restrictItem);
const effective = vi.mocked(accessApi.effective);

const ROLES: AccessRoleRow[] = [
  { id: "role-user", slug: "user", name: "User", description: "", isSystem: true, defaultFor: "customer", grants: [] },
  { id: "role-reviewer", slug: "reviewer", name: "Reviewer", description: "", isSystem: false, defaultFor: "", grants: [] },
];

const ASSIGN_CUSTOMER: AccessAssignmentRow = {
  id: "a1",
  subjectKind: "customer",
  subjectId: "c1",
  scopeFeature: "projects",
  scopeItemId: "item-1",
  roleId: "role-user",
  roleName: "User",
  roleSlug: "user",
};

const DIR: AccessSubject[] = [
  { kind: "customer", id: "c1", label: "Ada Lovelace" },
  { kind: "persona", id: "p1", label: "Bitbag" },
  { kind: "team", id: "t1", label: "Platform" },
];

// The host directory seam — a fresh clone per call so tests can't mutate the fixture.
const directory = () => Promise.resolve(structuredClone(DIR));

function renderPanel(feature = "projects") {
  return render(
    <ItemAccessPanel
      workspaceSlug="ws"
      feature={feature}
      itemId="item-1"
      itemLabel="Apollo"
      subjectsDirectory={directory}
    />,
  );
}

beforeEach(() => {
  vi.clearAllMocks();
  listAssignments.mockResolvedValue({ assignments: [], restricted: false });
  listRoles.mockResolvedValue(structuredClone(ROLES));
  putAssignment.mockResolvedValue(structuredClone(ASSIGN_CUSTOMER));
  restrictItem.mockResolvedValue(undefined);
  effective.mockResolvedValue({
    itemVerbs: "",
    subitemVerbs: "",
    restricted: false,
    decidedBy: {},
  } as EffectiveAccessRow);
});

// This package's vitest config has no global afterEach, so RTL's auto-cleanup never
// registers — tear down each render explicitly (mirrors TeamMembersPane.test).
afterEach(cleanup);

describe("ItemAccessPanel", () => {
  it("renders the inherited mode and restricts the item on flip", async () => {
    renderPanel();

    expect(await screen.findByText(/Inherited from workspace/i)).not.toBeNull();
    // The flip button restricts (only its explicit list will apply thereafter).
    fireEvent.click(screen.getByRole("button", { name: "Restrict" }));
    await waitFor(() => expect(restrictItem).toHaveBeenCalledWith("ws", "projects", "item-1"));
  });

  it("renders an assignment with a role select bound to its current role", async () => {
    listAssignments.mockResolvedValue({
      assignments: [structuredClone(ASSIGN_CUSTOMER)],
      restricted: true,
    });
    renderPanel();

    // Restricted mode surfaces the "only people listed here" copy.
    expect(await screen.findByText(/only people listed here/i)).not.toBeNull();
    // The row: subject label + a customer icon + a role select showing its role.
    const row = (await screen.findByText("Ada Lovelace")).closest("li");
    expect(row?.querySelector(".lucide-user-round")).not.toBeNull();
    const select = (await screen.findByLabelText(/role for ada/i)) as HTMLSelectElement;
    expect(select.value).toBe("role-user");
  });

  it("shares the item with a not-yet-listed subject", async () => {
    listAssignments.mockResolvedValue({ assignments: [], restricted: false });
    renderPanel();

    fireEvent.change(await screen.findByLabelText(/choose someone/i), {
      target: { value: "persona:p1" },
    });
    fireEvent.change(screen.getByLabelText(/role to grant/i), {
      target: { value: "role-reviewer" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Share" }));

    await waitFor(() =>
      expect(putAssignment).toHaveBeenCalledWith("ws", {
        subjectKind: "persona",
        subjectId: "p1",
        feature: "projects",
        itemId: "item-1",
        roleId: "role-reviewer",
      }),
    );
  });

  it("shows a quiet no-access state when the list is M-gated (403)", async () => {
    listAssignments.mockRejectedValue(Object.assign(new Error("forbidden"), { status: 403 }));
    renderPanel();

    expect(await screen.findByText(/manage access for this item/i)).not.toBeNull();
    // No management chrome leaks through the quiet state.
    expect(screen.queryByText(/Inherited from workspace/i)).toBeNull();
    expect(screen.queryByRole("button", { name: "Restrict" })).toBeNull();
  });

  it("explains a subject's effective verbs with per-verb provenance", async () => {
    listAssignments.mockResolvedValue({
      assignments: [structuredClone(ASSIGN_CUSTOMER)],
      restricted: false,
    });
    effective.mockResolvedValue({
      itemVerbs: "R,U",
      subitemVerbs: "R",
      restricted: false,
      decidedBy: {
        R: { kind: "grant", roleSlug: "user", via: "default" },
        U: { kind: "grant", roleSlug: "reviewer", via: "direct", scopeItemId: "item-1" },
        "sub:R": { kind: "grant", roleSlug: "user", via: "default" },
      },
    });
    renderPanel();

    // Clicking the subject label opens the "Why" panel for that subject.
    fireEvent.click(await screen.findByRole("button", { name: "Ada Lovelace" }));

    expect(await screen.findByText(/via user \(default role\)/i)).not.toBeNull();
    expect(screen.getByText(/direct grant on this item \(reviewer\)/i)).not.toBeNull();
    await waitFor(() =>
      expect(effective).toHaveBeenCalledWith("ws", {
        feature: "projects",
        subjectKind: "customer",
        subjectId: "c1",
        itemId: "item-1",
      }),
    );
  });
});

describe("ItemAccessPanel on a persona: who may run it (tenant isolation phase 22)", () => {
  const RUNNER_ROLE: AccessRoleRow = {
    id: "role-runner",
    // A role of the workspace's own has the slug, so the system one took the next. The panel offers
    // roles by id and name and never looks one up by its slug.
    slug: "persona-runner-2",
    name: "Persona runner",
    description: "",
    isSystem: true,
    defaultFor: "",
    grants: [{ feature: "personas", itemVerbs: "R,X", subitemVerbs: "" }],
  };
  const answer = (over: Partial<EffectiveAccessRow>): EffectiveAccessRow => ({
    itemVerbs: "",
    subitemVerbs: "",
    restricted: false,
    decidedBy: {},
    ...over,
  });
  const ask = async (row: EffectiveAccessRow) => {
    effective.mockResolvedValue(row);
    renderPanel("personas");
    const picker = await screen.findByLabelText("Choose someone to ask about");
    await waitFor(() => expect(picker.querySelectorAll("option").length).toBeGreaterThan(1));
    fireEvent.change(picker, { target: { value: "customer:c1" } });
  };

  it("22.7(b) offers Persona runner among the roles it gives, whatever its slug", async () => {
    listRoles.mockResolvedValue([...structuredClone(ROLES), RUNNER_ROLE]);
    renderPanel("personas");
    fireEvent.change(await screen.findByLabelText("Choose someone to share with"), {
      target: { value: "customer:c1" },
    });
    const roles = screen.getByLabelText(/role to grant/i) as HTMLSelectElement;
    expect([...roles.options].map((o) => o.text)).toContain("Persona runner");
    fireEvent.change(roles, { target: { value: "role-runner" } });
    fireEvent.click(screen.getByRole("button", { name: "Share" }));
    await waitFor(() =>
      expect(putAssignment).toHaveBeenCalledWith("ws", {
        subjectKind: "customer",
        subjectId: "c1",
        feature: "personas",
        itemId: "item-1",
        roleId: "role-runner",
      }),
    );
  });

  it.each([
    ["owner", null, /they own it/i],
    ["administrator", null, /administer the organization that owns it/i],
    ["direct", "Persona runner", /on its list, as Persona runner/i],
    ["team", "Persona runner", /a team they are on is on its list, as Persona runner/i],
    ["workspace", "Persona runner", /Persona runner is given for the whole workspace/i],
    ["default", "Everyone", /Everyone, the role every member has, gives Run/i],
  ] as const)("22.7(b) says why somebody may run it: %s", async (why, role, text) => {
    await ask(answer({ itemVerbs: "R,X", run: { runs: true, why, role } }));
    expect(await screen.findByText("May run this persona.")).not.toBeNull();
    expect(screen.getByText(text)).not.toBeNull();
  });

  it.each([
    ["none", null, "", /nothing gives them Run/i],
    // They read, change and manage it: the verbs are there, and none is Run.
    ["none", null, "R,U,D,M", /changing or managing the persona does not/i],
    ["left", "Persona runner", "R,X", /not in the organization/i],
    ["restricted", "Persona runner", "", /this persona is restricted to its list/i],
  ] as const)("22.7(b) says why somebody may not: %s (%s, %s)", async (why, role, itemVerbs, text) => {
    await ask(answer({ itemVerbs, run: { runs: false, why, role } }));
    expect(await screen.findByText("May not run this persona.")).not.toBeNull();
    expect(screen.getByText(text)).not.toBeNull();
  });

  it("22.7(b) explains it on the row of somebody on the list too", async () => {
    listAssignments.mockResolvedValue({
      assignments: [{ ...structuredClone(ASSIGN_CUSTOMER), scopeFeature: "personas" }],
      restricted: false,
    });
    effective.mockResolvedValue(
      answer({
        itemVerbs: "R,X",
        decidedBy: { X: { kind: "grant", roleSlug: "persona-runner", via: "direct", scopeItemId: "item-1" } },
        run: { runs: true, why: "direct", role: "Persona runner" },
      }),
    );
    renderPanel("personas");
    fireEvent.click(await screen.findByRole("button", { name: "Ada Lovelace" }));
    expect(await screen.findByText("May run this persona.")).not.toBeNull();
  });

  describe("in a personal workspace, which has no members to choose from", () => {
    const onList = (): AccessAssignmentRow => ({
      ...structuredClone(ASSIGN_CUSTOMER),
      id: "a9",
      subjectId: "c9",
      scopeFeature: "personas",
      subjectLabel: "Olive",
    });
    const personal = (rows: AccessAssignmentRow[] = [], subjects: AccessSubject[] = []) => {
      listAssignments.mockResolvedValue({ assignments: rows, restricted: false, addPeopleByKey: true });
      listRoles.mockResolvedValue([...structuredClone(ROLES), RUNNER_ROLE]);
      return render(
        <ItemAccessPanel
          workspaceSlug="ann"
          feature="personas"
          itemId="item-1"
          subjectsDirectory={() => Promise.resolve(subjects)}
        />,
      );
    };
    const add = async (key: string) => {
      fireEvent.change(await screen.findByLabelText("Handle or email of the person to add"), {
        target: { value: key },
      });
      fireEvent.change(screen.getByLabelText("Role for the person to add"), {
        target: { value: "role-runner" },
      });
      fireEvent.click(screen.getByRole("button", { name: "Add person" }));
    };

    it("22.7(b) its owner adds a person by exactly what they typed, a handle or an email", async () => {
      personal();
      await add("  bob@example.com ");
      await waitFor(() =>
        expect(putAssignment).toHaveBeenCalledWith("ann", {
          subjectKind: "customer",
          subjectKey: "bob@example.com",
          feature: "personas",
          itemId: "item-1",
          roleId: "role-runner",
        }),
      );
      // Typing asks nobody anything: the one call is the add.
      expect(putAssignment).toHaveBeenCalledTimes(1);
    });

    it("22.7(b) somebody who cannot be added is the backend's one answer, and what was typed stays", async () => {
      putAssignment.mockRejectedValue(new Error("nobody by that handle or email can be added"));
      personal();
      await add("nobody");
      expect(await screen.findByText("nobody by that handle or email can be added")).not.toBeNull();
      const field = screen.getByLabelText("Handle or email of the person to add") as HTMLInputElement;
      expect(field.value).toBe("nobody");
    });

    it("22.7(b) names the people on the list, and asks about them", async () => {
      personal([onList()]);
      expect((await screen.findAllByText("Olive")).length).toBeGreaterThan(0);
      const picker = screen.getByLabelText("Choose someone to ask about") as HTMLSelectElement;
      expect([...picker.options].map((o) => o.text)).toEqual(["Choose someone…", "Olive"]);
      effective.mockResolvedValue(
        answer({ itemVerbs: "R,X", run: { runs: true, why: "direct", role: "Persona runner" } }),
      );
      fireEvent.change(picker, { target: { value: "customer:c9" } });
      expect(await screen.findByText("May run this persona.")).not.toBeNull();
    });

    it("22.7(b) still offers the teams they own", async () => {
      personal([], [{ kind: "team", id: "t1", label: "Platform" }]);
      const picker = (await screen.findByLabelText("Choose someone to share with")) as HTMLSelectElement;
      expect([...picker.options].map((o) => o.text)).toContain("Platform");
    });

    it("an organization's panel has no such field", async () => {
      renderPanel("personas");
      await screen.findByLabelText("Choose someone to share with");
      expect(screen.queryByLabelText("Handle or email of the person to add")).toBeNull();
    });
  });

  it("says nothing about running for another feature, or from a backend that does not say", async () => {
    await ask(answer({ itemVerbs: "R" }));
    await screen.findAllByText("R");
    expect(screen.queryByText(/run this persona\.$/i)).toBeNull();
    cleanup();
    renderPanel("projects");
    await screen.findByText(/Inherited from workspace/i);
    expect(screen.queryByLabelText("Choose someone to ask about")).toBeNull();
  });
});
