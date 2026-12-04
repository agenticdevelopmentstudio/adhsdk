import { describe, it, expect } from "vitest";
import { type SiteGroupView, type SiteView } from "../api/monitored-sites";
import { matchesShownText, siteRowText, siteUrlLabel } from "./site-rows";

const groups: SiteGroupView[] = [{ id: "g1", slug: "fleet", name: "Fleet", retentionDays: 30 }];
const sites: SiteView[] = [{ id: "s1", slug: "hub", name: "Hub", groupId: "g1" }];

function row(url: string, environment: string | null = null) {
  return siteRowText({ url, siteId: "s1", environment }, sites, groups);
}

describe("siteRowText", () => {
  it("labels a site by host and path, and its sublabel by group and environment", () => {
    expect(row("https://staging.example.com/health")).toEqual({
      label: "staging.example.com/health",
      sublabel: "Fleet · staging",
    });
  });

  it("prefers the endpoint's own environment over the one its host implies", () => {
    expect(row("https://staging.example.com", "production").sublabel).toBe("Fleet · production");
  });

  it("names an unresolvable group with a dash", () => {
    expect(siteRowText({ url: "https://example.com", siteId: "nope", environment: "production" }, sites, groups).sublabel).toBe(
      "— · production",
    );
  });

  it("labels a site with no URL as deploys only", () => {
    expect(siteUrlLabel("https://")).toBe("(no url · deploys only)");
  });
});

describe("matchesShownText", () => {
  const api = row("https://api.example.com/v1", "production");
  const docs = row("http://docs.example.org");

  it("keeps every row for an empty or blank filter", () => {
    expect(matchesShownText(api, "")).toBe(true);
    expect(matchesShownText(api, "   ")).toBe(true);
  });

  it("matches the label, case-insensitively and ignoring surrounding space", () => {
    expect(matchesShownText(api, "  API.Example ")).toBe(true);
    expect(matchesShownText(api, "/v1")).toBe(true);
    expect(matchesShownText(docs, "api")).toBe(false);
  });

  it("matches the sublabel's group and environment", () => {
    expect(matchesShownText(api, "fleet")).toBe(true);
    expect(matchesShownText(api, "production")).toBe(true);
    expect(matchesShownText(docs, "staging")).toBe(false);
  });

  // The fault this replaced: the filter read the raw URL, so a scheme no row shows matched every site.
  it("never matches the URL scheme, which no row shows", () => {
    expect(matchesShownText(api, "https")).toBe(false);
    expect(matchesShownText(docs, "http")).toBe(false);
    expect(matchesShownText(docs, "://")).toBe(false);
  });

  // A needle spanning label and sublabel would list a site with nothing underlined.
  it("does not match text that spans the label and the sublabel", () => {
    expect(matchesShownText(api, "v1 fleet")).toBe(false);
    expect(matchesShownText(api, "/v1Fleet")).toBe(false);
  });
});
