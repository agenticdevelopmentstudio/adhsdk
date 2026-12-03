// @vitest-environment jsdom
// AdhSitesVisitorFeature: the owner's list and its cards, the empty list, the site's slim bar over
// the live page, "not available" with and without Sign in, and a manager path drawing "not
// available". Mocks the owner list, the principal lookup and LiveSite.
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { ReactNode } from "react";
import type { AdhOwnerSite } from "@adh-sdk/data/adh-sites";
import type { ProfilePrincipal } from "@adh-sdk/adh/profile";

const hooks = vi.hoisted(() => ({
  owned: { current: [] as AdhOwnerSite[] },
  pending: { current: false },
  signedIn: { current: false },
  principal: { current: null as ProfilePrincipal | null },
  liveGone: { current: false },
  /** The site the backend answers for the address; undefined derives it from the list, as the
   *  backend picks when this reader may see every row. */
  feedSite: { current: undefined as AdhOwnerSite | null | undefined },
}));

vi.mock("@adh-sdk/data/adh-sites", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/adh-sites")>();
  return {
    ...actual,
    useSiteReaderSignedIn: () => hooks.signedIn.current,
    useOwnerSites: () => ({
      data: hooks.pending.current ? undefined : hooks.owned.current,
      isPending: hooks.pending.current,
      isSuccess: !hooks.pending.current,
      isError: false,
      error: null,
    }),
    useSiteFeed: (target: { owner: string; slug: string } | null) => ({
      status: "ready",
      site:
        hooks.feedSite.current !== undefined
          ? hooks.feedSite.current
          : target
            ? (actual.ownerSiteAt(hooks.owned.current, target.owner, target.slug).site ?? null)
            : null,
      data: {},
      logs: {},
      files: {},
      error: null,
    }),
  };
});

vi.mock("@adh-sdk/adh/profile", () => ({
  usePublicPrincipal: () =>
    hooks.principal.current
      ? { status: "found", principal: hooks.principal.current }
      : { status: "missing", principal: null },
}));

vi.mock("@adh-sdk/site-renderer/live", () => ({
  LiveSite: ({ target, gone }: { target: { kind: string; owner: string; slug: string }; gone?: ReactNode }) =>
    hooks.liveGone.current ? (
      <>{gone}</>
    ) : (
      <div data-testid="live-site">
        {target.kind}:{target.owner}/{target.slug}
      </div>
    ),
}));

import { AdhSitesVisitorFeature } from "../AdhSitesVisitorFeature";

const navigate = vi.fn();

function ownerSite(over: Partial<AdhOwnerSite> = {}): AdhOwnerSite {
  return {
    id: "s1",
    owner: { kind: "customer", handle: "mikefullerton" },
    // The workspace's own ecosystem: the address is the one these tests ask at.
    address: {
      ecosystem: "mikefullerton",
      site: over.slug ?? "stenographer-status",
      path: `/mikefullerton/sites/${over.slug ?? "stenographer-status"}`,
    },
    slug: "stenographer-status",
    title: "Stenographer release status",
    description: "Where the Stenographer 1.0 release stands.",
    templateKey: "status-page",
    themeKey: null,
    colorMode: "system",
    visibility: "public",
    state: "active",
    revision: 1,
    updatedAt: new Date(Date.now() - 4 * 60_000).toISOString(),
    canManage: false,
    ...over,
  };
}

const mike: ProfilePrincipal = {
  kind: "user",
  slug: "mikefullerton",
  displayName: "Mike Fullerton",
  avatarUrl: null,
  createdAt: "2026-01-02T03:04:05.000Z",
  socialLinks: [],
  emails: [],
  phones: [],
  addresses: [],
  personas: [],
} as ProfilePrincipal;

const onMoved = vi.fn();

function renderAt(path: string[]) {
  return render(
    <AdhSitesVisitorFeature
      owner="mikefullerton"
      path={path}
      navigate={navigate}
      signInHref="/sign-in?next=here"
      onMoved={onMoved}
    />,
  );
}

beforeEach(() => {
  hooks.owned.current = [];
  hooks.pending.current = false;
  hooks.signedIn.current = false;
  hooks.principal.current = mike;
  hooks.liveGone.current = false;
  hooks.feedSite.current = undefined;
  navigate.mockReset();
  onMoved.mockReset();
});

afterEach(cleanup);

