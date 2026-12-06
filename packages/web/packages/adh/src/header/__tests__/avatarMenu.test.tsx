import { describe, expect, it, vi } from "vitest";
import { render, screen, fireEvent } from "@testing-library/react";
import { AvatarMenu } from "../AvatarMenu";

const user = { name: "Mike Fullerton", fullName: "Mike Fullerton" };
// A slug is data on the account, but it no longer turns the Profile row on by itself —
// see AvatarMenuProps.profileHref. Kept as a separate fixture rather than added to
// `user` above, so a case that renders with a slug but no profileHref still proves
// slug-alone is not the gate.
const userWithSlug = { ...user, slug: "mikefullerton" };

describe("AvatarMenu", () => {
  it("names the settings row 'User Settings'", async () => {
    render(<AvatarMenu user={user} onSettings={vi.fn()} onLogout={vi.fn()} />);
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(await screen.findByText("User Settings")).toBeInTheDocument();
    expect(screen.queryByText(/^Settings$/)).not.toBeInTheDocument();
  });

  it("omits the row entirely when the host offers no settings surface", async () => {
    render(<AvatarMenu user={user} onLogout={vi.fn()} />);
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(screen.queryByText("User Settings")).not.toBeInTheDocument();
  });

  it("still shows exactly the five account rows, when the caller supplies profileHref", async () => {
    render(
      <AvatarMenu
        user={userWithSlug}
        profileHref="/mikefullerton/profile"
        onSettings={vi.fn()}
        onLogout={vi.fn()}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(await screen.findByText("Welcome Mike!")).toBeInTheDocument();
    expect(screen.getByText("Home")).toBeInTheDocument();
    expect(screen.getByText("Profile")).toBeInTheDocument();
    expect(screen.getByText("User Settings")).toBeInTheDocument();
    expect(screen.getByText("Log out")).toBeInTheDocument();
  });

  it("shows four rows, with no Profile, when the account has no slug — there is no profile address to link to", async () => {
    render(<AvatarMenu user={user} onSettings={vi.fn()} onLogout={vi.fn()} />);
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(await screen.findByText("Welcome Mike!")).toBeInTheDocument();
    expect(screen.getByText("Home")).toBeInTheDocument();
    expect(screen.queryByText("Profile")).not.toBeInTheDocument();
    expect(screen.getByText("User Settings")).toBeInTheDocument();
    expect(screen.getByText("Log out")).toBeInTheDocument();
  });

  it("omits Profile when the account has a slug but the caller withholds profileHref — this site carries no /<slug>/profile route", async () => {
    render(<AvatarMenu user={userWithSlug} onSettings={vi.fn()} onLogout={vi.fn()} />);
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(await screen.findByText("Welcome Mike!")).toBeInTheDocument();
    expect(screen.queryByText("Profile")).not.toBeInTheDocument();
  });

  it("points the Profile row at whatever href the caller supplies", async () => {
    render(
      <AvatarMenu
        user={userWithSlug}
        profileHref="/mikefullerton/profile"
        onSettings={vi.fn()}
        onLogout={vi.fn()}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    // The row's accessible role is "menuitem", not "link": Base UI's MenuLinkItem renders an
    // `<a>` but assigns it the ARIA menuitem role (the WAI-ARIA menu pattern requires every
    // child of role="menu" to expose role="menuitem", regardless of the underlying element) —
    // so `getByRole("link", …)` never matches a row inside this popup.
    const link = await screen.findByRole("menuitem", { name: "Profile" });
    expect(link.getAttribute("href")).toBe("/mikefullerton/profile");
  });

  it("places Profile between Home and Settings", async () => {
    render(
      <AvatarMenu
        user={userWithSlug}
        profileHref="/mikefullerton/profile"
        onSettings={vi.fn()}
        onLogout={vi.fn()}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    await screen.findByText("Profile");
    // Position is the requirement, not merely presence: every other case here queries by text or
    // role and would pass just as happily with Profile moved below Log out. Reading indices out of
    // the rendered text is what makes a reordering fail — the rows are siblings in DOM order, so
    // document order IS visual order.
    const text = document.body.textContent ?? "";
    expect(text.indexOf("Profile")).toBeGreaterThan(text.indexOf("Home"));
    expect(text.indexOf("Profile")).toBeLessThan(text.indexOf("User Settings"));
  });

  it("offers no Debug Options row unless the caller hands in the door", async () => {
    render(<AvatarMenu user={user} onSettings={vi.fn()} onLogout={vi.fn()} />);
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    await screen.findByText("Log out");
    expect(screen.queryByText("Debug Options")).not.toBeInTheDocument();
  });

  it("ends with Debug Options, after Log out and behind its own divider, and opens it", async () => {
    const onDebugOptions = vi.fn();
    render(
      <AvatarMenu
        user={userWithSlug}
        profileHref="/mikefullerton/profile"
        onSettings={vi.fn()}
        onLogout={vi.fn()}
        onDebugOptions={onDebugOptions}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    const row = await screen.findByRole("menuitem", { name: "Debug Options" });
    // LAST — every menuitem, in document order, and this one closes the list.
    const items = screen.getAllByRole("menuitem");
    expect(items[items.length - 1]).toBe(row);
    // ...with a separator directly before it, so it reads as apart from the account rows.
    expect(row.previousElementSibling?.getAttribute("role")).toBe("separator");
    fireEvent.click(row);
    expect(onDebugOptions).toHaveBeenCalledTimes(1);
  });

  it("shows the Debug row's hint beside its label without renaming the row", async () => {
    render(
      <AvatarMenu user={user} onLogout={vi.fn()} onDebugOptions={vi.fn()} debugOptionsHint="Sim: prod" />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(await screen.findByText("Sim: prod")).toBeInTheDocument();
    // The NAME, not just the text on screen: a menuitem named from all of its content
    // read "Debug OptionsSim: prod" here, and a role query (or a voice command) for
    // "Debug Options" found nothing — while production was being simulated, which is
    // exactly when a developer comes back for this row. The hint is the description.
    const row = screen.getByRole("menuitem", { name: "Debug Options" });
    expect(row).toHaveAccessibleDescription("Sim: prod");
  });

  it("describes the Debug row with nothing when there is no hint", async () => {
    render(<AvatarMenu user={user} onLogout={vi.fn()} onDebugOptions={vi.fn()} />);
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    const row = await screen.findByRole("menuitem", { name: "Debug Options" });
    expect(row).toHaveAccessibleDescription("");
  });

  it("labels the bar with the first name when the account has one", () => {
    render(<AvatarMenu user={userWithSlug} homeHref="/home" onLogout={vi.fn()} />);
    const home = screen.getByRole("link", { name: "Home (Mike)" });
    expect(home).toHaveTextContent("Mike");
    expect(home.getAttribute("href")).toBe("/home");
  });

  it("falls back to the slug when no personal name is known", () => {
    render(<AvatarMenu user={{ name: "mikefullerton", slug: "mikefullerton" }} onLogout={vi.fn()} />);
    expect(screen.getByRole("link", { name: "Home (mikefullerton)" })).toHaveTextContent("mikefullerton");
  });

  it("is a split control: the name + avatar half goes Home, the chevron half opens the menu", async () => {
    render(<AvatarMenu user={user} homeHref="https://agenticdeveloperhub.com/home" onLogout={vi.fn()} />);
    const home = screen.getByRole("link", { name: "Home (Mike)" });
    expect(home.getAttribute("href")).toBe("https://agenticdeveloperhub.com/home");
    // Following the Home half must not be what opens the menu.
    expect(screen.queryByText("Log out")).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));
    expect(await screen.findByText("Log out")).toBeInTheDocument();
    // The menu's Home row and the split's Home half go to the same place.
    expect((await screen.findByRole("menuitem", { name: "Home" })).getAttribute("href")).toBe(
      "https://agenticdeveloperhub.com/home",
    );
  });
});

// The account mode: a host whose account pages hold Security and Settings themselves (the admin
// console's /me) hands in `accountHref`. The name and avatar link there, and the chevron's menu
// holds Sign out alone. Every other row the menu offers elsewhere is handed in too, to prove the
// mode ignores it.
describe("AvatarMenu with accountHref", () => {
  const rowsFor = () => ({
    onSettings: vi.fn(),
    settingsHref: "/settings",
    onLogout: vi.fn(),
    onDebugOptions: vi.fn(),
    profileHref: "/p",
  });
  const openMenu = () => fireEvent.click(screen.getByRole("button", { name: "Open Mike Fullerton menu" }));

  it("with accountHref, the name links to it and is labelled Your account", () => {
    render(<AvatarMenu user={user} accountHref="/me" {...rowsFor()} />);
    const link = screen.getByRole("link", { name: "Your account (Mike)" });
    expect(link.getAttribute("href")).toBe("/me");
    expect(link).toHaveTextContent("Mike");
    expect(link.querySelector(".adh-avatar-menu-trigger__avatar-wrap")).not.toBeNull();
    // The split's link half, not the whole-control link of the mode without a menu.
    expect(link.classList.contains("adh-avatar-split__home")).toBe(true);
    expect(link.classList.contains("adh-avatar-split__home--whole")).toBe(false);
  });

  it("with accountHref, the chevron opens a menu holding Sign out alone", async () => {
    render(<AvatarMenu user={user} accountHref="/me" {...rowsFor()} />);
    expect(document.querySelector('[role="menu"]')).toBeNull();
    openMenu();
    const row = await screen.findByRole("menuitem", { name: "Sign out" });
    // Exactly one row, and exactly one thing named Sign out: not a second session row.
    expect(screen.getAllByRole("menuitem")).toEqual([row]);
    expect(screen.getAllByText("Sign out")).toHaveLength(1);
    expect(screen.queryByText("Log out")).toBeNull();
    // No greeting heads it.
    expect(screen.queryByText("Welcome Mike!")).toBeNull();
  });

  it("Sign out calls onLogout", async () => {
    const rows = rowsFor();
    render(<AvatarMenu user={user} accountHref="/me" {...rows} />);
    openMenu();
    fireEvent.click(await screen.findByRole("menuitem", { name: "Sign out" }));
    expect(rows.onLogout).toHaveBeenCalledTimes(1);
    expect(rows.onSettings).not.toHaveBeenCalled();
    expect(rows.onDebugOptions).not.toHaveBeenCalled();
  });

  it("with accountHref, the menu has no Home, Profile, settings or Debug Options row", async () => {
    render(<AvatarMenu user={user} accountHref="/me" {...rowsFor()} />);
    openMenu();
    await screen.findByRole("menuitem", { name: "Sign out" });
    for (const row of ["Home", "Profile", "User Settings", "Settings", "Debug Options"]) {
      expect(screen.queryByRole("menuitem", { name: row })).toBeNull();
      expect(screen.queryByText(row)).toBeNull();
    }
    expect(document.querySelector('a[href="/settings"]')).toBeNull();
    expect(document.querySelector('a[href="/p"]')).toBeNull();
  });

  it("with accountHref and no onLogout, it is one link and no menu", () => {
    // A caller with no menu rows to give: it renders, without throwing, as one link.
    let result: ReturnType<typeof render> | undefined;
    expect(() => {
      result = render(<AvatarMenu user={user} accountHref="/me" />);
    }).not.toThrow();
    const container = result!.container;
    const link = screen.getByRole("link", { name: "Your account (Mike)" });
    expect(link.getAttribute("href")).toBe("/me");
    expect(container.querySelectorAll("a")).toHaveLength(1);
    expect(screen.queryByRole("button")).toBeNull();
    expect(container.querySelector("[aria-haspopup]")).toBeNull();
    expect(container.querySelector("[aria-expanded]")).toBeNull();
    fireEvent.click(link);
    expect(document.querySelector('[role="menu"]')).toBeNull();
    expect(document.querySelector('[role="menuitem"]')).toBeNull();
  });

  it("with accountHref and no onLogout, the other rows' props still draw no menu", () => {
    const { onLogout: _drop, ...rows } = rowsFor();
    render(<AvatarMenu user={user} accountHref="/me" {...rows} />);
    expect(screen.queryByRole("button")).toBeNull();
    expect(document.querySelector('[role="menu"]')).toBeNull();
  });

  it("with accountHref, a click on the name follows the link and opens no menu", () => {
    const rows = rowsFor();
    render(<AvatarMenu user={user} accountHref="/me" {...rows} />);
    const link = screen.getByRole("link", { name: "Your account (Mike)" });
    // A real anchor carrying the address, so a click is a navigation the browser (or Next's
    // Link, or the document-level unsaved-changes guard before it) handles.
    expect(link.tagName).toBe("A");
    fireEvent.click(link);
    expect(document.querySelector('[role="menu"]')).toBeNull();
    expect(screen.queryByText("Sign out")).toBeNull();
    expect(rows.onLogout).not.toHaveBeenCalled();
  });

  it("with accountHref, opening the chevron menu leaves the name link in place", async () => {
    render(<AvatarMenu user={user} accountHref="/me" {...rowsFor()} />);
    openMenu();
    await screen.findByRole("menuitem", { name: "Sign out" });
    const link = screen.getByRole("link", { name: "Your account (Mike)" });
    expect(link.getAttribute("href")).toBe("/me");
  });

  it("goes where it is told, not Home: the href is accountHref whatever homeHref says", () => {
    render(
      <AvatarMenu user={user} accountHref="/me" homeHref="https://agenticdeveloperhub.com/home" onLogout={vi.fn()} />,
    );
    expect(screen.getAllByRole("link").map((a) => a.getAttribute("href"))).toEqual(["/me"]);
  });

  it("labels the link with the slug when no personal name is known", () => {
    render(<AvatarMenu user={{ name: "mikefullerton", slug: "mikefullerton" }} accountHref="/me" onLogout={vi.fn()} />);
    expect(screen.getByRole("link", { name: "Your account (mikefullerton)" })).toHaveTextContent("mikefullerton");
    expect(screen.getByRole("button", { name: "Open mikefullerton menu" })).toBeInTheDocument();
  });

  it("without accountHref is still the split with its menu, and its session row says Log out", async () => {
    render(<AvatarMenu user={user} onLogout={vi.fn()} />);
    expect(screen.queryByRole("link", { name: /^Your account/ })).toBeNull();
    openMenu();
    expect(await screen.findByText("Log out")).toBeInTheDocument();
    expect(screen.queryByText("Sign out")).toBeNull();
  });

  // An empty address is an unset one (a host's env var that resolved to ""), not a link to the
  // page the visitor is already on with the full menu gone.
  it("with an empty accountHref is still the split with its menu", async () => {
    const { container } = render(<AvatarMenu user={user} accountHref="" onLogout={vi.fn()} />);
    expect(screen.queryByRole("link", { name: /^Your account/ })).toBeNull();
    expect(container.querySelector('a[href=""]')).toBeNull();
    openMenu();
    expect(await screen.findByText("Log out")).toBeInTheDocument();
    expect(screen.queryByText("Sign out")).toBeNull();
  });
});
