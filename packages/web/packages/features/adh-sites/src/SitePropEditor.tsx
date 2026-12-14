"use client";

// The arranger's settings column: the selected element's props, one field per catalog prop, drawn
// by `sitePropKind`. A bindable prop also has a Data key field beside its literal field, and both
// stay visible and editable whatever the key holds: a card's fields never appear, vanish or move.
// Filling the key writes a binding that keeps the literal (`{ "$data": "/progress", "$literal":
// "…" }`), so the literal is what the page shows until the key has data; editing the literal while
// bound updates `$literal`; clearing the key writes the plain literal back. Focus changes nothing.
// The editor holds no document: it reports each prop change upward, and the arranger turns it into
// `setSiteElementProp`. Keyed by element id by its caller, so a JSON draft never leaks from one
// element to the next.

import { useId, useState, type ReactElement, type ReactNode } from "react";
import { SlidersVertical, Trash2 } from "lucide-react";
import { bindingLiteral, isBinding, resolvePointer, siteBinding } from "@adh-sdk/site-renderer";
import type { SiteCatalogElement, SiteCatalogProp, SiteElement } from "@adh-sdk/site-renderer";
import { Button } from "@adh-sdk/ui/components/button";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { Select } from "@adh-sdk/ui/components/select";
import { Switch } from "@adh-sdk/ui/components/switch";
import { Textarea } from "@adh-sdk/ui/components/textarea";

import { sitePropEnum, sitePropKind } from "./site-prop-kind";

export interface SitePropEditorProps {
  /** The element being edited. */
  element: SiteElement;
  /** Its catalog entry; undefined for a type the catalog does not know, which can only be removed. */
  catalogElement: SiteCatalogElement | undefined;
  /** The template's sample data, read for the Data key hint. */
  sampleData?: unknown;
  /** One prop changed: its new value, or undefined to delete it. */
  onChange: (name: string, value: unknown) => void;
  /** The panel's "Remove element". */
  onRemove: () => void;
}

/** The longest sample value the Data key hint quotes before cutting it short. */
const HINT_VALUE_MAX = 80;

/** `showPercent` as "Show percent": a prop's name, read as a label. */
function propLabel(name: string): string {
  const words = name.replace(/([a-z0-9])([A-Z])/g, "$1 $2").toLowerCase();
  return words.charAt(0).toUpperCase() + words.slice(1);
}

/** A sample value as the hint quotes it: compact JSON, cut short past {@link HINT_VALUE_MAX}. */
function quoteValue(value: unknown): string {
  const text = JSON.stringify(value) ?? String(value);
  return text.length > HINT_VALUE_MAX ? `${text.slice(0, HINT_VALUE_MAX - 1)}…` : text;
}

/** A pointer from what was typed in a Data key field: `progress` and `/progress` both read `/progress`. */
function pointerFrom(typed: string): string {
  return typed.startsWith("/") ? typed : `/${typed}`;
}

/** A prop's literal: the value itself, or the literal a binding carries beside its pointer. */
function literalOf(value: unknown): unknown {
  return isBinding(value) ? bindingLiteral(value) : value;
}

export function SitePropEditor({ element, catalogElement, sampleData, onChange, onRemove }: SitePropEditorProps): ReactElement {
  // A typed key binds the prop and keeps its literal; a cleared key leaves the plain literal.
  const setDataKey = (prop: SiteCatalogProp, typed: string) => {
    const literal = literalOf(element.props[prop.name]);
    onChange(prop.name, typed === "" ? literal : siteBinding(pointerFrom(typed), literal));
  };

  // The literal field writes the prop itself, or, while bound, the binding's `$literal`.
  const setLiteral = (prop: SiteCatalogProp, literal: unknown) => {
    const current = element.props[prop.name];
    onChange(prop.name, isBinding(current) ? siteBinding(current.$data, literal) : literal);
  };

  return (
    <div className="flex flex-col">
      <div className="flex items-center gap-2 border-b border-apt-border px-3 py-2 text-sm font-semibold text-apt-text">
        <SlidersVertical className="size-3.5 text-apt-text-muted" aria-hidden />
        <h3 className="min-w-0 truncate">{catalogElement?.name ?? element.type}</h3>
      </div>
      <div className="flex flex-col gap-4 px-3 pt-3 pb-4">
        {catalogElement ? (
          catalogElement.props.length > 0 ? (
            catalogElement.props.map((prop) => (
              <PropField
                key={prop.name}
                prop={prop}
                value={element.props[prop.name]}
                sampleData={sampleData}
                onChange={(value) => setLiteral(prop, value)}
                onDataKey={(typed) => setDataKey(prop, typed)}
              />
            ))
          ) : (
            <p className="text-xs text-apt-text-muted">This element has no settings.</p>
          )
        ) : (
          <p className="text-xs text-apt-text-muted">
            The catalog does not know this element, so it has no settings here.
          </p>
        )}
        <div>
          <Button type="button" variant="destructive" size="xs" onClick={onRemove}>
            <Trash2 aria-hidden />
            Remove element
          </Button>
        </div>
      </div>
    </div>
  );
}

/**
 * One prop: its label, its literal field and, when bindable, its Data key, always in that order and
 * all of them drawn whether or not the key holds anything. `onChange` takes the new literal.
 */
