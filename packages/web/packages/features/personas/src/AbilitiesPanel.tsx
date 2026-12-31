"use client";

import { useId, useMemo } from "react";
import { useAction } from "@adh-sdk/crud";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { Checkbox } from "@adh-sdk/ui/components/checkbox";
import { Switch } from "@adh-sdk/ui/components/switch";
import { FieldGroup } from "@adh-sdk/ui/blocks/field-group";
import { personaToolsApi, type ToolCatalogItem } from "@adh-sdk/data/personas";
import { groupBySource } from "./agent-tool-source";
import { PERSONA_TOOLS_CACHE } from "./interests-cache";
import { useOptimisticRowActions } from "./useOptimisticRowActions";

/**
 * The persona editor's Abilities facet — what tools THIS persona HAS. Grant/revoke each tool in
 * its self-context catalog (a ticked box = granted) and, for a granted tool, flip its per-tool
 * autonomy opt-out (an autonomous tool skips the human decision queue — see PermissionsPanel,
 * which owns that queue plus the may_act context grants for WHERE/AS-WHAT the persona may use
 * these tools). Carved from the old workspace AgentToolsPanel's tool-list half, scoped to a
 * `personaId` prop instead of an agent-picker dropdown.
 *
 * Grant and autonomy mutations are optimistic: the row flips instantly and reverts if the
 * request rejects, reconciling from the server's response on success. The cached load + per-row
 * busy-tracking + optimistic-mutate/revert machine is the shared `useOptimisticRowActions` hook
 * (#11) — see its doc comment for the race-safety guarantees on a persona switch. The catalog is
 * cached per persona, so clicking back to a persona shows its tools on the first frame and
 * re-reads behind them.
 *
 * READ-ONLY for somebody who may not set them, since the backend refuses their write (403): only the
 * persona's owner, or an administrator of the organization that owns it, sets its tools. It then lists
 * the tools the persona holds and offers no box and no switch. `readOnly` is for a host that knows
 * (the view of somebody who only runs the persona). The editor does not know: it opens for whoever
 * controls the persona, its maker included, who may administer nothing, so there the catalog says it
 * on its rows (`mayChange`). A backend that predates the field leaves the switches on.
 */
