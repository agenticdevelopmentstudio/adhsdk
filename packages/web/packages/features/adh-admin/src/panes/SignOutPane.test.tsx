// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";

import { SignOutPane } from "./SignOutPane";

afterEach(cleanup);

const button = (): HTMLButtonElement => screen.getByRole("button", { name: "Sign out" }) as HTMLButtonElement;

/** A sign-out the test settles by hand, so it can look at the pane while one is running. */
function deferred(): {
  onSignOut: ReturnType<typeof vi.fn<() => Promise<void>>>;
  resolve: () => void;
  reject: (reason: unknown) => void;
} {
  let resolve!: () => void;
  let reject!: (reason: unknown) => void;
  const promise = new Promise<void>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { onSignOut: vi.fn(() => promise), resolve, reject };
}

describe("SignOutPane", () => {
  it("shows the title, what signing out does, and an enabled button", () => {
    render(<SignOutPane onSignOut={vi.fn()} />);
    expect(screen.getByRole("heading", { name: "Sign out" })).toBeTruthy();
    expect(screen.getByText(/End your session on this console/)).toBeTruthy();
    expect(button().disabled).toBe(false);
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("runs the host's sign-out when the button is clicked", () => {
    const onSignOut = vi.fn();
    render(<SignOutPane onSignOut={onSignOut} />);
    expect(onSignOut).not.toHaveBeenCalled();
    fireEvent.click(button());
    expect(onSignOut).toHaveBeenCalledTimes(1);
  });

  it("disables the button while the sign-out is running, so a second click starts no second one", async () => {
    const { onSignOut, resolve } = deferred();
    render(<SignOutPane onSignOut={onSignOut} />);
    fireEvent.click(button());
    await waitFor(() => expect(button().disabled).toBe(true));
    fireEvent.click(button());
    expect(onSignOut).toHaveBeenCalledTimes(1);
    resolve();
    await waitFor(() => expect(button().disabled).toBe(false));
  });

  it("brings the button back, with no error, when a guard said stay", async () => {
    // The host's guarded logout resolves without signing out when the operator chooses to stay.
    const { onSignOut, resolve } = deferred();
    render(<SignOutPane onSignOut={onSignOut} />);
    fireEvent.click(button());
    await waitFor(() => expect(button().disabled).toBe(true));
    resolve();
    await waitFor(() => expect(button().disabled).toBe(false));
    expect(screen.queryByRole("alert")).toBeNull();
    // And it can be tried again.
    fireEvent.click(button());
    expect(onSignOut).toHaveBeenCalledTimes(2);
  });

  it("shows a sign-out that rejected, under the button, and brings the button back", async () => {
    const { onSignOut, reject } = deferred();
    render(<SignOutPane onSignOut={onSignOut} />);
    fireEvent.click(button());
    await waitFor(() => expect(button().disabled).toBe(true));
    reject(new Error("Network request failed"));
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toBe("Couldn't sign you out: Network request failed");
    expect(button().disabled).toBe(false);
  });

  it("shows a sign-out that threw before returning a promise", async () => {
    const onSignOut = vi.fn((): void => {
      throw new Error("No session");
    });
    render(<SignOutPane onSignOut={onSignOut} />);
    fireEvent.click(button());
    expect((await screen.findByRole("alert")).textContent).toBe("Couldn't sign you out: No session");
    expect(button().disabled).toBe(false);
  });

  it("shows a failure that is not an Error", async () => {
    render(<SignOutPane onSignOut={() => Promise.reject("offline")} />);
    fireEvent.click(button());
    expect((await screen.findByRole("alert")).textContent).toBe("Couldn't sign you out: offline");
  });

  it("lets no failed sign-out escape as an unhandled rejection", async () => {
    const unhandled = vi.fn();
    process.on("unhandledRejection", unhandled);
    try {
      render(<SignOutPane onSignOut={() => Promise.reject(new Error("Network request failed"))} />);
      fireEvent.click(button());
      await screen.findByRole("alert");
      // Node reports an unhandled rejection after the microtask queue drains: give it a turn.
      await new Promise((r) => setTimeout(r, 0));
      expect(unhandled).not.toHaveBeenCalled();
    } finally {
      process.off("unhandledRejection", unhandled);
    }
  });

  it("clears the error when the next try starts, and leaves none when that try works", async () => {
    const first = deferred();
    const second = deferred();
    const onSignOut = vi.fn<() => Promise<void>>();
    onSignOut.mockImplementationOnce(first.onSignOut).mockImplementationOnce(second.onSignOut);
    render(<SignOutPane onSignOut={onSignOut} />);

    fireEvent.click(button());
    first.reject(new Error("Network request failed"));
    await screen.findByRole("alert");

    fireEvent.click(button());
    await waitFor(() => expect(screen.queryByRole("alert")).toBeNull());
    expect(button().disabled).toBe(true);
    second.resolve();
    await waitFor(() => expect(button().disabled).toBe(false));
    expect(screen.queryByRole("alert")).toBeNull();
  });
});
