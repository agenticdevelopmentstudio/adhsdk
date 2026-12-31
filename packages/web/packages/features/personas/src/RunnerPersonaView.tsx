"use client";

import type { ReactNode } from "react";
import { useQuery } from "@tanstack/react-query";
import { Drama, IdCard, Target, Wrench } from "lucide-react";
import { readTokenSubject } from "@adh-sdk/data";
import { DetailHeaderActions, StackGroupDetail, type GroupTopicItem } from "@adh-sdk/resource";
import { FieldGroup } from "@adh-sdk/ui/blocks";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import type { RunnablePersona, RunnablePersonaDetail } from "@adh-sdk/data/personas";
import { AbilitiesPanel } from "./AbilitiesPanel";
import { runnablePersonaQuery } from "./first-read";

/**
 * A persona open for somebody who may RUN it and does not control it: who it is and what it is told
 * (its prompt, character, voice and examples) and the abilities it holds, all of it to read. Not the
 * editor with parts switched off: this view holds no draft, has no field to type in, no switch and no
 * Save, so nothing here can write over the persona. The backend refuses a runner's write to it too,
 * its abilities included: those are set by its owner or an administrator of its organization.
 *
 * The list row it opens from is light, so the prompt is read here, on opening; until it lands its
 * topics say so, and a failed read says why, rather than showing a prompt that looks empty.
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
  const opened = useQuery(runnablePersonaQuery(readTokenSubject(), persona.id));
  const told = (render: (p: RunnablePersonaDetail) => ReactNode) => (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col gap-4 overflow-y-auto px-6 py-4">
      {opened.data ? (
        render(opened.data)
      ) : opened.error ? (
        <ErrorText
          error={opened.error instanceof Error ? opened.error.message : "Failed to load the persona."}
        />
      ) : (
        <p className="text-sm text-apt-text-muted">Loading…</p>
      )}
    </div>
  );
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
              {persona.sharedByName && (
                <Fact
                  label="Shared by"
                  value={
                    persona.sharedBy && persona.sharedBy !== persona.sharedByName
                      ? `${persona.sharedByName} (${persona.sharedBy})`
                      : persona.sharedByName
                  }
                />
              )}
              <Fact label="Description" value={persona.description ?? "None"} />
            </dl>
            <p className="text-sm text-apt-text-muted">
              You can run this persona and see its abilities. The people who manage it change them and
              the rest.
            </p>
          </FieldGroup>
        </div>
      ),
    },
    {
      id: "personality",
      label: "Personality",
      icon: <Drama size={16} aria-hidden />,
      render: () =>
        told((p) => (
          <>
            <Told title="Character" text={p.character} />
            <Told title="Voice" text={p.voice} />
            <Told title="Examples" text={p.examples} />
          </>
        )),
    },
    {
      id: "purpose",
      label: "Purpose",
      icon: <Target size={16} aria-hidden />,
      render: () => told((p) => <Told title="Purpose" text={p.modelPrompt} />),
    },
    {
      id: "abilities",
      label: "Abilities",
      icon: <Wrench size={16} aria-hidden />,
      render: () => (
        <div className="flex min-h-0 min-w-0 flex-1 flex-col gap-4 overflow-y-auto px-6 py-4">
          <AbilitiesPanel personaId={persona.id} readOnly />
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

/** Text the persona is told, as written: its lines kept, and "None" where there is none. */
function Told({ title, text }: { title: string; text: string | null }) {
  return (
    <FieldGroup title={title}>
      {text?.trim() ? (
        <p className="whitespace-pre-wrap break-words text-sm text-apt-text">{text}</p>
      ) : (
        <p className="text-sm text-apt-text-muted">None</p>
      )}
    </FieldGroup>
  );
}
