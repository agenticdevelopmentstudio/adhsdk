"use client";

import { IdCard, Wrench } from "lucide-react";
import { DetailHeaderActions, StackGroupDetail, type GroupTopicItem } from "@adh-sdk/resource";
import { FieldGroup } from "@adh-sdk/ui/blocks";
import type { RunnablePersona } from "@adh-sdk/data/personas";
import { AbilitiesPanel } from "./AbilitiesPanel";

/**
 * A persona open for somebody who may RUN it and does not control it: who it is, to read, and its
 * abilities, which are a runner's to set. Not the editor with parts switched off: this view is handed
 * no prompt, personality, service or model (`RunnablePersona` has no such field), holds no draft and
 * has no Save, so nothing here can write an empty prompt over the real one. The backend refuses a
 * runner's write to the persona too.
 */
export function RunnerPersonaView({
  persona,
  activeSubtab,
  onSubtabChange,
}: {
  persona: RunnablePersona;
  /** As {@link PersonaEditor}'s: the sub-tab from the URL, and the way to route to another. */
  activeSubtab?: string;
  onSubtabChange?: (subtab: string | null) => void;
}) {
  const topics: GroupTopicItem[] = [
    {
      id: "identity",
      label: "Identity",
      icon: <IdCard size={16} aria-hidden />,
      render: () => (
        <div className="flex flex-col gap-4 px-6 py-4">
          <FieldGroup title="Identity">
            <dl className="grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 text-sm">
              <Fact label="Name" value={persona.name} />
              <Fact label="Slug" value={persona.slug} />
              <Fact label="Description" value={persona.description ?? "None"} />
            </dl>
            <p className="text-sm text-apt-text-muted">
              You can run this persona. Its prompt and settings are shown to the people who manage it.
            </p>
          </FieldGroup>
        </div>
      ),
    },
    {
      id: "abilities",
      label: "Abilities",
      icon: <Wrench size={16} aria-hidden />,
      render: () => (
        <div className="flex min-h-0 min-w-0 flex-1 flex-col gap-4 overflow-y-auto px-6 py-4">
          <AbilitiesPanel personaId={persona.id} />
        </div>
      ),
    },
  ];
  return (
    <StackGroupDetail
      levelId="persona-topics"
      title={persona.name || "Persona"}
      items={topics}
      leafHeader={
        <DetailHeaderActions
          api={{
            method: "GET",
            path: "/v1/personas/{id}/tools",
            pathValues: { id: persona.id },
            title: "Persona tools API",
          }}
        />
      }
      urlSelection={
        onSubtabChange
          ? { selectedId: activeSubtab ?? null, onSelect: onSubtabChange }
          : undefined
      }
    />
  );
}

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <>
      <dt className="text-apt-text-muted">{label}</dt>
      <dd className="min-w-0 break-words text-apt-text">{value}</dd>
    </>
  );
}
