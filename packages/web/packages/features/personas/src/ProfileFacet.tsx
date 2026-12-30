"use client";

import { useId } from "react";
import { PERSONA_FIELDS, type PersonaDraft, type PersonaProfileSwitches } from "@adh-sdk/data/personas";
import { FieldGroup } from "@adh-sdk/ui/blocks";
import { Label } from "@adh-sdk/ui/components/label";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Switch } from "@adh-sdk/ui/components/switch";

/** The parts of a profile, each with its switch, as the field table describes them. */
const PARTS = PERSONA_FIELDS.filter((f) => f.kind === "switch");

/** What a private persona's address answers. */
const PRIVATE_CHOICES = [
  {
    value: false,
    label: "No profile",
    hint: "Its address answers as if there were no such persona.",
  },
  {
    value: true,
    label: "A profile with only its name",
    hint: "Anybody who opens its address sees its name and that it is private, and nothing else.",
  },
];

const WHO_SEES: Record<PersonaDraft["visibility"], string> = {
  public: "What anybody who opens this persona's profile sees.",
  hub: "What people signed in to the hub see on this persona's profile. Visitors who are not signed in cannot open it.",
  private: "What its profile will show if you make this persona visible to others.",
};

/**
 * The Profile topic of the persona editor: which parts of the persona its profile shows and, for a
 * private one, whether it has a profile at all. Draft fields like any other, saved by the editor's Save.
 */
export function ProfileFacet({
  draft,
  onChange,
}: {
  draft: Pick<PersonaDraft, "visibility" | keyof PersonaProfileSwitches>;
  onChange: (key: keyof PersonaProfileSwitches, value: boolean) => void;
}) {
  return (
    <div className="flex flex-col gap-4 px-6 py-4">
      {draft.visibility === "private" && (
        <FieldGroup title="This persona is private">
          <RadioGroup
            aria-label="Profile of a private persona"
            value={draft.showPrivateProfile}
            onValueChange={(value) => onChange("showPrivateProfile", value === true)}
          >
            {PRIVATE_CHOICES.map(({ value, label, hint }) => (
              <label key={label} className="flex cursor-pointer items-start gap-2.5 text-sm">
                <RadioGroupItem value={value} className="mt-0.5" />
                <span className="flex flex-col">
                  <span className="font-medium text-apt-text">{label}</span>
                  <span className="text-xs text-apt-text-muted">{hint}</span>
                </span>
              </label>
            ))}
          </RadioGroup>
          <p className="text-xs text-apt-text-muted">
            Either way it is listed nowhere, and only the people allowed to use it can chat with it.
          </p>
        </FieldGroup>
      )}
      <FieldGroup title="Shown on its profile">
        <p className="text-sm text-apt-text-muted">
          {WHO_SEES[draft.visibility]} Its name and address are always shown. The people who run this
          persona (whoever manages it, and whoever is given Run on it) see every part.
        </p>
        {PARTS.map((part) => (
          <PartSwitch
            key={part.key}
            label={part.label}
            hint={part.hint}
            checked={draft[part.key]}
            onChange={(value) => onChange(part.key, value)}
          />
        ))}
      </FieldGroup>
    </div>
  );
}

/** One part: its name and what showing it does, beside its switch. */
function PartSwitch({
  label,
  hint,
  checked,
  onChange,
}: {
  label: string;
  hint: string;
  checked: boolean;
  onChange: (value: boolean) => void;
}) {
  const id = useId();
  return (
    <div className="flex items-start justify-between gap-6">
      <div className="min-w-0">
        <Label htmlFor={id} className="text-sm font-medium text-apt-text">
          {label}
        </Label>
        <p id={`${id}-hint`} className="mt-0.5 text-xs text-apt-text-muted">
          {hint}
        </p>
      </div>
      <Switch
        id={id}
        aria-label={label}
        aria-describedby={`${id}-hint`}
        checked={checked}
        onCheckedChange={onChange}
      />
    </div>
  );
}
