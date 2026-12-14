// @vitest-environment jsdom
// SiteWaiting: what a site shows before its data arrives. A manager's unfed panel names each part
// for what a visitor sees and offers the way to the Data topic, with no command and no word of the
// command line or MCP (3.5(e)); an empty part draws its own block, the same way; a visitor sees no
// command or key; an image or file link with no file tells a manager "No file chosen"; a site with
// no page offers a manager its Design topic. The shared feed is mocked: only its `site` is read here.
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import type { ReactNode } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

const feed = vi.hoisted(() => ({ site: { current: null as Record<string, unknown> | null } }));

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useSiteFeed: () => ({ status: "ready", site: feed.site.current, data: {}, logs: {}, files: {} }),
  };
});

import {
  ManagerNoPage,
  ManagerUnfed,
  VisitorUnfed,
  managerEmptyPart,
  partCountLine,
} from "../SiteWaiting";
import { sitePartCommands } from "../site-push-commands";
import { SitesScopeContext, type SitesScopeValue } from "../sites-scope";

/** A page with a Markdown body, a list of links and a build log. */
const PAGE = {
  schemaVersion: 1,
  root: ["body", "links", "log"],
  elements: {
    body: { type: "markdown", props: { content: { $data: "/content" } } },
    links: { type: "link-list", props: { links: { $data: "/links" } } },
    log: { type: "log-stream", props: { stream: "build" } },
  },
};

function site(over: Partial<AdhManagedSite> = {}): Partial<AdhManagedSite> {
  return { slug: "testing-123", title: "testing 123", description: null, document: PAGE, ...over };
}

const navigate = vi.fn();

function inScope(node: ReactNode) {
  const value: SitesScopeValue = {
    ecosystemId: "temporal",
    canManage: true,
    owner: "mikefullerton",
    siteHandle: "mikefullerton",
    workspaceSlug: "mikefullerton",
    navigate,
    now: 0,
  };
  return render(<SitesScopeContext.Provider value={value}>{node}</SitesScopeContext.Provider>);
}

afterEach(() => {
  cleanup();
  navigate.mockReset();
  feed.site.current = null;
});

describe("partCountLine", () => {
  it("spells small counts and writes larger ones as digits", () => {
    expect(partCountLine(1)).toBe("It has one part.");
    expect(partCountLine(3)).toBe("It has three parts.");
    expect(partCountLine(12)).toBe("It has 12 parts.");
  });
});

