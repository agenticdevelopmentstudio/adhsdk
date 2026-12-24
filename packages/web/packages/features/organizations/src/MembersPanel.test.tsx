// @vitest-environment jsdom
//
// WHO THE ROSTER SHOWS AS AN ADMIN IS THE BACKEND'S ANSWER, NEVER A ROLE ON A TEAM.
//
// An organization is administered by whoever holds its Admin role, directly or through one of its
// teams, or owns it; `isAdmin` on a roster row is that answer (tenant isolation phase 13). The panel
// draws a fixed "Admin" for them and a live role selector for everyone else, when the viewer may
// manage access at all, which it learns from the admin-gated assignments read. One admin keeps the
// selector: the person who holds the Admin role by their own assignment, or nobody could take it back.
import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import { render, screen, cleanup, fireEvent, waitFor } from "@testing-library/react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";

const { listMembers, listRoles, listAssignments, putAssignment, deleteAssignment } = vi.hoisted(
  () => ({
    listMembers: vi.fn(),
    listRoles: vi.fn(),
    listAssignments: vi.fn(),
    putAssignment: vi.fn(),
    deleteAssignment: vi.fn(),
  }),
);
vi.mock("@adh-sdk/data/organizations", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/organizations")>()),
  workspaceMembersApi: { list: listMembers },
}));
vi.mock("@adh-sdk/data/access", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/access")>()),
  accessApi: { listRoles, listAssignments, putAssignment, deleteAssignment },
}));

import { MembersPanel } from "./MembersPanel";

const role = (id: string, slug: string, name: string, defaultFor = "") => ({
  id,
  slug,
  name,
  description: "",
  isSystem: true,
  defaultFor,
  grants: [],
});
const ROLES = [role("r-admin", "admin", "Admin"), role("r-user", "user", "User", "customer")];

const member = (userId: string, isAdmin: boolean) => ({
  userId,
  email: `${userId}@example.test`,
  displayName: userId,
  isAdmin,
  addedAt: "2026-01-01",
});
const assignment = (id: string, subjectId: string, roleId: string) => ({
  id,
  subjectKind: "customer",
  subjectId,
  scopeFeature: "",
  scopeItemId: "",
  roleId,
  roleSlug: ROLES.find((r) => r.id === roleId)!.slug,
});

function renderPanel() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <MembersPanel workspaceSlug="acme" workspaceType="organization" />
    </QueryClientProvider>,
  );
}

const selectorFor = (name: string) =>
  screen.queryByRole("combobox", { name: `Workspace role for ${name}` }) as HTMLSelectElement | null;

beforeEach(() => {
  listMembers.mockResolvedValue({
    members: [
      member("through-team", true),
      member("by-assignment", true),
      // An `admin` of one of the org's teams who does not hold the org's Admin role: the backend
      // says they are no admin of the org, and nothing on the row says otherwise.
      member("team-admin", false),
    ],
  });
  listRoles.mockResolvedValue(ROLES);
  listAssignments.mockResolvedValue({ assignments: [assignment("a-1", "by-assignment", "r-admin")] });
  putAssignment.mockResolvedValue({});
  deleteAssignment.mockResolvedValue(undefined);
});
afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});

describe("MembersPanel: who administers the organization", () => {
  it("draws an admin the backend names as Admin, and a team admin without the role as a member with a role to set", async () => {
    renderPanel();
    await waitFor(() => expect(selectorFor("team-admin")).not.toBeNull());
    expect(selectorFor("team-admin")!.value).toBe("");
    // The admin through a team has no assignment of their own to change.
    expect(selectorFor("through-team")).toBeNull();
    expect(screen.getAllByText("Admin", { selector: "span" })).toHaveLength(1);
  });

  it("keeps the selector for an admin by their own assignment, and takes the role back through it", async () => {
    renderPanel();
    await waitFor(() => expect(selectorFor("by-assignment")).not.toBeNull());
    const select = selectorFor("by-assignment")!;
    expect(select.value).toBe("r-admin");
    const readsBefore = listMembers.mock.calls.length;
    fireEvent.change(select, { target: { value: "" } });
    await waitFor(() => expect(deleteAssignment).toHaveBeenCalledWith("acme", "a-1"));
    // The roster is read again: the change can move `isAdmin`.
    await waitFor(() => expect(listMembers.mock.calls.length).toBeGreaterThan(readsBefore));
  });

  it("shows a holder of the role who is on no team, and takes it back, which takes them off the roster", async () => {
    // The backend sends the same fields for them; `addedAt` is when they were given the role.
    const others = [member("through-team", true)];
    listMembers.mockResolvedValue({ members: [...others, member("on-no-team", true)] });
    listAssignments.mockResolvedValue({ assignments: [assignment("a-2", "on-no-team", "r-admin")] });
    renderPanel();
    await waitFor(() => expect(selectorFor("on-no-team")).not.toBeNull());
    expect(selectorFor("on-no-team")!.value).toBe("r-admin");
    listMembers.mockResolvedValue({ members: others });
    fireEvent.change(selectorFor("on-no-team")!, { target: { value: "" } });
    await waitFor(() => expect(deleteAssignment).toHaveBeenCalledWith("acme", "a-2"));
    await waitFor(() => expect(selectorFor("on-no-team")).toBeNull());
    expect(screen.queryByText("on-no-team")).toBeNull();
  });

  it("gives the Admin role to a member through the backend, and shows its refusal", async () => {
    putAssignment.mockRejectedValue(
      new Error("only a workspace admin may grant an admin assignment"),
    );
    renderPanel();
    await waitFor(() => expect(selectorFor("team-admin")).not.toBeNull());
    fireEvent.change(selectorFor("team-admin")!, { target: { value: "r-admin" } });
    await waitFor(() =>
      expect(putAssignment).toHaveBeenCalledWith("acme", {
        subjectKind: "customer",
        subjectId: "team-admin",
        roleId: "r-admin",
      }),
    );
    expect(
      await screen.findByText("only a workspace admin may grant an admin assignment"),
    ).toBeTruthy();
  });

  it("shows the last-admin refusal when the only admin's role is taken away", async () => {
    deleteAssignment.mockRejectedValue(
      new Error("cannot remove the last admin of an organization"),
    );
    renderPanel();
    await waitFor(() => expect(selectorFor("by-assignment")).not.toBeNull());
    fireEvent.change(selectorFor("by-assignment")!, { target: { value: "" } });
    expect(
      await screen.findByText("cannot remove the last admin of an organization"),
    ).toBeTruthy();
  });

  it("offers no selector at all to a viewer the backend refuses the assignments, whatever their team role", async () => {
    listAssignments.mockRejectedValue(new Error("requires manage-access (M) at this scope"));
    renderPanel();
    await waitFor(() => expect(screen.getAllByText("Admin", { selector: "span" })).toHaveLength(2));
    expect(screen.queryAllByRole("combobox")).toEqual([]);
    expect(screen.getAllByText("Member", { selector: "span" })).toHaveLength(1);
  });
});
