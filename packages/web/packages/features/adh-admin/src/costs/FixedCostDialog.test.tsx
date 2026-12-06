// @vitest-environment jsdom
import { describe, it, expect, afterEach, vi } from "vitest";
import { render, screen, fireEvent, cleanup, waitFor } from "@testing-library/react";
import { FixedCostDialog, hasStarted } from "./FixedCostsList";
import type { FixedCost } from "@adh-sdk/adh-admin-api/insight";

const createAsync = vi.fn();
const updateAsync = vi.fn();
vi.mock("@adh-sdk/adh-admin-api/insight", () => ({
  useCreateFixedCost: () => ({ mutateAsync: createAsync }),
  useUpdateFixedCost: () => ({ mutateAsync: updateAsync }),
  useFixedCosts: () => ({ data: [], isLoading: false, error: null }),
}));

afterEach(() => {
  cleanup();
  createAsync.mockReset();
  updateAsync.mockReset();
});

const cost = (over: Partial<FixedCost> = {}): FixedCost => ({
  id: "c1",
  provider: "railway",
  label: "Backend service",
  monthly_micros: 20_000_000,
  effective_from: "2020-01-01",
  effective_to: null,
  note: "",
  created: 1577836800,
  updated: 1577836800,
  ...over,
});

const save = () => screen.getByRole("button", { name: "Save" }) as HTMLButtonElement;

describe("FixedCostDialog", () => {
  it("creates with the dollars converted to exact integer µUSD", async () => {
    createAsync.mockResolvedValue({});
    const onClose = vi.fn();
    render(<FixedCostDialog cost={null} open onClose={onClose} />);
    fireEvent.change(screen.getByLabelText("Provider"), { target: { value: "railway" } });
    fireEvent.change(screen.getByLabelText("Label"), { target: { value: "DB" } });
    fireEvent.change(screen.getByLabelText("Monthly amount (dollars)"), { target: { value: "20.1" } });
    fireEvent.change(screen.getByLabelText("From"), { target: { value: "2026-10-01" } });
    fireEvent.click(save());
    await waitFor(() => expect(onClose).toHaveBeenCalled());
    expect(createAsync).toHaveBeenCalledWith({
      provider: "railway",
      label: "DB",
      monthly_micros: 20_100_000,
      effective_from: "2026-10-01",
    });
  });

  it("offers only label, end date and note on a cost that has started", () => {
    expect(hasStarted(cost())).toBe(true);
    render(<FixedCostDialog cost={cost()} open onClose={vi.fn()} />);
    expect(screen.getByLabelText("Label")).toBeTruthy();
    expect(screen.getByLabelText("To")).toBeTruthy();
    expect(screen.getByLabelText("Note")).toBeTruthy();
    expect(screen.queryByLabelText("Monthly amount (dollars)")).toBeNull();
    expect(screen.queryByLabelText("From")).toBeNull();
    expect(screen.queryByLabelText("Provider")).toBeNull();
  });

  it("PATCHes only the end date when that is all that changed", async () => {
    updateAsync.mockResolvedValue({});
    render(<FixedCostDialog cost={cost()} open onClose={vi.fn()} />);
    expect(save().disabled).toBe(true);
    fireEvent.change(screen.getByLabelText("To"), { target: { value: "2026-09-30" } });
    fireEvent.click(save());
    await waitFor(() => expect(updateAsync).toHaveBeenCalled());
    expect(updateAsync).toHaveBeenCalledWith({ id: "c1", changes: { effective_to: "2026-09-30" } });
  });

  it("offers the amount on a cost that starts in the future", () => {
    expect(hasStarted(cost({ effective_from: "2999-01-01" }))).toBe(false);
    render(<FixedCostDialog cost={cost({ effective_from: "2999-01-01" })} open onClose={vi.fn()} />);
    expect((screen.getByLabelText("Monthly amount (dollars)") as HTMLInputElement).value).toBe("20");
  });

  it("refuses to save an edit that blanks the label, as create does", () => {
    render(<FixedCostDialog cost={cost()} open onClose={vi.fn()} />);
    fireEvent.change(screen.getByLabelText("Label"), { target: { value: "   " } });
    expect(save().disabled).toBe(true);
    expect(screen.getByRole("status").textContent).toBe("A label is required.");
    fireEvent.click(save());
    expect(updateAsync).not.toHaveBeenCalled();
  });

  it("shows the backend's 409 message inline", async () => {
    updateAsync.mockRejectedValue(new Error("a started fixed cost keeps its amount"));
    render(<FixedCostDialog cost={cost()} open onClose={vi.fn()} />);
    fireEvent.change(screen.getByLabelText("Note"), { target: { value: "x" } });
    fireEvent.click(save());
    await screen.findByText("a started fixed cost keeps its amount");
  });
});
