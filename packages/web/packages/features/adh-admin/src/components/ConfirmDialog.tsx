"use client";

import { useState, type ReactNode, type ReactElement } from "react";
import { Trash2 } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";

export function ConfirmDialog({
  title,
  description,
  confirmLabel = "Delete",
  triggerLabel = "Delete",
  // The trigger's icon. Defaults to the trash can because every caller until now was a delete —
  // an action that is irreversible but NOT a delete (releasing a reserved name) needs to say so at
  // the trigger, or the confirmation is the first the operator hears of what they clicked.
  icon = <Trash2 className="size-4 mr-1" />,
  onConfirm,
  busy,
  disabled = false,
  "aria-describedby": describedBy,
}: {
  title: string;
  description?: ReactNode;
  confirmLabel?: string;
  triggerLabel?: string;
  icon?: ReactNode;
  onConfirm: () => void;
  busy?: boolean;
  /** The action is refused just now: the trigger is disabled and opens no confirmation. The
   *  caller shows why, and names that text with `aria-describedby`. */
  disabled?: boolean;
  /** The id of the text that explains the trigger, put on the trigger itself. */
  "aria-describedby"?: string;
}): ReactElement {
  const [open, setOpen] = useState(false);
  return (
    <>
      <Button
        variant="destructive-ghost"
        size="sm"
        disabled={disabled}
        aria-describedby={describedBy}
        onClick={() => setOpen(true)}
      >
        {icon}
        {triggerLabel}
      </Button>
      <AlertModal
        open={open}
        destructive
        title={title}
        description={description}
        cancelLabel="Cancel"
        onCancel={() => setOpen(false)}
        confirmLabel={confirmLabel}
        onConfirm={() => {
          setOpen(false);
          onConfirm();
        }}
        busy={busy}
      />
    </>
  );
}