export function AbilitiesPanel({
  personaId,
  readOnly = false,
}: {
  personaId: string;
  readOnly?: boolean;
}) {
  // Base id for the per-tool rows (checkbox ↔ its tool-name label).
  const rowIdPrefix = useId();
  const { error, run } = useAction();
  const {
    rows: tools,
    loadError,
    busy: busyTools,
    runRowMutation,
  } = useOptimisticRowActions<ToolCatalogItem>(
    PERSONA_TOOLS_CACHE,
    personaId,
    (id) => personaToolsApi.list(id),
    (t) => t.toolName,
  );

  // Optimistically flip `granted` (clearing autonomy on revoke, since an ungranted tool can't be
  // autonomous), fire the grant/revoke, and restore the prior row on failure.
  function toggleGrant(item: ToolCatalogItem, granted: boolean) {
    runRowMutation(
      item,
      { ...item, granted, autonomous: granted ? item.autonomous : false },
      async () => {
        if (granted) await personaToolsApi.grant(personaId, item.toolName);
        else await personaToolsApi.revoke(personaId, item.toolName);
      },
      run,
    );
  }

  // Optimistically flip the per-tool autonomy opt-out; reconcile from the returned grant, or
  // restore the prior row on failure.
  function toggleAutonomy(item: ToolCatalogItem, autonomous: boolean) {
    runRowMutation(
      item,
      { ...item, autonomous },
      async () => {
        const grant = await personaToolsApi.setAutonomy(personaId, item.toolName, autonomous);
        return { ...item, autonomous: grant.autonomous };
      },
      run,
    );
  }

  // Group the catalog by source so built-ins and each external source read as their own section.
  const locked = readOnly || (tools ?? []).some((t) => t.mayChange === false);
  const groups = useMemo(
    () =>
      groupBySource(locked ? (tools ?? []).filter((t) => t.granted) : (tools ?? []), (t) => t.source),
    [tools, locked],
  );

  return (
    <FieldGroup title="Abilities">
      {/* The API affordance for this persona lives in PersonaEditor's leafHeader (the persisted
          persona's ButtonBar `api`), one button per header — not here. */}
      <ErrorText error={loadError ?? error} />
      {locked && (
        <p className="text-sm text-apt-text-muted">
          Only the persona&apos;s owner, or an administrator of the organization that owns it, changes
          its abilities.
        </p>
      )}
      {tools === null ? (
        // A failed read leaves the catalog null too, and the banner above already says why — so
        // this must neither go on claiming the list is on its way nor call the catalog empty.
        loadError === null && <p className="text-sm text-apt-text-muted">Loading…</p>
      ) : tools.length === 0 ? (
        <p className="text-sm text-apt-text-muted">No tools available.</p>
      ) : groups.length === 0 ? (
        <p className="text-sm text-apt-text-muted">This persona holds no tools.</p>
      ) : (
        <div className="flex flex-col gap-4">
          {groups.map(([label, rows]) => (
            <div key={label} className="flex flex-col gap-2">
              <h4 className="font-mono text-[0.7rem] uppercase tracking-wider text-apt-text-muted">
                {label}
              </h4>
              <ul className="flex flex-col gap-2">
                {rows.map((tool) => {
                  const rowId = `${rowIdPrefix}-${tool.toolName}`;
                  // Disable only the row that's mid-mutation, so its box can't be
                  // re-clicked while its grant/revoke is in flight; other rows stay live.
                  const rowBusy = busyTools.has(tool.toolName);
                  return (
                    <li
                      key={tool.toolName}
                      className="flex items-start justify-between gap-3 rounded-lg border border-apt-border p-3"
                    >
                      <div className="flex min-w-0 flex-1 items-start gap-2">
                        {!locked && (
                          <Checkbox
                            id={rowId}
                            checked={tool.granted}
                            disabled={rowBusy}
                            onCheckedChange={(checked) => toggleGrant(tool, checked)}
                            aria-label={`grant ${tool.displayName || tool.toolName}`}
                          />
                        )}
                        {/* Human-readable label leads (the checkbox's accessible name); the
                            description + raw mono tool name are demoted siblings OUTSIDE the label
                            so the row reads as product copy, not an identifier. displayName falls
                            back to toolName for an uncataloged tool. */}
                        <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                          {locked ? (
                            <span className="text-sm text-apt-text">
                              {tool.displayName || tool.toolName}
                            </span>
                          ) : (
                            <label htmlFor={rowId} className="text-sm text-apt-text">
                              {tool.displayName || tool.toolName}
                            </label>
                          )}
                          {tool.description && (
                            <span className="text-[0.75rem] text-apt-text-muted">
                              {tool.description}
                            </span>
                          )}
                          <span
                            className="font-mono text-[0.7rem] text-apt-text-dim"
                            title={tool.toolName}
                          >
                            {tool.toolName}
                          </span>
                        </div>
                      </div>
                      {tool.granted && (
                        <div className="flex shrink-0 items-center gap-2">
                          <span className="text-[0.7rem] text-apt-text-dim">
                            {tool.autonomous ? "autonomous" : "requires approval"}
                          </span>
                          {!locked && (
                            <Switch
                              checked={tool.autonomous}
                              disabled={rowBusy}
                              onCheckedChange={(checked) => toggleAutonomy(tool, checked)}
                              aria-label={`autonomy for ${tool.toolName}`}
                            />
                          )}
                        </div>
                      )}
                    </li>
                  );
                })}
              </ul>
            </div>
          ))}
        </div>
      )}
    </FieldGroup>
  );
}