describe("ManagerUnfed", () => {
  it("draws the title, the panel and a line per part", () => {
    feed.site.current = site();
    inScope(<ManagerUnfed ecosystemId="temporal" slug="testing-123" />);

    expect(screen.getByRole("heading", { level: 1, name: "testing 123" })).toBeTruthy();
    const panel = screen.getByRole("region", { name: "This site has no data yet" });
    expect(within(panel).getByText(/It has three parts\./)).toBeTruthy();
    for (const name of ["Page text", "Links", "Log"]) expect(within(panel).getByText(name)).toBeTruthy();
    expect(within(panel).getAllByText("no data yet")).toHaveLength(3);
    // No element type name is printed.
    expect(within(panel).queryByText("Markdown")).toBeNull();
    expect(within(panel).queryByText(/link-list/)).toBeNull();
    expect(within(panel).getByText(/^Listening\./)).toBeTruthy();
  });

  it("3.5(e) shows no command and names neither adh, the CLI nor MCP; it says there is no data yet", () => {
    feed.site.current = site();
    inScope(<ManagerUnfed ecosystemId="temporal" slug="testing-123" />);
    const panel = screen.getByRole("region", { name: "This site has no data yet" });
    const text = panel.textContent ?? "";
    expect(text).not.toContain("adh");
    expect(text).not.toContain("CLI");
    expect(text).not.toContain("MCP");
    expect(panel.querySelector("pre, code")).toBeNull();
    expect(within(panel).queryByRole("button", { name: "Copy code" })).toBeNull();
    expect(within(panel).getByRole("heading", { name: "This site has no data yet" })).toBeTruthy();
  });

  it("3.5(e) offers the way to the Data topic", () => {
    feed.site.current = site();
    inScope(<ManagerUnfed ecosystemId="temporal" slug="testing-123" />);
    fireEvent.click(screen.getByRole("button", { name: "Open Data" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "data", slug: "testing-123" });
  });

  it("draws the description under the title only when the site has one", () => {
    feed.site.current = site({ description: "Where the run stands" });
    inScope(<ManagerUnfed ecosystemId="temporal" slug="testing-123" />);
    expect(screen.getByText("Where the run stands")).toBeTruthy();
  });
});

describe("managerEmptyPart", () => {
  const parts = sitePartCommands({ ecosystemId: "temporal", slug: "testing-123", document: PAGE });

  const openData = vi.fn();

  it("draws the part's name in the element's place, saying it has no data yet", () => {
    const render_ = managerEmptyPart(parts, openData);
    render(<>{render_({ id: "links", type: "link-list", name: "Link list", missing: ["links"], pointers: ["/links"] })}</>);
    expect(screen.getByText("Links")).toBeTruthy();
    expect(screen.getByText(/has no data yet\./)).toBeTruthy();
    expect(screen.queryByText("Link list")).toBeNull();
  });

  it("3.5(e) shows no command and names neither adh, the CLI nor MCP, and offers the Data topic", () => {
    openData.mockReset();
    const { container } = render(
      <>{managerEmptyPart(parts, openData)({ id: "links", type: "link-list", name: "Link list", missing: ["links"], pointers: ["/links"] })}</>,
    );
    const text = container.textContent ?? "";
    expect(text).not.toContain("adh");
    expect(text).not.toContain("CLI");
    expect(text).not.toContain("MCP");
    expect(container.querySelector("pre, code")).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Open Data" }));
    expect(openData).toHaveBeenCalledTimes(1);
  });

  it("names the part the element is still missing, not its first key (adh-sites-141)", () => {
    // A chart bound to two keys: `labels` pushed, `values` not. Its empty block names `values`.
    const chartPage = {
      schemaVersion: 1,
      root: ["c"],
      elements: { c: { type: "chart", props: { labels: { $data: "/labels" }, series: { $data: "/values" } } } },
    };
    const chartParts = sitePartCommands({ ecosystemId: "temporal", slug: "testing-123", document: chartPage });
    expect(chartParts.map((p) => p.ref)).toEqual(["data:labels", "data:values"]);
    // Two keys of one chart share the part words ("Chart"): the block is drawn for the missing one.
    const { container } = render(
      <>{managerEmptyPart(chartParts, openData)({ id: "c", type: "chart", name: "Chart", missing: ["series"], pointers: ["/values"] })}</>,
    );
    expect(container.textContent).toMatch(/^Chart has no data yet\./);
  });

  it("draws nothing for an element that reads no part", () => {
    const { container } = render(
      <>{managerEmptyPart(parts, openData)({ id: "heading", type: "heading", name: "Heading", missing: ["text"], pointers: [] })}</>,
    );
    expect(container.textContent).toBe("");
  });

  it("tells a manager No file chosen for a file link with no file (2.2.12)", () => {
    const { container } = render(
      <>
        {managerEmptyPart(parts, openData)({
          id: "file-link-1",
          type: "file-link",
          name: "File link",
          missing: ["file"],
          pointers: [],
          noFile: true,
        })}
      </>,
    );
    expect(container.textContent).toBe("File link: No file chosen");
  });

  it("tells a manager No file chosen for an image with no file (2.2.12)", () => {
    const { container } = render(
      <>
        {managerEmptyPart(parts, openData)({ id: "image-1", type: "image", name: "Image", missing: ["src"], pointers: [], noFile: true })}
      </>,
    );
    expect(container.textContent).toBe("Image: No file chosen");
  });

  it("tells a manager No files in this list yet for a file list with no files (4.2.12)", () => {
    const { container } = render(
      <>
        {managerEmptyPart(parts, openData)({
          id: "file-list-1",
          type: "file-list",
          name: "File list",
          missing: ["files"],
          pointers: [],
          noFiles: true,
        })}
      </>,
    );
    expect(container.textContent).toBe("File list: No files in this list yet");
  });
});

describe("VisitorUnfed", () => {
  it("says nothing has been published, with no command or key", () => {
    const { container } = render(<VisitorUnfed />);
    expect(screen.getByText("Nothing has been published here yet")).toBeTruthy();
    expect(container.textContent).not.toMatch(/adh sites|content|links/);
  });
});

describe("ManagerNoPage", () => {
  it("says the layout is empty and opens the Design topic", () => {
    inScope(<ManagerNoPage slug="testing-123" />);
    expect(screen.getByText("This site has no page yet")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Open Design" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "design", slug: "testing-123" });
  });
});