function PropField({
  prop,
  value,
  sampleData,
  onChange,
  onDataKey,
}: {
  prop: SiteCatalogProp;
  value: unknown;
  sampleData: unknown;
  onChange: (value: unknown) => void;
  onDataKey: (typed: string) => void;
}) {
  const id = useId();
  const kind = sitePropKind(prop);
  const bound = isBinding(value) ? value.$data : null;
  const literal = literalOf(value);
  const label = propLabel(prop.name);

  if (kind === "boolean") {
    return (
      <div className="flex flex-col gap-1">
        <div className="flex items-center gap-2">
          <Switch
            id={id}
            checked={typeof literal === "boolean" ? literal : prop.default === true}
            onCheckedChange={(checked) => onChange(checked)}
            aria-describedby={`${id}-hint`}
          />
          <Label htmlFor={id} className="text-xs font-normal">
            {label}
            <Required required={prop.required} />
          </Label>
        </div>
        <Hint id={`${id}-hint`}>{prop.description}</Hint>
      </div>
    );
  }

  const sample = bound !== null ? resolvePointer(sampleData, bound) : undefined;
  return (
    <div className="flex flex-col gap-1.5">
      <Label htmlFor={id} className="text-xs text-apt-text-muted">
        {label}
        <Required required={prop.required} />
      </Label>
      <LiteralField id={id} prop={prop} value={literal} onChange={onChange} />
      {!prop.bindable && <Hint>{prop.description}</Hint>}
      {prop.bindable && (
        <>
          <Label htmlFor={`${id}-key`} className="text-[11px] font-normal text-apt-text-dim">
            Data key
          </Label>
          <Input
            id={`${id}-key`}
            aria-label={`${label} data key`}
            value={bound ?? ""}
            placeholder="/key"
            spellCheck={false}
            className="font-mono text-xs"
            onChange={(event) => onDataKey(event.target.value)}
            aria-describedby={`${id}-key-hint`}
          />
          <Hint id={`${id}-key-hint`}>
            {sample !== undefined ? (
              <>
                Reads <code className="font-mono text-apt-text">{quoteValue(sample)}</code> from this key.
              </>
            ) : (
              prop.description
            )}
          </Hint>
        </>
      )}
    </div>
  );
}

/** The literal's own field, by the prop's kind. Blank deletes the prop. */
function LiteralField({
  id,
  prop,
  value,
  onChange,
}: {
  id: string;
  prop: SiteCatalogProp;
  value: unknown;
  onChange: (value: unknown) => void;
}) {
  const kind = sitePropKind(prop);
  const text = typeof value === "string" || typeof value === "number" ? String(value) : "";
  switch (kind) {
    case "longText":
      return (
        <Textarea
          id={id}
          value={text}
          rows={4}
          onChange={(event) => onChange(event.target.value === "" ? undefined : event.target.value)}
        />
      );
    case "enum": {
      const unset = prop.default !== null ? `Default (${String(prop.default)})` : "Not set";
      return (
        <Select
          id={id}
          value={typeof value === "string" ? value : ""}
          onChange={(event) => onChange(event.target.value === "" ? undefined : event.target.value)}
        >
          <option value="">{unset}</option>
          {sitePropEnum(prop).map((option) => (
            <option key={option} value={option}>
              {option}
            </option>
          ))}
        </Select>
      );
    }
    case "number":
      return (
        <Input
          id={id}
          type="number"
          value={typeof value === "number" ? String(value) : ""}
          placeholder={typeof prop.default === "number" ? String(prop.default) : undefined}
          onChange={(event) => {
            const typed = event.target.value;
            const number = Number(typed);
            if (typed === "") onChange(undefined);
            else if (Number.isFinite(number)) onChange(number);
          }}
        />
      );
    case "json":
      return <JsonField id={id} value={value} onChange={onChange} />;
    default:
      return (
        <Input
          id={id}
          value={text}
          onChange={(event) => onChange(event.target.value === "" ? undefined : event.target.value)}
        />
      );
  }
}

/** A JSON text area: it keeps what was typed, shows a parse error, and writes only valid JSON. */
function JsonField({ id, value, onChange }: { id: string; value: unknown; onChange: (value: unknown) => void }) {
  const [draft, setDraft] = useState(() => (value === undefined ? "" : JSON.stringify(value, null, 2)));
  const [error, setError] = useState<string | null>(null);
  return (
    <>
      <Textarea
        id={id}
        value={draft}
        rows={5}
        spellCheck={false}
        className="font-mono text-xs"
        aria-invalid={error !== null || undefined}
        aria-describedby={error !== null ? `${id}-error` : undefined}
        onChange={(event) => {
          const typed = event.target.value;
          setDraft(typed);
          if (typed.trim() === "") {
            setError(null);
            onChange(undefined);
            return;
          }
          try {
            const parsed: unknown = JSON.parse(typed);
            setError(null);
            onChange(parsed);
          } catch (err) {
            setError(err instanceof Error ? err.message : "This is not valid JSON.");
          }
        }}
      />
      {error !== null && (
        <p id={`${id}-error`} role="alert" className="text-[11px] text-apt-red">
          {error}
        </p>
      )}
    </>
  );
}

function Required({ required }: { required: boolean }) {
  if (!required) return null;
  return (
    <span className="text-apt-red">
      <span aria-hidden>*</span>
      <span className="sr-only">(required)</span>
    </span>
  );
}

function Hint({ id, children }: { id?: string; children: ReactNode }) {
  return (
    <p id={id} className="text-[11px] leading-snug text-apt-text-dim">
      {children}
    </p>
  );
}
