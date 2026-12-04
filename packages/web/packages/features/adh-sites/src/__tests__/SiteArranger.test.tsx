// @vitest-environment jsdom
// SiteArranger: a palette click adds a row and reports the document, Move down reorders, Remove
// drops the row and its selection, and the settings column writes a prop and a data key (and puts
// the literal back when the key is cleared). The arranger is controlled, so a small harness holds
// the document the way the wizard and the layout view do.
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { useState } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { SiteDocument } from "@adh-sdk/site-renderer";

import { SiteArranger } from "../SiteArranger";
import { emptySiteDocument } from "../site-document-edit";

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

  it("writes a prop, a data key, and the literal back when the key is cleared", () => {
    const onChange = vi.fn();
    render(<Harness initial={TWO} onChange={onChange} sampleData={{ heading: "Hello from data" }} />);
    fireEvent.click(page().getByRole("button", { name: /^Title/ }));

    // A title's text is optional (left out, the page draws the site's title), so it has no marker.
    const literal = settings().getByRole("textbox", { name: "Text" });
    fireEvent.change(literal, { target: { value: "December run" } });
    expect(lastDocument(onChange).elements["title-1"]?.props.text).toBe("December run");

    fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "heading" } });
    expect(lastDocument(onChange).elements["title-1"]?.props.text).toEqual({ $data: "/heading" });
    expect(settings().queryByRole("textbox", { name: /\(required\)$/ })).toBeNull();
    expect(settings().getByText('"Hello from data"')).toBeInTheDocument();
    expect(page().getByText("/heading")).toBeInTheDocument();

    fireEvent.change(settings().getByRole("textbox", { name: "Text data key" }), { target: { value: "" } });
    expect(lastDocument(onChange).elements["title-1"]?.props.text).toBe("December run");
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
