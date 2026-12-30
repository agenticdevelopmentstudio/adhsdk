// @vitest-environment jsdom
//
// The Profile topic of the persona editor (tenant isolation phase 24, 24.4(a)): a switch for each part of
// the profile and, for a private persona, the choice of profile, each saying what it does.
import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { PROFILE_SWITCH_DEFAULTS, type PersonaDraft } from "@adh-sdk/data/personas";
import { ProfileFacet } from "./ProfileFacet";

afterEach(cleanup);

const PARTS = [
  ["showDescription", "Description", /under its name/],
  ["showAvatar", "Avatar", /placeholder/],
  ["showPrompt", "Prompt", /on a device, which needs the prompt/],
  ["showVoice", "Voice", /speaks/],
  ["showCharacter", "Character", /personality/i],
  ["showExamples", "Examples", /example exchanges/],
  ["showModel", "Provider and model", /on a device, which needs the model/],
  ["showChat", "Chat", /only the people who run this persona can chat/],
  ["showStatistics", "Statistics", /leaderboards/],
] as const;

function show(over: Partial<PersonaDraft> = {}) {
  const onChange = vi.fn();
  render(
    <ProfileFacet
      draft={{ ...PROFILE_SWITCH_DEFAULTS, visibility: "public", ...over }}
      onChange={onChange}
    />,
  );
  return onChange;
}

describe("ProfileFacet", () => {
  it("has one switch for each part, on, in the order of the profile", () => {
    show();
    expect(screen.getAllByRole("switch").map((s) => s.getAttribute("aria-label"))).toEqual(
      PARTS.map(([, label]) => label),
    );
    for (const s of screen.getAllByRole("switch")) expect(s).toBeChecked();
  });

  it.each(PARTS)("%s: its switch says what it does and changes that part alone", (key, label, says) => {
    const onChange = show();
    const part = screen.getByRole("switch", { name: label });
    expect(part).toHaveAccessibleDescription(says);
    fireEvent.click(part);
    expect(onChange).toHaveBeenCalledTimes(1);
    expect(onChange).toHaveBeenCalledWith(key, false);
  });

  it.each(PARTS)("%s: shows a part that is hidden as off, and turns it on", (key, label) => {
    const onChange = show({ [key]: false });
    const part = screen.getByRole("switch", { name: label });
    expect(part).not.toBeChecked();
    fireEvent.click(part);
    expect(onChange).toHaveBeenCalledWith(key, true);
  });

  it("offers no choice of profile while the persona is public or for signed-in people, and says who sees it", () => {
    show();
    expect(screen.queryByRole("radiogroup")).toBeNull();
    expect(screen.getByText(/anybody who opens this persona's profile/)).toBeInTheDocument();
    cleanup();
    show({ visibility: "hub" });
    expect(screen.queryByRole("radiogroup")).toBeNull();
    expect(screen.getByText(/people signed in to the hub/)).toBeInTheDocument();
  });

  it("offers a private persona no profile or one with its name, no profile unless its owner says so", () => {
    const onChange = show({ visibility: "private" });
    const choice = screen.getByRole("radiogroup", { name: "Profile of a private persona" });
    expect(within(choice).getByRole("radio", { name: /^No profile/ })).toBeChecked();
    expect(choice).toHaveTextContent(/as if there were no such persona/);
    expect(choice).toHaveTextContent(/its name and that it is private, and nothing else/);
    expect(screen.getAllByRole("switch")).toHaveLength(PARTS.length);
    fireEvent.click(within(choice).getByRole("radio", { name: /only its name/ }));
    expect(onChange).toHaveBeenCalledWith("showPrivateProfile", true);
    cleanup();
    const back = show({ visibility: "private", showPrivateProfile: true });
    fireEvent.click(screen.getByRole("radio", { name: /^No profile/ }));
    expect(back).toHaveBeenCalledWith("showPrivateProfile", false);
  });
});
