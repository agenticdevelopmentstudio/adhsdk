// site-file-accept: the types the browser sends, and the 25 MB edge.
import { describe, expect, it } from "vitest";
import { SITE_FILE_ACCEPT, SITE_FILE_MAX_BYTES, siteFileProblem } from "../site-file-accept";

const file = (name: string, type: string, size = 1024) => ({ name, type, size });

describe("siteFileProblem", () => {
  it("takes images, PDF and text", () => {
    expect(siteFileProblem(file("diagram.png", "image/png"))).toBeNull();
    expect(siteFileProblem(file("mark.svg", "image/svg+xml"))).toBeNull();
    expect(siteFileProblem(file("brief.pdf", "application/pdf"))).toBeNull();
    expect(siteFileProblem(file("notes.txt", "text/plain"))).toBeNull();
    expect(siteFileProblem(file("table.csv", "text/csv"))).toBeNull();
  });

  it("takes .md, .csv and .json whatever type the browser gives", () => {
    expect(siteFileProblem(file("README.md", ""))).toBeNull();
    expect(siteFileProblem(file("rows.CSV", "application/vnd.ms-excel"))).toBeNull();
    expect(siteFileProblem(file("data.json", "application/json"))).toBeNull();
  });

  it("refuses other types by name", () => {
    expect(siteFileProblem(file("app.zip", "application/zip"))).toBe("app.zip isn't an image, PDF or text file.");
    expect(siteFileProblem(file("clip.mp4", "video/mp4"))).toBe("clip.mp4 isn't an image, PDF or text file.");
    expect(siteFileProblem(file("blob", ""))).toBe("blob isn't an image, PDF or text file.");
  });

  it("takes exactly 25 MB and refuses a byte more", () => {
    expect(SITE_FILE_MAX_BYTES).toBe(25 * 1024 * 1024);
    expect(siteFileProblem(file("big.png", "image/png", SITE_FILE_MAX_BYTES))).toBeNull();
    expect(siteFileProblem(file("big.png", "image/png", SITE_FILE_MAX_BYTES + 1))).toBe("big.png is over 25 MB.");
  });

  it("names the size before the type", () => {
    expect(siteFileProblem(file("huge.zip", "application/zip", SITE_FILE_MAX_BYTES + 1))).toBe(
      "huge.zip is over 25 MB.",
    );
  });
});

describe("SITE_FILE_ACCEPT", () => {
  it("lists images, PDF, text and the untyped text formats", () => {
    expect(SITE_FILE_ACCEPT.split(",")).toEqual(["image/*", "application/pdf", "text/*", ".md", ".csv", ".json"]);
  });
});
