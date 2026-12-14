"use client";

// One content prop's field in the Data topic's Edit dialog, drawn by its shape
// (`siteDataEditorKind`): a text field, a text area for long text and Markdown, rows that add and
// remove for a list of strings, number fields for a number or a number group (a progress bar's
// done and total), a switch or a select for a bound boolean or enum, and a JSON text area for any
// other structured value. Every change reports the value and, when it is refused, the sentence
// that says why (not JSON, or not the element's shape): the dialog holds Save while any field is
// refused. The field keeps its own draft, so a JSON text that does not parse yet stays as typed.

import { useId, useState, type ReactElement } from "react";
import { Plus, X } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { Select } from "@adh-sdk/ui/components/select";
import { Switch } from "@adh-sdk/ui/components/switch";
import { Textarea } from "@adh-sdk/ui/components/textarea";
import { sitePropEnum } from "./site-prop-kind";
import {
  parseSiteJson,
  siteNumberGroupMembers,
  sitePropLabel,
  siteTextValue,
  siteValueFault,
  type SiteContentProp,
} from "./site-data-edit";

/** The sentence a data-bound field gets when it is left empty: a key's value can't be nothing. */
export const NEEDS_A_VALUE = "This needs a value.";

export interface SiteValueEditorProps {
  /** The element's catalog name, for the refusal's sentence: "Table". */
  elementName: string;
  prop: SiteContentProp;
  /** The value the prop shows now. */
  initial: unknown;
  /** The field changed: its value (undefined when emptied) and the refusal, or null when it fits. */
  onChange: (value: unknown, fault: string | null) => void;
}

/** A value's refusal: empty on a data key, else the element's shape. */
function faultOf(elementName: string, prop: SiteContentProp, value: unknown): string | null {
  if (value === undefined) return prop.source.kind === "data" ? NEEDS_A_VALUE : null;
  return siteValueFault(elementName, prop.prop, value);
}

/** A value as editable text: strings and numbers as they are, anything else empty. */
function textOf(value: unknown): string {
  return typeof value === "string" || typeof value === "number" ? String(value) : "";
}

export function SiteValueEditor({ elementName, prop, initial, onChange }: SiteValueEditorProps): ReactElement {
  const id = useId();
  const [fault, setFault] = useState<string | null>(null);
  const report = (value: unknown, refused?: string | null) => {
    const next = refused !== undefined ? refused : faultOf(elementName, prop, value);
    setFault(next);
    onChange(value, next);
  };
  const where =
    prop.source.kind === "data" ? (
      <>
        Data key <code className="font-mono text-apt-text">{prop.source.key}</code>: the page shows it as soon as
        it saves.
      </>
    ) : (
      "Saved in the page's layout."
    );

  return (
    <div className="flex flex-col gap-1.5" data-prop={prop.name}>
      <Label htmlFor={id} className="text-xs text-apt-text-muted">
        {prop.label}
      </Label>
      <Field id={id} prop={prop} initial={initial} invalid={fault !== null} report={report} />
      {fault !== null ? (
        <p id={`${id}-fault`} role="alert" className="text-[11px] text-apt-red">
          {fault}
        </p>
      ) : null}
      <p className="text-[11px] leading-snug text-apt-text-dim">{where}</p>
    </div>
  );
}

interface FieldProps {
  id: string;
  prop: SiteContentProp;
  initial: unknown;
  invalid: boolean;
  /** A new value; a refusal passed here overrides the shape check (a JSON text that doesn't parse). */
  report: (value: unknown, refused?: string | null) => void;
}

function Field({ id, prop, initial, invalid, report }: FieldProps): ReactElement {
  const aria = { "aria-invalid": invalid || undefined, "aria-describedby": invalid ? `${id}-fault` : undefined };
  switch (prop.editor) {
    case "longText":
      return <TextField id={id} prop={prop} initial={initial} report={report} multiline aria={aria} />;
    case "text":
      return <TextField id={id} prop={prop} initial={initial} report={report} aria={aria} />;
    case "enum":
      return <EnumField id={id} prop={prop} initial={initial} report={report} />;
    case "boolean":
      return <BooleanField id={id} initial={initial} report={report} />;
    case "number":
      return <NumberField id={id} initial={initial} report={(value) => report(value)} aria={aria} />;
    case "numberGroup":
      return <NumberGroupField id={id} prop={prop} initial={initial} report={report} />;
    case "stringList":
      return <StringListField id={id} prop={prop} initial={initial} report={report} />;
    default:
      return <JsonField id={id} initial={initial} report={report} aria={aria} />;
  }
}

type Aria = { "aria-invalid": true | undefined; "aria-describedby": string | undefined };

function TextField({
  id,
  prop,
  initial,
  report,
  multiline = false,
  aria,
}: {
  id: string;
  prop: SiteContentProp;
  initial: unknown;
  report: FieldProps["report"];
  multiline?: boolean;
  aria: Aria;
}) {
  const [text, setText] = useState(() => textOf(initial));
  const change = (typed: string) => {
    setText(typed);
    report(siteTextValue(prop.prop, typed, initial));
  };
  return multiline ? (
    <Textarea id={id} value={text} rows={prop.markdown ? 8 : 4} onChange={(e) => change(e.target.value)} {...aria} />
  ) : (
    <Input id={id} value={text} onChange={(e) => change(e.target.value)} {...aria} />
  );
}