describe("AdhSitesVisitorFeature: the list", () => {
  it("draws the owner's header and a card per active site, and a card opens its site", () => {
    hooks.owned.current = [
      ownerSite(),
      ownerSite({ id: "s2", slug: "changelog", title: "My Adventures changelog", description: null }),
      ownerSite({ id: "s3", slug: "asleep", title: "Asleep", state: "inactive" }),
    ];
    renderAt([]);

    expect(screen.getByRole("heading", { name: "Mike Fullerton" })).toBeInTheDocument();
    expect(screen.getByText("@mikefullerton · Sites")).toBeInTheDocument();
    expect(screen.getByText("Where the Stenographer 1.0 release stands.")).toBeInTheDocument();
    expect(screen.getAllByText("Public")).toHaveLength(2);
    expect(screen.getAllByText("Updated 4 min ago")).toHaveLength(2);
    expect(screen.queryByText("Asleep")).not.toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "My Adventures changelog" }));
    expect(navigate).toHaveBeenCalledWith(["changelog"]);
  });

  it("says there is nothing to see when the owner has no sites the visitor may see", () => {
    renderAt([]);
    expect(screen.getByText("Nothing to see here")).toBeInTheDocument();
    expect(screen.getByText("Mike Fullerton has no public sites right now.")).toBeInTheDocument();
  });

  it("names the owner by handle when the principal is not found", () => {
    hooks.principal.current = null;
    renderAt([]);
    expect(screen.getByRole("heading", { name: "@mikefullerton" })).toBeInTheDocument();
    expect(screen.getByText("@mikefullerton has no public sites right now.")).toBeInTheDocument();
  });
});

describe("AdhSitesVisitorFeature: a site", () => {
  it("draws the slim bar with the owner and the site's title over the live page", () => {
    hooks.owned.current = [ownerSite()];
    renderAt(["stenographer-status"]);

    const bar = screen.getByRole("navigation", { name: "Site" });
    expect(bar).toHaveTextContent("Mike Fullerton");
    expect(bar).toHaveTextContent("Stenographer release status");
    expect(screen.getByTestId("live-site")).toHaveTextContent("visitor:mikefullerton/stenographer-status");

    fireEvent.click(screen.getByRole("button", { name: "Mike Fullerton" }));
    expect(navigate).toHaveBeenCalledWith([]);
  });

  it("names the site by its slug when the list does not have it", () => {
    renderAt(["narratives-run"]);
    expect(screen.getByRole("navigation", { name: "Site" })).toHaveTextContent("narratives-run");
  });

  it("draws not available with Sign in for a signed-out visitor when the site is gone", () => {
    hooks.liveGone.current = true;
    renderAt(["narratives-run"]);

    expect(screen.getByText("This site is not available")).toBeInTheDocument();
    expect(
      screen.getByText(
        "It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with.",
      ),
    ).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Sign in" })).toHaveAttribute("href", "/sign-in?next=here");
  });

  it("draws not available without Sign in for a signed-in visitor", () => {
    hooks.liveGone.current = true;
    hooks.signedIn.current = true;
    renderAt(["narratives-run"]);

    expect(screen.getByText("This site is not available")).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: "Sign in" })).not.toBeInTheDocument();
  });
});

