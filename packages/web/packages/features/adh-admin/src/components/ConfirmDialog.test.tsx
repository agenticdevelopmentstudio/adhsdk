// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { ConfirmDialog } from "./ConfirmDialog";

afterEach(cleanup);

describe("ConfirmDialog", () => {
  it("a disabled trigger names its reason and opens no confirmation", () => {
    const onConfirm = vi.fn();
    render(
      <>
        <p id="why">Refused for now.</p>
        <ConfirmDialog title="Delete thing" onConfirm={onConfirm} disabled aria-describedby="why" />
      </>,
    );

    const trigger = screen.getByRole("button", { name: "Delete" }) as HTMLButtonElement;
    expect(trigger.disabled).toBe(true);
    expect(trigger.getAttribute("aria-describedby")).toBe("why");

    fireEvent.click(trigger);

    expect(screen.queryByRole("dialog")).toBeNull();
    expect(onConfirm).not.toHaveBeenCalled();
  });
});
