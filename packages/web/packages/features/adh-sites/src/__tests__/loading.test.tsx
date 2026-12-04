// @vitest-environment jsdom
// The `./loading` entry: the loading states a host draws as its fallback while it code-splits the
// feature. Each draws on its own, and the module pulls in only `@adh-sdk/ui` and the renderer's
// ui-only skeleton, never the barrel, the data layer or LiveSite (adh-sites-142).
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { SitesLoading, VisitorListLoading, VisitorSiteLoading } from "../loading";

afterEach(cleanup);

describe("the loading entry", () => {
  it("draws a member's Sites loading state", () => {
    render(<SitesLoading />);
    expect(screen.getByText("Loading sites…")).toBeInTheDocument();
    expect(screen.getByText("Reading this workspace's sites.")).toBeInTheDocument();
  });

  it("announces a visitor's list and site as loading, with no site bar landmark yet", () => {
    render(<VisitorListLoading />);
    expect(screen.getByRole("status", { name: "Loading sites" })).toBeInTheDocument();
    expect(screen.getByText("Loading…")).toBeInTheDocument();
    cleanup();
    const { container } = render(<VisitorSiteLoading />);
    expect(screen.getByRole("status", { name: "Loading the site" })).toBeInTheDocument();
    expect(screen.queryByRole("navigation")).not.toBeInTheDocument();
    expect(container.querySelector('[aria-busy="true"]')).not.toBeNull();
  });

  it("imports only ui pieces and the renderer's skeleton, with no client directive (adh-sites-142)", () => {
    const source = readFileSync(join(__dirname, "../loading.tsx"), "utf8");
    const imports = [...source.matchAll(/from\s+"([^"]+)"/g)].map((m) => m[1]);
    for (const spec of imports)
      expect(spec === "react" || spec.startsWith("@adh-sdk/ui/") || spec === "@adh-sdk/site-renderer/skeleton").toBe(true);
    expect(source).not.toMatch(/^\s*["']use client["']/m);
  });
});