// A site's address names its ECOSYSTEM. The workspace's handle (the address before that) and a
// handle the ecosystem gave up still answer the site, with the address it has now.
describe("AdhSitesVisitorFeature: a site asked for at an old address", () => {
  it("tells the host the address the site has now", () => {
    hooks.owned.current = [
      ownerSite({
        slug: "narratives-run",
        address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" },
      }),
    ];
    renderAt(["narratives-run"]);
    expect(onMoved).toHaveBeenCalledWith("/narratives/sites/narratives-run");
  });

  // A workspace's list holds the sites of every ecosystem it owns, and a slug is unique per
  // ecosystem only: the workspace's own site is the one at this address.
  it("stays on the owner's own site when another ecosystem's site has the same slug", () => {
    hooks.owned.current = [
      ownerSite({
        id: "elsewhere",
        slug: "docs",
        title: "The other docs",
        address: { ecosystem: "narratives", site: "docs", path: "/narratives/sites/docs" },
      }),
      ownerSite({ id: "here", slug: "docs", title: "The workspace docs" }),
    ];
    renderAt(["docs"]);
    expect(onMoved).not.toHaveBeenCalled();
    expect(screen.getByText("The workspace docs")).toBeTruthy();
    expect(screen.queryByText("The other docs")).toBeNull();
  });

  it("tells the host once, however often the host redraws with a new onMoved", () => {
    hooks.owned.current = [
      ownerSite({
        slug: "narratives-run",
        address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" },
      }),
    ];
    const calls: string[] = [];
    const page = () => (
      <AdhSitesVisitorFeature
        owner="mikefullerton"
        path={["narratives-run"]}
        navigate={navigate}
        signInHref="/sign-in"
        onMoved={(p) => calls.push(p)}
      />
    );
    const view = render(page());
    view.rerender(page());
    view.rerender(page());
    expect(calls).toEqual(["/narratives/sites/narratives-run"]);
  });

  it("says nothing when the site is asked for at its own address", () => {
    hooks.owned.current = [ownerSite({ slug: "narratives-run" })];
    renderAt(["narratives-run"]);
    expect(onMoved).not.toHaveBeenCalled();
  });

  it("lists two sites with one slug, and opens the one served elsewhere at its own address", () => {
    hooks.owned.current = [
      ownerSite({ id: "here", slug: "docs", title: "The workspace docs" }),
      ownerSite({
        id: "elsewhere",
        slug: "docs",
        title: "The other docs",
        address: { ecosystem: "narratives", site: "docs", path: "/narratives/sites/docs" },
      }),
    ];
    renderAt([]);
    fireEvent.click(screen.getByRole("button", { name: "The other docs" }));
    expect(onMoved).toHaveBeenCalledWith("/narratives/sites/docs");
    expect(navigate).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "The workspace docs" }));
    expect(navigate).toHaveBeenCalledWith(["docs"]);
  });

  it("says nothing on the list, whatever addresses its sites have", () => {
    hooks.owned.current = [
      ownerSite({
        slug: "narratives-run",
        address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" },
      }),
    ];
    renderAt([]);
    expect(onMoved).not.toHaveBeenCalled();
  });

  // A backend from before migration 0341 sends no address: the site is where it was asked for.
  it("draws a site whose list row has no address, and says nothing", () => {
    hooks.owned.current = [ownerSite({ slug: "narratives-run", address: undefined })];
    renderAt(["narratives-run"]);
    expect(screen.getByTestId("live-site").textContent).toBe("visitor:mikefullerton/narratives-run");
    expect(onMoved).not.toHaveBeenCalled();
  });

  it("draws without an onMoved, as a host that does not redirect mounts it", () => {
    hooks.owned.current = [
      ownerSite({
        slug: "narratives-run",
        address: { ecosystem: "narratives", site: "narratives-run", path: "/narratives/sites/narratives-run" },
      }),
    ];
    render(
      <AdhSitesVisitorFeature
        owner="mikefullerton"
        path={["narratives-run"]}
        navigate={navigate}
        signInHref="/sign-in?next=here"
      />,
    );
    expect(screen.getByTestId("live-site")).toBeInTheDocument();
  });

  // The owner's own `docs` is hidden from this reader, so the backend answers 404 for the address;
  // the public `docs` of another ecosystem in the list is a different site, not a move.
  it("does not send the reader to a twin when the backend does not answer it for this address", () => {
    hooks.owned.current = [
      ownerSite({
        id: "elsewhere",
        slug: "docs",
        title: "The other docs",
        address: { ecosystem: "narratives", site: "docs", path: "/narratives/sites/docs" },
      }),
    ];
    hooks.feedSite.current = null;
    hooks.liveGone.current = true;
    renderAt(["docs"]);
    expect(onMoved).not.toHaveBeenCalled();
    expect(screen.getByText("This site is not available")).toBeInTheDocument();
    expect(screen.getByRole("navigation", { name: "Site" })).toHaveTextContent("docs");
    expect(screen.queryByText("The other docs")).toBeNull();
  });

  it("without an onMoved lists one card per slug, the one its slug opens", () => {
    hooks.owned.current = [
      ownerSite({
        id: "elsewhere",
        slug: "docs",
        title: "The other docs",
        address: { ecosystem: "narratives", site: "docs", path: "/narratives/sites/docs" },
      }),
      ownerSite({ id: "here", slug: "docs", title: "The workspace docs" }),
    ];
    render(
      <AdhSitesVisitorFeature owner="mikefullerton" path={[]} navigate={navigate} signInHref="/sign-in?next=here" />,
    );
    expect(screen.queryByRole("button", { name: "The other docs" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "The workspace docs" }));
    expect(navigate).toHaveBeenCalledWith(["docs"]);
  });
});

describe("AdhSitesVisitorFeature: manager paths", () => {
  it.each([[["narratives-run", "settings"]], [["narratives-run", "layout"]], [["new"]], [["archived"]]])(
    "draws not available at %j",
    (path) => {
      hooks.owned.current = [ownerSite({ slug: "narratives-run" })];
      renderAt(path);

      expect(screen.getByText("This site is not available")).toBeInTheDocument();
      expect(screen.queryByTestId("live-site")).not.toBeInTheDocument();
      expect(screen.queryByRole("navigation", { name: "Site" })).not.toBeInTheDocument();
    },
  );
});
