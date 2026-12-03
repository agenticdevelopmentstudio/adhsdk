"use client";

import { useEffect, useState, type FormEvent, type ReactElement } from "react";

import { isSupportOff, useOperatorSupportAccess } from "@adh-sdk/data/support";
import { Button } from "@adh-sdk/ui/components/button";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";

import { formatDateTime } from "../lib/timestamps";
import { isUuidText, supportRefusalText } from "./supportTarget";

/**
 * The Viewing history tab of Customer Data Access (the backend's support read log): every page
 * support viewed under one access, newest first, with its time, method and path. The backend reads
 * it one access at a time, so the tab shows the one `accessId` names: View history on a request
 * sets it, or the operator pastes an id. While the backend's `consented_access` switch is off it
 * answers 404 and the tab says so.
 */
export function CustomerDataHistoryTab({
  accessId,
  onAccessIdChange,
}: {
  /** The access whose history is shown; undefined shows none. */
  accessId: string | undefined;
  onAccessIdChange: (id: string) => void;
}): ReactElement {
  const [draft, setDraft] = useState(accessId ?? "");
  const [draftError, setDraftError] = useState<string | null>(null);
  const [cursors, setCursors] = useState<string[]>([]);
  const cursor = cursors.length > 0 ? cursors[cursors.length - 1] : undefined;
  const log = useOperatorSupportAccess({ grantId: accessId, cursor });
  const rows = log.data?.items ?? [];

  // A new access from outside (View history on a request) fills the box and starts at page one.
  useEffect(() => {
    setDraft(accessId ?? "");
    setDraftError(null);
    setCursors([]);
  }, [accessId]);

  const apply = (e: FormEvent) => {
    e.preventDefault();
    if (!isUuidText(draft)) {
      setDraftError("That isn't an access id. Use View history on a request, or paste its full id.");
      return;
    }
    setDraftError(null);
    setCursors([]);
    onAccessIdChange(draft.trim().toLowerCase());
  };

  return (
    <div className="flex flex-col gap-4">
      <form aria-label="Find viewing history" noValidate onSubmit={apply} className="flex flex-wrap items-end gap-3">
        <div className="flex min-w-80 flex-col gap-1">
          <Label htmlFor="support-access-grant">Access id</Label>
          <Input
            id="support-access-grant"
            value={draft}
            placeholder="From View history on a request"
            onChange={(e) => setDraft(e.target.value)}
          />
        </div>
        <Button type="submit">Show history</Button>
      </form>
      <ErrorText error={draftError} />

      {!accessId && (
        <p className="text-sm text-apt-text-muted">
          Choose View history on a request, or paste its access id, to see every page support viewed under it.
        </p>
      )}
      {log.error && isSupportOff(log.error) && (
        <p className="text-sm text-apt-text-muted">
          Customer data access is turned off on this hub, or there is no such access.
        </p>
      )}
      {log.error && !isSupportOff(log.error) && <ErrorText error={supportRefusalText(log.error)} />}
      {log.isLoading && <p className="text-sm text-apt-text-muted">Loading…</p>}
      {accessId && log.data && rows.length === 0 && (
        <p className="text-sm text-apt-text-muted">Nothing was viewed under this access.</p>
      )}

      {rows.length > 0 && (
        <table aria-label="Pages viewed" className="w-full border-collapse text-left text-sm">
          <thead>
            <tr className="text-xs text-apt-text-muted">
              <th className="px-2 py-1">When</th>
              <th className="px-2 py-1">Method</th>
              <th className="px-2 py-1">Page</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id} className="border-t border-apt-border">
                <td className="whitespace-nowrap px-2 py-1">{formatDateTime(r.at)}</td>
                <td className="px-2 py-1 font-mono">{r.method ?? ""}</td>
                <td className="break-all px-2 py-1 font-mono">{r.path}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}

      {(cursors.length > 0 || log.data?.nextCursor) && (
        <div className="flex items-center gap-2">
          <Button
            size="sm"
            variant="ghost"
            disabled={cursors.length === 0}
            onClick={() => setCursors((c) => c.slice(0, -1))}
          >
            Previous
          </Button>
          <Button
            size="sm"
            variant="ghost"
            disabled={!log.data?.nextCursor}
            onClick={() => {
              const next = log.data?.nextCursor;
              if (next) setCursors((c) => [...c, next]);
            }}
          >
            Next
          </Button>
        </div>
      )}
    </div>
  );
}