function EnumField({
  id,
  prop,
  initial,
  report,
}: {
  id: string;
  prop: SiteContentProp;
  initial: unknown;
  report: FieldProps["report"];
}) {
  const [value, setValue] = useState(() => (typeof initial === "string" ? initial : ""));
  return (
    <Select
      id={id}
      value={value}
      onChange={(event) => {
        setValue(event.target.value);
        report(event.target.value === "" ? undefined : event.target.value);
      }}
    >
      <option value="">Not set</option>
      {sitePropEnum(prop.prop).map((option) => (
        <option key={option} value={option}>
          {option}
        </option>
      ))}
    </Select>
  );
}

function BooleanField({ id, initial, report }: { id: string; initial: unknown; report: FieldProps["report"] }) {
  const [checked, setChecked] = useState(() => initial === true);
  return (
    <Switch
      id={id}
      checked={checked}
      onCheckedChange={(next) => {
        setChecked(next);
        report(next);
      }}
    />
  );
}

/** A number from a number field's text: undefined when blank, NaN when it doesn't read as one. */
function numberOf(typed: string): number | undefined {
  return typed.trim() === "" ? undefined : Number(typed);
}

function NumberField({
  id,
  initial,
  report,
  aria,
}: {
  id: string;
  initial: unknown;
  report: (value: unknown) => void;
  aria: Aria;
}) {
  const [text, setText] = useState(() => (typeof initial === "number" ? String(initial) : ""));
  return (
    <Input
      id={id}
      type="number"
      value={text}
      onChange={(event) => {
        setText(event.target.value);
        report(numberOf(event.target.value));
      }}
      {...aria}
    />
  );
}

/** A number group (a progress bar's `{ done, total }`): one number field per member. */
function NumberGroupField({
  id,
  prop,
  initial,
  report,
}: {
  id: string;
  prop: SiteContentProp;
  initial: unknown;
  report: FieldProps["report"];
}) {
  const members = siteNumberGroupMembers(prop.prop);
  const held = typeof initial === "object" && initial !== null && !Array.isArray(initial) ? (initial as Record<string, unknown>) : {};
  const [texts, setTexts] = useState<Record<string, string>>(() =>
    Object.fromEntries(members.map((name) => [name, typeof held[name] === "number" ? String(held[name]) : ""])),
  );
  const change = (name: string, typed: string) => {
    const next = { ...texts, [name]: typed };
    setTexts(next);
    const value: Record<string, number> = {};
    for (const member of members) {
      const number = numberOf(next[member] ?? "");
      if (number !== undefined) value[member] = number;
    }
    report(value);
  };
  return (
    <div className="flex flex-wrap gap-3" role="group" aria-label={prop.label}>
      {members.map((name, i) => (
        <div key={name} className="flex min-w-[7rem] flex-1 flex-col gap-1">
          <Label htmlFor={i === 0 ? id : `${id}-${name}`} className="text-[11px] font-normal text-apt-text-dim">
            {sitePropLabel(name)}
          </Label>
          <Input
            id={i === 0 ? id : `${id}-${name}`}
            type="number"
            value={texts[name] ?? ""}
            onChange={(event) => change(name, event.target.value)}
          />
        </div>
      ))}
    </div>
  );
}

/** A list of strings: one text field per item, each removable, and Add item under them. */
function StringListField({
  id,
  prop,
  initial,
  report,
}: {
  id: string;
  prop: SiteContentProp;
  initial: unknown;
  report: FieldProps["report"];
}) {
  const [items, setItems] = useState<string[]>(() =>
    Array.isArray(initial) ? initial.map((item) => (typeof item === "string" ? item : JSON.stringify(item))) : [],
  );
  const change = (next: string[]) => {
    setItems(next);
    report(next);
  };
  const noun = prop.label.toLowerCase();
  return (
    <div className="flex flex-col gap-1.5" id={id} role="group" aria-label={prop.label}>
      {items.map((item, i) => (
        <div key={i} className="flex items-center gap-1.5">
          <Input
            aria-label={`${prop.label} ${i + 1}`}
            value={item}
            onChange={(event) => change(items.map((old, j) => (j === i ? event.target.value : old)))}
          />
          <Button
            type="button"
            variant="ghost"
            size="icon-sm"
            aria-label={`Remove ${noun} ${i + 1}`}
            onClick={() => change(items.filter((_, j) => j !== i))}
          >
            <X aria-hidden />
          </Button>
        </div>
      ))}
      <div>
        <Button type="button" variant="outline" size="xs" onClick={() => change([...items, ""])}>
          <Plus aria-hidden />
          Add item
        </Button>
      </div>
    </div>
  );
}

/** Any other structured value, as JSON text: refused while it doesn't parse or doesn't fit. */
function JsonField({
  id,
  initial,
  report,
  aria,
}: {
  id: string;
  initial: unknown;
  report: FieldProps["report"];
  aria: Aria;
}) {
  const [draft, setDraft] = useState(() => (initial === undefined ? "" : JSON.stringify(initial, null, 2)));
  return (
    <Textarea
      id={id}
      value={draft}
      rows={8}
      spellCheck={false}
      className="font-mono text-xs"
      onChange={(event) => {
        const typed = event.target.value;
        setDraft(typed);
        if (typed.trim() === "") {
          report(undefined);
          return;
        }
        const parsed = parseSiteJson(typed);
        if (parsed.ok) report(parsed.value);
        else report(undefined, parsed.fault);
      }}
      {...aria}
    />
  );
}
