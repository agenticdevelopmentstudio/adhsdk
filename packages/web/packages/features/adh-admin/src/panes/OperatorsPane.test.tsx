// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { AuthHttpError } from "@adh-sdk/auth/client";
import type { OperatorWire } from "@adh-sdk/adh-admin-api/admin";

const { authedJson, authedRequest } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
}));
// Only the network is replaced; the client maps the legacy answers itself.
vi.mock("@adh-sdk/auth/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth/client")>()),
  authedJson,
  authedRequest,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
// The signed-in operator, whose own row must offer no revoke.
const { selfUser } = vi.hoisted(() => ({ selfUser: { current: null as { id: string } | null } }));
vi.mock("@adh-sdk/auth", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/auth")>()),
  useOptionalAuth: () => (selfUser.current ? { user: selfUser.current } : null),
}));

import { OperatorsPane } from "./OperatorsPane";

const operator = (over: Partial<OperatorWire>): OperatorWire => ({
  id: "op-1",
  email: "root@example.com",
  name: "Root",
  createdAt: "2026-11-01T00:00:00.000Z",
  holdsAdmin: true,
  ...over,
});

const OPERATORS_URL = "/api/auth/capabilities/operators";

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  // The legacy operators route answers `{ operators }`; grant answers the new grant.
  authedJson.mockImplementation(async (url: string) =>
    url === OPERATORS_URL
      ? {
          operators: [
            operator({}),
            operator({ id: "op-2", email: "second@example.com", name: "Second", holdsAdmin: false }),
          ],
        }
      : {},
  );
  authedRequest.mockResolvedValue(undefined);
  selfUser.current = null;
});
afterEach(cleanup);

function mount() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <OperatorsPane />
    </QueryClientProvider>,
  );
}

describe("OperatorsPane", () => {
  it("lists each operator's email", async () => {
    mount();
    expect(await screen.findByText("root@example.com")).toBeTruthy();
    expect(screen.getByText("second@example.com")).toBeTruthy();
  });

  // The legacy route reads the body as `{ userId, capability }` and answers 204, so revoke is a request.
  it("revokes admin by posting the user and the capability to the revoke route", async () => {
    mount();
    fireEvent.click(await screen.findByRole("button", { name: "Revoke admin from root@example.com" }));
    expect(authedRequest).not.toHaveBeenCalled();
    fireEvent.click(await screen.findByRole("button", { name: "Revoke admin" }));
    await waitFor(() =>
      expect(authedRequest).toHaveBeenCalledWith("/api/auth/capabilities/revoke", {
        method: "POST",
        body: JSON.stringify({ userId: "op-1", capability: "admin" }),
      }),
    );
  });

  it("grants admin to an operator who does not hold it", async () => {
    mount();
    fireEvent.click(await screen.findByRole("button", { name: "Grant admin to second@example.com" }));
    expect(authedJson).not.toHaveBeenCalledWith("/api/auth/capabilities/grant", expect.anything());
    fireEvent.click(await screen.findByRole("button", { name: "Grant admin" }));
    await waitFor(() =>
      expect(authedJson).toHaveBeenCalledWith("/api/auth/capabilities/grant", {
        method: "POST",
        body: JSON.stringify({ userId: "op-2", capability: "admin" }),
      }),
    );
  });

  // authedRequest throws an AuthHttpError carrying the body's `error.message` for a non-2xx
  // answer; this is the one the backend sends when the revoke would leave no operator.
  it("shows the server's message when the last operator cannot be revoked", async () => {
    const message = "This is the last operator. Make someone else an operator first.";
    authedRequest.mockImplementation(async (url: string) => {
      if (url.endsWith("/revoke")) {
        throw new AuthHttpError(409, message, "last_operator", {
          error: { code: "last_operator", message },
        });
      }
      return undefined;
    });
    mount();
    fireEvent.click(await screen.findByRole("button", { name: "Revoke admin from root@example.com" }));
    fireEvent.click(await screen.findByRole("button", { name: "Revoke admin" }));
    expect(await screen.findByText(message)).toBeTruthy();
  });

  it("does nothing when the confirmation is cancelled", async () => {
    mount();
    fireEvent.click(await screen.findByRole("button", { name: "Revoke admin from root@example.com" }));
    fireEvent.click(await screen.findByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("button", { name: "Cancel" })).toBeNull());
    expect(authedRequest).not.toHaveBeenCalled();
    expect(authedJson).not.toHaveBeenCalledWith("/api/auth/capabilities/grant", expect.anything());
  });

  // The backend refuses only the last holder, so a self-revoke with a second operator present
  // would succeed and lock the caller out; the pane never offers it.
  it("offers no revoke on the signed-in operator's own row", async () => {
    selfUser.current = { id: "op-1" };
    mount();
    expect(await screen.findByText("root@example.com")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Revoke admin from root@example.com" })).toBeNull();
    expect(screen.getByText("You")).toBeTruthy();
  });
});
