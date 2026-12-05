"use client";

import { useState, type ReactElement, type ReactNode } from "react";
import { FeatureTitle } from "@adh-sdk/resource";
import { Button } from "@adh-sdk/ui/components/button";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { errorMessage } from "@adh-sdk/ui/lib/errors";

/**
 * Sign out: the user workspace's page at /me/sign-out. The console's title bar and one button.
 *
 * The sign-out itself is the host's: `onSignOut` is the admin site's guarded logout, the same one
 * the header's avatar menu runs. That prop is why this pane is not in ADMIN_PANES, whose panes
 * take nothing but `help`.
 *
 * The button is disabled while `onSignOut` is running, so a second click cannot start a second
 * sign-out, and enabled again once it settles: a guard that said stay leaves the operator signed
 * in and on this page.
 *
 * A sign-out that fails (`onSignOut` throws or rejects, say on a network error revoking the
 * session) leaves the operator signed in, so the pane says so under the button, with the reason,
 * and the button comes back for another try. The line is cleared when that try starts.
 */
export function SignOutPane({
  onSignOut,
  help,
}: {
  onSignOut: () => void | Promise<void>;
  help?: ReactNode;
}): ReactElement {
  const [pending, setPending] = useState(false);
  const [failure, setFailure] = useState<string | null>(null);

  // Never rejects: the click handler starts it without awaiting it, so a failure that escaped
  // here would be an unhandled rejection the operator never sees.
  const signOut = async (): Promise<void> => {
    setPending(true);
    setFailure(null);
    try {
      await onSignOut();
    } catch (err) {
      setFailure(`Couldn't sign you out: ${errorMessage(err)}`);
    } finally {
      setPending(false);
    }
  };

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle title="Sign out" help={help} />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col items-start gap-4 overflow-y-auto px-6 pb-6 pt-2">
        <p className="max-w-2xl text-sm text-apt-text-muted">
          End your session on this console. You&apos;ll need to sign in again to come back.
        </p>
        <Button disabled={pending} onClick={() => void signOut()}>
          Sign out
        </Button>
        <ErrorText error={failure} />
      </div>
    </div>
  );
}
