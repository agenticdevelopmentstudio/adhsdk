import type { PersonaProfileSwitches } from "./wire";

export type { PersonaProfileSwitches } from "./wire";

/** What a new persona shows: every part, and, while it is private, no profile at all. The same as the
 *  backend's column defaults, which are what decide it for a persona saved without them. */
export const PROFILE_SWITCH_DEFAULTS: PersonaProfileSwitches = {
  showDescription: true,
  showAvatar: true,
  showPrompt: true,
  showVoice: true,
  showCharacter: true,
  showExamples: true,
  showModel: true,
  showChat: true,
  showStatistics: true,
  showPrivateProfile: false,
};

/** The switches of a persona row, a new persona's where a backend from before them sends none. */
export function profileSwitchesOf(row: Partial<PersonaProfileSwitches>): PersonaProfileSwitches {
  const out = { ...PROFILE_SWITCH_DEFAULTS };
  for (const key of Object.keys(out) as (keyof PersonaProfileSwitches)[]) out[key] = row[key] ?? out[key];
  return out;
}
