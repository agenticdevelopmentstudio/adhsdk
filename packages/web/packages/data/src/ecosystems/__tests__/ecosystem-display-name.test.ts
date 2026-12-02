import { describe, it, expect } from "vitest";
import { ecosystemDisplayName } from "../ecosystem-display-name";

const ORG_WS = { name: "FishLamp Design", type: "organization" as const };

describe("ecosystemDisplayName", () => {
  it("names an organization's hub-data ecosystem after its organization", () => {
    expect(ecosystemDisplayName({ name: "Organization", type: "organization" }, ORG_WS)).toBe(
      "FishLamp Design",
    );
  });

  it("trims the organization's name", () => {
    expect(
      ecosystemDisplayName(
        { name: "Organization", type: "organization" },
        { name: "  FishLamp Design ", type: "organization" },
      ),
    ).toBe("FishLamp Design");
  });

  it("keeps the stored name when the organization's name is blank", () => {
    expect(
      ecosystemDisplayName({ name: "Organization", type: "organization" }, { name: "  ", type: "organization" }),
    ).toBe("Organization");
  });

  it("keeps the stored name while the owner is unknown", () => {
    expect(ecosystemDisplayName({ name: "Organization", type: "organization" })).toBe("Organization");
    expect(ecosystemDisplayName({ name: "Organization", type: "organization" }, null)).toBe("Organization");
  });

  it("names a personal ecosystem after the person who owns it", () => {
    expect(
      ecosystemDisplayName({ name: "Personal", type: "personal" }, { name: "Mike Fullerton", type: "individual" }),
    ).toBe("Mike Fullerton");
    expect(
      ecosystemDisplayName({ name: "Personal", type: "personal" }, { name: " Mike Fullerton  ", type: "individual" }),
    ).toBe("Mike Fullerton");
  });

  it("keeps Personal while the person's name is blank or unknown", () => {
    expect(
      ecosystemDisplayName({ name: "Personal", type: "personal" }, { name: "  ", type: "individual" }),
    ).toBe("Personal");
    expect(ecosystemDisplayName({ name: "Personal", type: "personal" })).toBe("Personal");
    expect(ecosystemDisplayName({ name: "Personal", type: "personal" }, null)).toBe("Personal");
  });

  it("does not rename a personal row from a workspace that is not an individual", () => {
    expect(ecosystemDisplayName({ name: "Personal", type: "personal" }, ORG_WS)).toBe("Personal");
    expect(
      ecosystemDisplayName({ name: "Personal", type: "personal" }, { name: "Platform", type: "team" }),
    ).toBe("Personal");
  });

  it("keeps a product's own name", () => {
    expect(ecosystemDisplayName({ name: "Stenographer", type: "product" }, ORG_WS)).toBe("Stenographer");
  });

  it("keeps the stored name for a row with no type (an older backend)", () => {
    expect(ecosystemDisplayName({ name: "Legacy" }, ORG_WS)).toBe("Legacy");
  });

  it("does not rename an organization row from a workspace that is not an organization", () => {
    expect(
      ecosystemDisplayName({ name: "Organization", type: "organization" }, { name: "Platform", type: "team" }),
    ).toBe("Organization");
  });
});
