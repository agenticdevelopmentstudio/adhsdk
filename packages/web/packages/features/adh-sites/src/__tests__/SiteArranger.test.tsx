// @vitest-environment jsdom
// SiteArranger: a palette click adds a row (with its starter values) and reports the document, Move
// down reorders, Remove drops the row and its selection, and the settings column writes a prop and
// a data key. A data key keeps the literal beside it (`{ $data, $literal }`) and never hides or
// moves the card's other fields; clearing it writes the plain literal back. A required field the
// user empties comes back as its starter on save (`withSiteStarters`), with no needs-the-prop list.
// The arranger is controlled, so a small harness holds the document the way the wizard and the
// layout view do.
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { useState } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { SiteDocument } from "@adh-sdk/site-renderer";

import { SiteArranger } from "../SiteArranger";
import { emptySiteDocument, withSiteStarters } from "../site-document-edit";

afterEach(cleanup);

function Harness({
  initial,
  onChange,
  sampleData,
  disabled,
}: {
  initial: SiteDocument;
  onChange: (doc: SiteDocument) => void;
  sampleData?: unknown;
  disabled?: boolean;
}) {
  const [doc, setDoc] = useState(initial);
  return (
    <SiteArranger
      document={doc}
      sampleData={sampleData}
      disabled={disabled}
      onChange={(next) => {
        onChange(next);
        setDoc(next);
      }}
    />
  );
}

function lastDocument(spy: ReturnType<typeof vi.fn>): SiteDocument {
  const call = spy.mock.calls.at(-1);
  if (!call) throw new Error("onChange was not called");
  return call[0] as SiteDocument;
}

const TWO: SiteDocument = {
  schemaVersion: 1,
  root: ["title-1", "subtitle-1"],
  elements: {
    "title-1": { type: "title", props: { text: "Narratives run" } },
    "subtitle-1": { type: "subtitle", props: { text: "Extracting facts" } },
  },
};

const palette = () => within(screen.getByRole("region", { name: "Elements" }));
const page = () => within(screen.getByRole("region", { name: "Page" }));
const settings = () => within(screen.getByRole("region", { name: "Settings" }));

