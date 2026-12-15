// site-file-accept: the types the browser sends, and the 25 MB edge.
import { describe, expect, it } from "vitest";
import { SITE_FILE_ACCEPT, SITE_FILE_MAX_BYTES, siteFileContentType, siteFileProblem } from "../site-file-accept";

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

  it("takes an 8.9 MB file, the size the owner uploaded on the live hub (W.1 (f))", () => {
    expect(siteFileProblem(file("Narratives handbook.pdf", "application/pdf", Math.round(8.9 * 1000 * 1000)))).toBeNull();
    expect(siteFileProblem(file("run-diagram.png", "image/png", Math.round(8.9 * 1024 * 1024)))).toBeNull();
  });

  it("names the size before the type", () => {
    expect(siteFileProblem(file("huge.zip", "application/zip", SITE_FILE_MAX_BYTES + 1))).toBe(
      "huge.zip is over 25 MB.",
    );
  });
});

// phase6-review3/F1: a name the synced site file path rule refuses is refused before it is sent,
// with a sentence asking for a rename, instead of the site's bare invalid_file_path.
describe("siteFileProblem: the file name", () => {
  it("refuses a name holding a right-to-left mark (U+200F) and asks for a rename", () => {
    const name = "invoice\u200Fpdf.png";
    expect(siteFileProblem(file(name, "image/png"))).toBe(
      `${name} can't be used as a file name on a site. Rename the file and add it again.`,
    );
  });

  it("refuses a name of 257 emoji, one over the 256-character limit", () => {
    const name = "\u{1F600}".repeat(257);
    expect(siteFileProblem(file(name, "text/plain"))).toBe(
      `${name} can't be used as a file name on a site. Rename the file and add it again.`,
    );
    expect(siteFileProblem(file("\u{1F600}".repeat(256), "text/plain"))).toBeNull();
  });

  it("still takes an ordinary name with spaces, # and %", () => {
    expect(siteFileProblem(file("Q3 report #2 (100%).pdf", "application/pdf"))).toBeNull();
  });
});

// Review fix f4: a file accepted by its extension is stored under that extension's type, not
// application/octet-stream.
describe("siteFileContentType", () => {
  it("keeps the browser's own type for images, text and PDF", () => {
    expect(siteFileContentType(file("diagram.png", "image/png"))).toBe("image/png");
    expect(siteFileContentType(file("mark.svg", "image/svg+xml"))).toBe("image/svg+xml");
    expect(siteFileContentType(file("notes.txt", "text/plain"))).toBe("text/plain");
    expect(siteFileContentType(file("brief.pdf", "application/pdf"))).toBe("application/pdf");
    // A text/* type the browser gives for a .md wins over the extension's.
    expect(siteFileContentType(file("README.md", "text/x-markdown"))).toBe("text/x-markdown");
  });

  it("gives .md, .csv and .json their extension's type when the browser gives none", () => {
    expect(siteFileContentType(file("notes.md", ""))).toBe("text/markdown");
    expect(siteFileContentType(file("rows.csv", ""))).toBe("text/csv");
    expect(siteFileContentType(file("data.json", ""))).toBe("application/json");
  });

  it("gives the extension's type over another browser type, whatever the name's case", () => {
    expect(siteFileContentType(file("rows.CSV", "application/vnd.ms-excel"))).toBe("text/csv");
    expect(siteFileContentType(file("NOTES.Md", "application/octet-stream"))).toBe("text/markdown");
    expect(siteFileContentType(file("Data.JSON", "application/x-json"))).toBe("application/json");
  });

  it("is undefined for a file the accept rules refuse", () => {
    expect(siteFileContentType(file("app.zip", "application/zip"))).toBeUndefined();
    expect(siteFileContentType(file("clip.mp4", "video/mp4"))).toBeUndefined();
    expect(siteFileContentType(file("blob", ""))).toBeUndefined();
  });
});

describe("SITE_FILE_ACCEPT", () => {
  it("lists images, PDF, text and the untyped text formats", () => {
    expect(SITE_FILE_ACCEPT.split(",")).toEqual(["image/*", "application/pdf", "text/*", ".md", ".csv", ".json"]);
  });
});
