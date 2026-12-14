// @vitest-environment jsdom
// SiteWaiting: what a site shows before its data arrives. A manager's unfed panel names each part
// for what a visitor sees and carries its commands; an empty part draws its own block; a visitor
// sees no command or key; an image or file link with no file tells a manager "No file chosen"; a
// site with no page offers a manager Settings… on Layout. The shared
// feed is mocked: only its `site` is read here.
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
  it("draws the title, the panel and a block per part with its commands", () => {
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
    expect(within(panel).getByText(/adh sites log append -E temporal testing-123 build "Started"/)).toBeTruthy();
    expect(within(panel).getByText(/adh sites data put -E temporal testing-123 links/)).toBeTruthy();
    expect(within(panel).getByText(/A model connected through MCP/)).toBeTruthy();
    expect(within(panel).getByText(/^Listening\./)).toBeTruthy();
  });

  it("draws the description under the title only when the site has one", () => {
    feed.site.current = site({ description: "Where the run stands" });
    inScope(<ManagerUnfed ecosystemId="temporal" slug="testing-123" />);
    expect(screen.getByText("Where the run stands")).toBeTruthy();
  });
});

describe("managerEmptyPart", () => {
  const parts = sitePartCommands({ ecosystemId: "temporal", slug: "testing-123", document: PAGE });

  it("draws the part's name and its commands in the element's place", () => {
    const render_ = managerEmptyPart(parts);
    render(<>{render_({ id: "links", type: "link-list", name: "Link list", missing: ["links"], pointers: ["/links"] })}</>);
    expect(screen.getByText("Links")).toBeTruthy();
    expect(screen.getByText(/has no data yet\./)).toBeTruthy();
    expect(screen.getByText(/adh sites data put -E temporal testing-123 links/)).toBeTruthy();
    expect(screen.queryByText("Link list")).toBeNull();
  });

  it("shows the commands of the key the element is still missing, not its first key (adh-sites-141)", () => {
    // A chart bound to two keys: `labels` pushed, `values` not. Its empty block names `values`.
    const chartPage = {
      schemaVersion: 1,
      root: ["c"],
      elements: { c: { type: "chart", props: { labels: { $data: "/labels" }, series: { $data: "/values" } } } },
    };
    const chartParts = sitePartCommands({ ecosystemId: "temporal", slug: "testing-123", document: chartPage });
    expect(chartParts.map((p) => p.ref)).toEqual(["data:labels", "data:values"]);
    const { container } = render(
      <>{managerEmptyPart(chartParts)({ id: "c", type: "chart", name: "Chart", missing: ["series"], pointers: ["/values"] })}</>,
    );
    expect(container.textContent).toMatch(/adh sites data put -E temporal testing-123 values/);
    expect(container.textContent).not.toMatch(/testing-123 labels/);
  });

  it("draws nothing for an element that reads no part", () => {
    const { container } = render(
      <>{managerEmptyPart(parts)({ id: "heading", type: "heading", name: "Heading", missing: ["text"], pointers: [] })}</>,
    );
    expect(container.textContent).toBe("");
  });

  it("tells a manager No file chosen for a file link with no file (2.2.12)", () => {
    const { container } = render(
      <>
        {managerEmptyPart(parts)({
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
        {managerEmptyPart(parts)({ id: "image-1", type: "image", name: "Image", missing: ["src"], pointers: [], noFile: true })}
      </>,
    );
    expect(container.textContent).toBe("Image: No file chosen");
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
  it("says the layout is empty and opens Settings on Layout", () => {
    inScope(<ManagerNoPage slug="testing-123" />);
    expect(screen.getByText("This site has no page yet")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Settings…" }));
    expect(navigate).toHaveBeenCalledWith({ kind: "layout", slug: "testing-123" });
  });
});