describe("SiteArranger", () => {
  it("adds a row from a palette click and reports the document", () => {
    const onChange = vi.fn();
    render(<Harness initial={emptySiteDocument()} onChange={onChange} />);
    expect(page().getByText(/0 elements/)).toBeInTheDocument();

    fireEvent.click(palette().getByRole("button", { name: "Title" }));

    expect(onChange).toHaveBeenCalledTimes(1);
    const doc = lastDocument(onChange);
    expect(doc.root).toEqual(["title-1"]);
    expect(doc.elements["title-1"]?.type).toBe("title");
    // A new title has no text, so its row previews the site heading it draws.
    expect(page().getByRole("button", { name: /^Title\s*\(site title\)$/, pressed: true })).toBeInTheDocument();
    expect(page().getByText(/1 element ·/)).toBeInTheDocument();
  });

  it("shows File list in the palette's Media group (4.2.1)", () => {
    render(<Harness initial={emptySiteDocument()} onChange={vi.fn()} />);
    expect(palette().getByRole("button", { name: "File list" })).toBeInTheDocument();
  });

  it("adds a file-list element with no files when File list is chosen (4.2.2)", () => {
    const onChange = vi.fn();
    render(<Harness initial={emptySiteDocument()} onChange={onChange} />);

    fireEvent.click(palette().getByRole("button", { name: "File list" }));

    const doc = lastDocument(onChange);
    expect(doc.root).toEqual(["file-list-1"]);
    expect(doc.elements["file-list-1"]).toEqual({ type: "file-list", props: { files: [] } });
  });

  it("edits a file list's title and files in the settings column (4.2)", () => {
    const onChange = vi.fn();
    render(<Harness initial={emptySiteDocument()} onChange={onChange} />);
    fireEvent.click(palette().getByRole("button", { name: "File list" }));

    expect(settings().getByRole("heading", { name: "File list" })).toBeInTheDocument();
    fireEvent.change(settings().getByRole("textbox", { name: "Title" }), { target: { value: "Downloads" } });
    expect(lastDocument(onChange).elements["file-list-1"]?.props.title).toBe("Downloads");

    fireEvent.change(settings().getByRole("textbox", { name: /^Files/ }), {
      target: { value: '["/files/brief.pdf", "/files/notes #3.txt"]' },
    });
    expect(lastDocument(onChange).elements["file-list-1"]?.props.files).toEqual(["/files/brief.pdf", "/files/notes #3.txt"]);
  });

  it("adds into the selected container", () => {
    const onChange = vi.fn();
    render(<Harness initial={emptySiteDocument()} onChange={onChange} />);
    fireEvent.click(palette().getByRole("button", { name: "Card" }));
    fireEvent.click(palette().getByRole("button", { name: "Badge" }));

    const doc = lastDocument(onChange);
    expect(doc.root).toEqual(["card-1"]);
    expect(doc.elements["card-1"]?.children).toEqual(["badge-1"]);
  });

  it("previews a title and subtitle with no text as the site heading they draw", () => {
    const textless: SiteDocument = {
      schemaVersion: 1,
      root: ["title-1", "subtitle-1"],
      elements: {
        "title-1": { type: "title", props: {} },
        "subtitle-1": { type: "subtitle", props: {} },
      },
    };
    render(<Harness initial={textless} onChange={vi.fn()} />);
    expect(page().getByText("(site title)")).toBeInTheDocument();
    expect(page().getByText("(site description)")).toBeInTheDocument();
  });

  it("previews literal title text, not the site hint", () => {
    render(<Harness initial={TWO} onChange={vi.fn()} />);
    expect(page().getByText("Narratives run")).toBeInTheDocument();
    expect(page().queryByText("(site title)")).toBeNull();
  });

  it("reorders with Move down", () => {
    const onChange = vi.fn();
    render(<Harness initial={TWO} onChange={onChange} />);

    fireEvent.click(page().getByRole("button", { name: "Move down Title" }));

    expect(lastDocument(onChange).root).toEqual(["subtitle-1", "title-1"]);
    expect(page().getByRole("button", { name: "Move down Title" })).toBeDisabled();
  });

  it("drops the row and its selection on Remove", () => {
    const onChange = vi.fn();
    render(<Harness initial={TWO} onChange={onChange} />);
    fireEvent.click(page().getByRole("button", { name: /^Title/ }));
    expect(settings().getByRole("heading", { name: "Title" })).toBeInTheDocument();

    fireEvent.click(page().getByRole("button", { name: "Remove Title" }));

    const doc = lastDocument(onChange);
    expect(doc.root).toEqual(["subtitle-1"]);
    expect(doc.elements["title-1"]).toBeUndefined();
    expect(page().queryByRole("button", { name: "Remove Title" })).toBeNull();
    expect(settings().getByText("Select an element to edit its settings.")).toBeInTheDocument();
  });

  it("writes a prop, then a data key that keeps the literal, and the plain literal when the key is cleared", () => {
    const onChange = vi.fn();
    render(<Harness initial={TWO} onChange={onChange} sampleData={{ heading: "Hello from data" }} />);
    fireEvent.click(page().getByRole("button", { name: /^Title/ }));

    // A title's text is optional (left out, the page draws the site's title), so it has no marker.
    const literal = settings().getByRole("textbox", { name: "Text" });
    fireEvent.change(literal, { target: { value: "December run" } });
    expect(lastDocument(onChange).elements["title-1"]?.props.text).toBe("December run");

    fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "heading" } });
    expect(lastDocument(onChange).elements["title-1"]?.props.text).toEqual({
      $data: "/heading",
      $literal: "December run",
    });
    // The literal field is still there, holding the literal.
    expect(settings().getByRole("textbox", { name: "Text" })).toHaveValue("December run");
    expect(settings().getByText('"Hello from data"')).toBeInTheDocument();
    expect(page().getByText("/heading")).toBeInTheDocument();

    fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "" } });
    expect(lastDocument(onChange).elements["title-1"]?.props.text).toBe("December run");
  });

  describe("a Data key never hides or moves the card's other fields (2.4)", () => {
    const DESCRIPTION: SiteDocument = {
      schemaVersion: 1,
      root: ["description-1"],
      elements: { "description-1": { type: "description", props: { text: "Hello there" } } },
    };
    const TEXT = /^Text\s*\(required\)$/;

    /** The card's fields in order: each label's text and each control's tag and name. */
    function fieldOrder(): string[] {
      const region = screen.getByRole("region", { name: "Settings" });
      return Array.from(region.querySelectorAll("label, input, textarea, select, button")).map((node) => {
        const el = node as HTMLElement;
        if (el.tagName === "LABEL") return `label:${el.textContent ?? ""}`;
        return `${el.tagName.toLowerCase()}:${el.getAttribute("aria-label") ?? el.textContent ?? ""}`;
      });
    }

    function openDescription(onChange = vi.fn()) {
      render(<Harness initial={DESCRIPTION} onChange={onChange} />);
      fireEvent.click(page().getByRole("button", { name: /^Description/ }));
      return onChange;
    }

    it("shows the Text field visible and editable while the Text data key is empty (2.4.1)", () => {
      const onChange = openDescription();
      const text = settings().getByRole("textbox", { name: TEXT });
      expect(text).toBeVisible();
      expect(text).toBeEnabled();
      expect(text).toHaveValue("Hello there");
      fireEvent.change(text, { target: { value: "Edited" } });
      expect(lastDocument(onChange).elements["description-1"]?.props.text).toBe("Edited");
    });

    it("keeps the Text field visible, editable and holding its literal after one character in the key (2.4.2)", () => {
      const onChange = openDescription();
      fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "d" } });
      expect(lastDocument(onChange).elements["description-1"]?.props.text).toEqual({
        $data: "/d",
        $literal: "Hello there",
      });
      const text = settings().getByRole("textbox", { name: TEXT });
      expect(text).toBeVisible();
      expect(text).toBeEnabled();
      expect(text).toHaveValue("Hello there");
    });

    it("keeps the Text field visible and editable with a longer key (2.4.3)", () => {
      openDescription();
      fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), {
        target: { value: "summary/description" },
      });
      const text = settings().getByRole("textbox", { name: TEXT });
      expect(text).toBeVisible();
      expect(text).toBeEnabled();
      expect(text).toHaveValue("Hello there");
    });

    it("has the same fields in the same order before a key, while it has one, and after it is cleared (2.4.4, 2.4.5)", () => {
      openDescription();
      const before = fieldOrder();
      const key = () => settings().getByRole("textbox", { name: "Text data key" });

      fireEvent.change(key(), { target: { value: "description" } });
      const filled = fieldOrder();
      fireEvent.change(key(), { target: { value: "" } });
      const cleared = fieldOrder();

      expect(before.length).toBeGreaterThan(2);
      expect(filled).toEqual(before);
      expect(cleared).toEqual(before);
    });

    it("changes nothing when the Data key is focused with nothing typed (2.4.6)", () => {
      const onChange = openDescription();
      const before = fieldOrder();
      fireEvent.focus(settings().getByRole("textbox", { name: "Text data key" }));
      expect(onChange).not.toHaveBeenCalled();
      expect(fieldOrder()).toEqual(before);
    });

    it("changes nothing when the Data key is blurred with no change (2.4.9)", () => {
      const onChange = openDescription();
      const key = settings().getByRole("textbox", { name: "Text data key" });
      const before = fieldOrder();
      fireEvent.focus(key);
      fireEvent.blur(key);
      expect(onChange).not.toHaveBeenCalled();
      expect(fieldOrder()).toEqual(before);
    });

    it("saves both the literal and the binding when the literal is edited while bound (2.4.8)", () => {
      const onChange = openDescription();
      fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "description" } });
      fireEvent.change(settings().getByRole("textbox", { name: TEXT }), { target: { value: "Until data comes" } });
      expect(lastDocument(onChange).elements["description-1"]?.props.text).toEqual({
        $data: "/description",
        $literal: "Until data comes",
      });
    });

    it("holds for a heading's text too (2.4.10)", () => {
      const onChange = vi.fn();
      const heading: SiteDocument = {
        schemaVersion: 1,
        root: ["heading-1"],
        elements: { "heading-1": { type: "heading", props: { text: "Results" } } },
      };
      render(<Harness initial={heading} onChange={onChange} />);
      fireEvent.click(page().getByRole("button", { name: /^Heading/ }));
      const before = fieldOrder();
      fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "h" } });
      expect(settings().getByRole("textbox", { name: TEXT })).toHaveValue("Results");
      expect(fieldOrder()).toEqual(before);
      expect(lastDocument(onChange).elements["heading-1"]?.props.text).toEqual({ $data: "/h", $literal: "Results" });
    });
  });

  describe("starters and the needs-the-prop list (2.3)", () => {
    it("adds Description, File link and List ready to save, with no needs-the-prop list (2.3.2)", () => {
      const onChange = vi.fn();
      render(<Harness initial={emptySiteDocument()} onChange={onChange} />);
      fireEvent.click(palette().getByRole("button", { name: "Description" }));
      fireEvent.click(palette().getByRole("button", { name: "File link" }));
      fireEvent.click(palette().getByRole("button", { name: "List" }));

      const doc = lastDocument(onChange);
      expect(doc.root).toEqual(["description-1", "file-link-1", "list-1"]);
      expect(typeof doc.elements["description-1"]?.props.text).toBe("string");
      expect((doc.elements["description-1"]?.props.text as string).length).toBeGreaterThan(0);
      expect(Array.isArray(doc.elements["list-1"]?.props.items)).toBe(true);
      expect((doc.elements["list-1"]?.props.items as unknown[]).length).toBeGreaterThan(0);
      // No file is chosen yet, and that is allowed.
      expect(Object.hasOwn(doc.elements["file-link-1"]?.props ?? {}, "file")).toBe(false);
      expect(withSiteStarters(doc)).toBe(doc);
      expect(screen.queryByText(/needs the prop/)).toBeNull();
    });

    it("fills an emptied Description text with its starter when the document is saved (2.3.4)", () => {
      const onChange = vi.fn();
      render(<Harness initial={emptySiteDocument()} onChange={onChange} />);
      fireEvent.click(palette().getByRole("button", { name: "Description" }));
      const starter = lastDocument(onChange).elements["description-1"]?.props.text;

      fireEvent.change(settings().getByRole("textbox", { name: /^Text\s*\(required\)$/ }), { target: { value: "" } });
      const emptied = lastDocument(onChange);
      expect(Object.hasOwn(emptied.elements["description-1"]?.props ?? {}, "text")).toBe(false);

      expect(withSiteStarters(emptied).elements["description-1"]?.props.text).toBe(starter);
      expect(screen.queryByText(/needs the prop/)).toBeNull();
    });

    it("fills an emptied List items with its starter items when the document is saved (2.3.5)", () => {
      const onChange = vi.fn();
      render(<Harness initial={emptySiteDocument()} onChange={onChange} />);
      fireEvent.click(palette().getByRole("button", { name: "List" }));
      const starter = lastDocument(onChange).elements["list-1"]?.props.items;

      fireEvent.change(settings().getByRole("textbox", { name: /^Items\s*\(required\)$/ }), { target: { value: "" } });
      const emptied = lastDocument(onChange);
      expect(Object.hasOwn(emptied.elements["list-1"]?.props ?? {}, "items")).toBe(false);

      expect(withSiteStarters(emptied).elements["list-1"]?.props.items).toEqual(starter);
    });

    it("leaves an emptied optional field empty when the document is saved (2.3.7)", () => {
      const onChange = vi.fn();
      const initial: SiteDocument = {
        schemaVersion: 1,
        root: ["callout-1"],
        elements: { "callout-1": { type: "callout", props: { text: "Note", title: "Heads up" } } },
      };
      render(<Harness initial={initial} onChange={onChange} />);
      fireEvent.click(page().getByRole("button", { name: /^Callout/ }));
      fireEvent.change(settings().getByRole("textbox", { name: "Title" }), { target: { value: "" } });
      const saved = withSiteStarters(lastDocument(onChange));
      expect(Object.hasOwn(saved.elements["callout-1"]?.props ?? {}, "title")).toBe(false);
      expect(saved.elements["callout-1"]?.props.text).toBe("Note");
    });
  });

  // Review fix f2: while its owner checks or saves the document, the arranger is read-only, so an
  // edit cannot land after the document was captured and be lost.
  it("is read-only and busy while disabled, and editable again once it is not", () => {
    const onChange = vi.fn();
    const { container, rerender } = render(<Harness initial={TWO} onChange={onChange} disabled />);

    const fieldset = container.querySelector("fieldset");
    expect(fieldset).not.toBeNull();
    expect(fieldset!.getAttribute("aria-busy")).toBe("true");

    const chip = palette().getByRole("button", { name: "Card" });
    expect(chip).toBeDisabled();
    expect(chip.getAttribute("draggable")).toBe("false");
    expect(page().getByRole("button", { name: "Remove Title" })).toBeDisabled();
    expect(page().getByRole("button", { name: "Move down Title" })).toBeDisabled();

    // Even a click that reaches a control changes nothing: apply() is a no-op while disabled.
    fireEvent.click(chip);
    fireEvent.click(page().getByRole("button", { name: "Remove Title" }));
    fireEvent.click(page().getByRole("button", { name: "Move down Title" }));
    expect(onChange).not.toHaveBeenCalled();
    expect(page().getByText(/2 elements/)).toBeInTheDocument();

    rerender(<Harness initial={TWO} onChange={onChange} disabled={false} />);
    expect(container.querySelector("fieldset")!.hasAttribute("aria-busy")).toBe(false);
    expect(palette().getByRole("button", { name: "Card" })).toBeEnabled();
    expect(palette().getByRole("button", { name: "Card" }).getAttribute("draggable")).toBe("true");
    expect(page().getByRole("button", { name: "Remove Title" })).toBeEnabled();

    fireEvent.click(page().getByRole("button", { name: "Remove Title" }));
    expect(onChange).toHaveBeenCalledTimes(1);
    expect(lastDocument(onChange).root).toEqual(["subtitle-1"]);
  });

  it("writes only valid JSON from a JSON field", () => {
    const onChange = vi.fn();
    const initial: SiteDocument = {
      schemaVersion: 1,
      root: ["list-1"],
      elements: { "list-1": { type: "list", props: { ordered: false } } },
    };
    render(<Harness initial={initial} onChange={onChange} />);
    fireEvent.click(page().getByRole("button", { name: /^List/ }));

    const field = settings().getByRole("textbox", { name: /^Items\s*\(required\)$/ });
    fireEvent.change(field, { target: { value: '["one",' } });
    expect(onChange).not.toHaveBeenCalled();
    expect(settings().getByRole("alert")).toBeInTheDocument();

    fireEvent.change(field, { target: { value: '["one", "two"]' } });
    expect(lastDocument(onChange).elements["list-1"]?.props.items).toEqual(["one", "two"]);
    expect(settings().queryByRole("alert")).toBeNull();
  });
});
