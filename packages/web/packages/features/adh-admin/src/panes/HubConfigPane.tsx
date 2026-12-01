"use client";

import {
  useCallback,
  useMemo,
  useRef,
  useState,
  type FormEvent,
  type ReactElement,
  type ReactNode,
} from "react";
import { useRouter } from "next/navigation";
import { Pencil, RotateCcw } from "lucide-react";
import { AuthHttpError } from "@adh-sdk/auth/client";
import {
  resetHubSetting,
  useHubSettings,
  useResetHubSetting,
  useUpdateHubSetting,
  HUB_SETTINGS_KEY,
  type HubSetting,
  type HubSettingValue,
} from "../api/hub-settings";
import { useAction } from "@adh-sdk/ui/hooks/useAction";
import { cn } from "@adh-sdk/ui/lib/utils";
import {
  formatCount,
  formatInterval,
  splitInterval,
  INTERVAL_UNITS,
  type IntervalUnit,
} from "@adh-sdk/ui/lib/quantities";
import { Badge } from "@adh-sdk/ui/components/badge";
import { Button } from "@adh-sdk/ui/components/button";
import { Checkbox } from "@adh-sdk/ui/components/checkbox";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { RadioGroup, RadioGroupItem } from "@adh-sdk/ui/components/radio";
import { Select } from "@adh-sdk/ui/components/select";
import { Skeleton } from "@adh-sdk/ui/components/skeleton";
import { Switch } from "@adh-sdk/ui/components/switch";
import { FieldFootnote } from "@adh-sdk/ui/components/field-footnote";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from "@adh-sdk/ui/components/dialog";
import { DialogActions } from "@adh-sdk/ui/components/dialog-actions";
import { UnsavedChangesGuard } from "@adh-sdk/ui/components/unsaved-changes-guard";
import { Field } from "@adh-sdk/ui/blocks/field";
import { ProgressModal } from "@adh-sdk/ui/blocks";
import { FeatureTitle } from "@adh-sdk/resource";
import {
  EditableList,
  useBatchRun,
  useEditableList,
  type EditableListColumn,
} from "../components/editable-list";

/**
 * Hub Config: every tunable backend setting the hub reads from the database instead of an env
 * var, grouped as the registry groups them.
 *
 * It works like Feature Flags: select rows, act from the bar. Edit opens one setting in a dialog
 * whose control follows the setting's type; Reset to default runs over the selection. The rows
 * are not sortable — they are grouped, and a column sort would scatter each group under repeated
 * headers — so the list shows the registry's own order inside each group.
 */

/** Mirrors the registry's `HUB_SETTING_GROUPS`: its order and its labels. The API sends ids only. */
const GROUPS: readonly (readonly [id: string, label: string])[] = [
  ["jobs", "Background jobs"],
  ["integrations", "Integrations"],
  ["usage", "Usage"],
  ["chat", "Chat"],
  ["games", "Games"],
  ["visitor", "Visitors"],
  ["catalog", "Model catalog"],
  ["limits", "Request limits"],
  ["general", "General"],
  ["webSearch", "Web search"],
];
const GROUP_LABELS = new Map<string, string>(GROUPS);
const GROUP_RANK = new Map<string, number>(GROUPS.map(([id], index) => [id, index]));

/** A group's display label. An id the map does not know reads as itself. */
function groupLabel(id: string): string {
  return GROUP_LABELS.get(id) ?? id;
}

/**
 * Labels and descriptions for the registry's choice values, keyed `<key>:<value>`. The backend
 * sends the allowed values only, so the words live here.
 */
const CHOICES: Record<string, { label: string; description: string }> = {
  "usage.unknownPricePolicy:ceiling": {
    label: "Charge the ceiling price",
    description: "Bill at the highest configured price.",
  },
  "usage.unknownPricePolicy:refuse": {
    label: "Refuse the request",
    description: "The call fails until a price is added.",
  },
  "usage.unknownPricePolicy:free": { label: "Free", description: "Do not bill it." },
  "visitor.screenFailurePolicy:closed": {
    label: "Refuse the message",
    description: "A message that cannot be screened is not sent.",
  },
  "visitor.screenFailurePolicy:open": {
    label: "Let it through",
    description: "A message that cannot be screened is sent unscreened.",
  },
};

/** A choice's words. An unmapped value shows the raw value with no description. */
function choiceText(key: string, value: string): { label: string; description?: string } {
  return CHOICES[`${key}:${value}`] ?? { label: value };
}

const SECRET_MASK = "••••••••";
const NOT_SET = "Not set";

/** The module-level key the reset run invalidates, so it is not a new array every render. */
const RESET_KEY = [...HUB_SETTINGS_KEY];

/**
 * Whether a setting differs from its default. A secret has no default to differ from: it counts
 * as changed when a key is stored, which is also what Reset to default undoes (it clears it).
 */
function isChanged(setting: HubSetting): boolean {
  return setting.type === "secret" ? setting.isSet === true : !setting.isDefault;
}

/**
 * The words the State facet filters by. They are the State badge's own words: a secret that is
 * stored reads Set, any other changed setting Changed, everything else Default.
 */
function stateWord(setting: HubSetting): "Default" | "Changed" | "Set" {
  if (!isChanged(setting)) return "Default";
  return setting.type === "secret" ? "Set" : "Changed";
}

/** The value the setting holds now: `value` when the backend sent it, else the default. */
function currentValue(setting: HubSetting): HubSettingValue {
  if (setting.value !== undefined) return setting.value;
  return setting.default ?? null;
}

/** A value as the list and the dialog's hints read it, by the setting's type. */
function formatValue(setting: HubSetting, value: HubSettingValue | undefined): string {
  switch (setting.type) {
    case "duration":
      return typeof value === "number" ? formatInterval(value) : "—";
    case "integer":
      if (value === null || value === undefined) return setting.nullable ? "No cap" : "—";
      return typeof value === "number" ? formatCount(value) : String(value);
    case "boolean":
      return value === true ? "On" : "Off";
    case "choice":
      return value === null || value === undefined ? "—" : choiceText(setting.key, String(value)).label;
    case "text":
      return value === null || value === undefined || value === "" ? "—" : String(value);
    case "secret":
      return setting.isSet ? SECRET_MASK : NOT_SET;
  }
}

/**
 * Rows ordered by group (the map's order, unknown ids last in the order they first appear), and
 * by registry order inside each group. The table draws a header at every change of group, so the
 * ordering is what keeps each group under one header.
 */
function orderByGroup(rows: HubSetting[]): HubSetting[] {
  const unknownRank = new Map<string, number>();
  for (const row of rows) {
    if (!GROUP_RANK.has(row.group) && !unknownRank.has(row.group)) {
      unknownRank.set(row.group, GROUPS.length + unknownRank.size);
    }
  }
  const rank = (group: string) => GROUP_RANK.get(group) ?? unknownRank.get(group) ?? GROUPS.length;
  return rows
    .map((row, index) => ({ row, index }))
    .sort((a, b) => rank(a.row.group) - rank(b.row.group) || a.index - b.index)
    .map(({ row }) => row);
}

/** "The backend answered 503." when the failure carries an HTTP status, else its message. */
function loadFailureDetail(error: unknown): string {
  if (error instanceof AuthHttpError) return `The backend answered ${error.status}.`;
  const status = (error as { status?: unknown } | null)?.status;
  if (typeof status === "number") return `The backend answered ${status}.`;
  if (error instanceof Error) return error.message;
  return String(error);
}

export function HubConfigPane({ help }: { help?: ReactNode } = {}): ReactElement {
  const router = useRouter();
  const { data, isLoading, error, refetch } = useHubSettings();

  const [editingKey, setEditingKey] = useState<string | null>(null);

  const resetRun = useBatchRun({ invalidateKey: RESET_KEY, successMessage: "reset" });

  const rows = useMemo(() => (data ? orderByGroup(data) : undefined), [data]);

  const columns = useMemo<EditableListColumn<HubSetting>[]>(
    () => [
      {
        key: "setting",
        header: "Setting",
        width: "minmax(0,1fr)",
        // The search key: label, key, description and group label. Never a sort — a sorted
        // grouped list repeats its group headers.
        value: (s) => [s.label, s.key, s.description, groupLabel(s.group)].join(" "),
        sortable: false,
        render: (s) => (
          <div className="flex min-w-0 flex-col gap-0.5 py-1">
            <span className="text-sm font-semibold text-apt-text">{s.label}</span>
            <span className="font-mono text-xs text-apt-text-dim">{s.key}</span>
            <span className="text-xs text-apt-text-muted">{s.description}</span>
          </div>
        ),
      },
      {
        key: "value",
        header: "Value",
        render: (s) => (
          <span
            className={cn(
              "whitespace-nowrap text-sm tabular-nums",
              isChanged(s) ? "font-semibold text-apt-text" : "text-apt-text-muted",
            )}
          >
            {formatValue(s, currentValue(s))}
          </span>
        ),
      },
      {
        key: "default",
        header: "Default",
        render: (s) => (
          <span className="whitespace-nowrap text-sm tabular-nums text-apt-text-muted">
            {s.type === "secret" ? NOT_SET : formatValue(s, s.default ?? null)}
          </span>
        ),
      },
      {
        key: "state",
        header: "State",
        width: "7rem",
        render: (s) =>
          s.type === "secret" ? (
            <Badge variant={s.isSet ? "success" : "neutral"}>{s.isSet ? "Set" : "Default"}</Badge>
          ) : (
            <Badge variant={s.isDefault ? "neutral" : "success"}>
              {s.isDefault ? "Default" : "Changed"}
            </Badge>
          ),
      },
    ],
    [],
  );

  const facets = useMemo(
    () => [
      { id: "group", label: "Group", valuesOf: (s: HubSetting) => [groupLabel(s.group)] },
      { id: "state", label: "State", valuesOf: (s: HubSetting) => [stateWord(s)] },
    ],
    [],
  );

  const list = useEditableList<HubSetting>({
    rows,
    getRowId: (s) => s.key,
    columns,
    facets,
  });

  const selected = list.selectedRows;
  const resettable = selected.filter(isChanged);
  const editing = editingKey ? (list.allRows.find((s) => s.key === editingKey) ?? null) : null;

  const closeDialog = useCallback(() => setEditingKey(null), []);

  // The row the dialog points at can drop out of the list (a refetch after a registry change).
  // Clear the key then, so the dialog closes for good rather than reopening if the row returns.
  if (editingKey && !editing && data) setEditingKey(null);

  /**
   * Reset only the selected rows that differ from their default: a no-op DELETE is still a write.
   * It calls the plain DELETE, not the mutation hook, whose onSuccess refetches the whole registry
   * after every item; the run's `invalidateKey` refreshes the list once, at the end.
   */
  const resetSelected = () => {
    void resetRun.run(
      resettable.map((s) => ({ id: s.key, label: s.label })),
      (item) => resetHubSetting(item.id),
    );
  };

  const hasRows = (data?.length ?? 0) > 0;

  let body: ReactNode;
  if (!data && isLoading) {
    body = (
      <div className="flex flex-col gap-3" aria-busy="true" aria-label="Loading settings">
        <Skeleton className="h-4 w-3/4" />
        <Skeleton className="h-4 w-full" />
        <Skeleton className="h-4 w-5/6" />
      </div>
    );
  } else if (!hasRows && error) {
    // EditableList's own replacement alert has no retry, so the pane says it itself.
    body = (
      <p role="alert" className="text-sm text-apt-red">
        Couldn&apos;t load the settings. {loadFailureDetail(error)}{" "}
        <Button
          variant="link"
          size="sm"
          className="h-auto p-0 align-baseline"
          onClick={() => void refetch()}
        >
          Try again
        </Button>
      </p>
    );
  } else {
    body = (
      <EditableList<HubSetting>
        list={list}
        ariaLabel="Hub settings"
        error={hasRows ? error : undefined}
        errorTitle="Couldn't load the settings"
        columnWidthsKey="admin-hub-config"
        describeRow={(s) => s.label}
        groupBy={(s) => groupLabel(s.group)}
        onRowActivate={(id) => setEditingKey(id)}
        searchPlaceholder="Search settings…"
        emptyLabel="No settings."
        emptyFilteredLabel="No settings match these filters."
        actions={
          <>
            <Button
              size="sm"
              variant="ghost"
              disabled={selected.length !== 1}
              onClick={() => setEditingKey(selected[0]!.key)}
            >
              <Pencil data-icon="inline-start" />
              Edit
            </Button>
            <Button
              size="sm"
              variant="ghost"
              disabled={resettable.length === 0}
              onClick={resetSelected}
            >
              <RotateCcw data-icon="inline-start" />
              Reset to default
            </Button>
          </>
        }
      />
    );
  }

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle title="Hub Config" help={help} />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col overflow-y-auto px-6 pb-8 pt-2">
        <p className="mb-6 max-w-2xl text-sm text-apt-text-muted">
          How the hub&apos;s backend behaves: how often its background jobs run, its limits, and
          its providers. A change takes effect within 30 seconds, with no deploy. A setting nobody
          has changed uses its default.
        </p>

        {body}

        <ProgressModal
          open={resetRun.state.running || resetRun.state.finished}
          title="Resetting settings"
          description="Each setting is reset on its own; a failure leaves the earlier resets in place. A secret is cleared."
          total={resetRun.state.total}
          done={resetRun.state.done}
          currentLabel={resetRun.state.currentLabel}
          error={resetRun.state.error}
          results={resetRun.state.results}
          finished={resetRun.state.finished}
          onContinue={resetRun.continueRun}
          onStop={resetRun.stop}
          onClose={() => {
            resetRun.reset();
            list.clearSelection();
          }}
        />

        {editing && (
          <HubSettingDialog
            // Keyed by the row, so pointing the dialog at another setting rebuilds its state.
            key={editing.key}
            open
            setting={editing}
            onClose={closeDialog}
            onNavigate={(href) => router.push(href)}
          />
        )}
      </div>
    </div>
  );
}

/** "Must be between A and B." — or the one bound there is. */
function rangeMessage(
  min: number | undefined,
  max: number | undefined,
  format: (n: number) => string,
  fallback: string,
): string {
  if (min !== undefined && max !== undefined) {
    return `Must be between ${format(min)} and ${format(max)}.`;
  }
  if (min !== undefined) return `Must be at least ${format(min)}.`;
  if (max !== undefined) return `Must be at most ${format(max)}.`;
  return fallback;
}

/** "Allowed: A to B." — or the one bound there is, or nothing. */
function allowedText(
  min: number | undefined,
  max: number | undefined,
  format: (n: number) => string,
): string {
  if (min !== undefined && max !== undefined) return ` Allowed: ${format(min)} to ${format(max)}.`;
  if (min !== undefined) return ` Allowed: at least ${format(min)}.`;
  if (max !== undefined) return ` Allowed: at most ${format(max)}.`;
  return "";
}

function inBounds(n: number, min: number | undefined, max: number | undefined): boolean {
  return (min === undefined || n >= min) && (max === undefined || n <= max);
}

/** A typed number, or NaN for an empty box. `Number("")` is 0, which would pass as a value. */
function parseNumber(text: string): number {
  const trimmed = text.trim();
  return trimmed === "" ? Number.NaN : Number(trimmed);
}

/** amount × unit in ms, snapped to a whole ms when floating point lands a hair off one. */
function toMs(amount: number, unit: IntervalUnit): number {
  const size = INTERVAL_UNITS.find((u) => u.unit === unit)!.ms;
  const raw = amount * size;
  const whole = Math.round(raw);
  return Math.abs(raw - whole) < 1e-6 ? whole : raw;
}

/**
 * The amount text to show after the unit changes, so the value stays the same: the current ms in
 * the new unit, rounded to six places when that reads the same value back, else the full
 * precision. An empty or unreadable box has no value to carry, so its text stays.
 */
function convertAmountText(text: string, from: IntervalUnit, to: IntervalUnit): string {
  const amount = parseNumber(text);
  if (!Number.isFinite(amount)) return text;
  const ms = toMs(amount, from);
  const size = INTERVAL_UNITS.find((u) => u.unit === to)!.ms;
  const exact = ms / size;
  const rounded = Number(exact.toFixed(6));
  return String(toMs(rounded, to) === ms ? rounded : exact);
}

function textLengthMessage(min: number | undefined, max: number | undefined): string {
  if (min !== undefined && max !== undefined) return `Must be ${min} to ${max} characters.`;
  if (min !== undefined) return `Must be at least ${min} characters.`;
  return `Must be at most ${max} characters.`;
}

// Exported so a test can render it alone and mock the `../api/hub-settings` hooks — see
// `HubSettingDialog.test.tsx`.
export function HubSettingDialog({
  open,
  setting,
  onClose,
  onNavigate,
}: {
  open: boolean;
  setting: HubSetting;
  onClose: () => void;
  /** Where a confirmed navigation goes while the form holds unsaved input (the app router's push). */
  onNavigate: (href: string) => void;
}): ReactElement {
  const update = useUpdateHubSetting();
  const resetMutation = useResetHubSetting();
  const save = useAction();
  const reset = useAction();
  const formRef = useRef<HTMLFormElement>(null);
  const focusOnAttach = useCallback((el: HTMLInputElement | null) => {
    el?.focus();
  }, []);

  const { type, key, min, max, nullable } = setting;
  const initial = currentValue(setting);

  // One piece of state per control kind; only the one the type uses is read.
  const [text, setText] = useState<string>(() => {
    if (type === "secret") return "";
    if (type === "duration") {
      const ms = typeof initial === "number" ? initial : setting.default;
      return typeof ms === "number" ? String(splitInterval(ms).amount) : "";
    }
    if (type === "integer") {
      if (typeof initial === "number") return String(initial);
      return typeof setting.default === "number" ? String(setting.default) : "";
    }
    if (type === "text") return typeof initial === "string" ? initial : "";
    return "";
  });
  const [unit, setUnit] = useState<IntervalUnit>(() => {
    const ms = typeof initial === "number" ? initial : setting.default;
    return typeof ms === "number" ? splitInterval(ms).unit : "minutes";
  });
  const [noCap, setNoCap] = useState(type === "integer" && nullable === true && initial === null);
  const [bool, setBool] = useState(initial === true);
  const [choice, setChoice] = useState(typeof initial === "string" ? initial : "");
  /** The value the last Save sent, so its error shows only while the form still holds it. */
  const [submitted, setSubmitted] = useState<{ value: HubSettingValue } | null>(null);

  // The value the form holds now, and why it cannot be saved (null = it can).
  let value: HubSettingValue = null;
  let invalid: string | null = null;
  switch (type) {
    case "duration": {
      const amount = parseNumber(text);
      const ms = Number.isFinite(amount) ? toMs(amount, unit) : Number.NaN;
      value = ms;
      if (!Number.isFinite(ms) || !inBounds(ms, min, max)) {
        invalid = rangeMessage(min, max, formatInterval, "Must be a number.");
      } else if (ms < 0) {
        // Whatever the registry's bounds say, a negative duration is never a real interval.
        invalid = "Must not be negative.";
      } else if (!Number.isInteger(ms)) {
        invalid = "Must be a whole number of milliseconds.";
      }
      break;
    }
    case "integer": {
      if (noCap) {
        value = null;
        break;
      }
      const n = parseNumber(text);
      value = n;
      if (!Number.isFinite(n) || !inBounds(n, min, max)) {
        invalid = rangeMessage(min, max, formatCount, "Must be a whole number.");
      } else if (!Number.isInteger(n)) {
        invalid = "Must be a whole number.";
      }
      break;
    }
    case "boolean":
      value = bool;
      break;
    case "choice":
      value = choice;
      break;
    case "text": {
      value = text;
      const { minLength, maxLength } = setting;
      if (
        (minLength !== undefined && text.length < minLength) ||
        (maxLength !== undefined && text.length > maxLength)
      ) {
        invalid = textLengthMessage(minLength, maxLength);
      }
      break;
    }
    case "secret":
      value = text;
      break;
  }

  // What the untouched form holds, in the control's own terms: an absent text or choice is the
  // empty string the control starts on, an absent boolean is Off.
  // A duration, and an integer that cannot be "no cap", start on the default when nothing is
  // stored, so that is the baseline too: an untouched form must not read as changed.
  const startsOnDefault = type === "duration" || (type === "integer" && nullable !== true);
  const baseline: HubSettingValue =
    type === "text" || type === "choice"
      ? typeof initial === "string"
        ? initial
        : ""
      : type === "boolean"
        ? initial === true
        : startsOnDefault && typeof initial !== "number" && typeof setting.default === "number"
          ? setting.default
          : initial;
  // A secret's empty field means "keep", so only typing makes it dirty.
  const dirty = type === "secret" ? text !== "" : !Object.is(value, baseline);
  const canSave = dirty && invalid === null;
  const busy = save.busy || reset.busy;

  const saveError =
    save.error && submitted !== null && Object.is(submitted.value, value) ? save.error : null;
  const shownError = invalid ?? saveError ?? reset.error;

  function close() {
    if (busy) return;
    onClose();
  }

  function handleSubmit(e: FormEvent) {
    e.preventDefault();
    if (!canSave || busy) return;
    const sending = value;
    setSubmitted({ value: sending });
    void save.run(async () => {
      await update.mutateAsync({ key, value: sending });
      onClose();
    });
  }

  function handleReset() {
    void reset.run(async () => {
      await resetMutation.mutateAsync(key);
      onClose();
    });
  }

  const description =
    type === "secret"
      ? setting.isSet
        ? "A key is set. It is stored encrypted and cannot be shown. Type a new key to replace it."
        : "No key is set. Type one to set it. It is stored encrypted and cannot be shown."
      : setting.description;

  const defaultText = formatValue(setting, setting.default ?? null);

  let control: ReactNode;
  switch (type) {
    case "duration": {
      const caption = key.endsWith("IntervalMs") ? "Run every" : "Duration";
      control = (
        <Field
          label={caption}
          error={shownError}
          hint={`Default: ${defaultText}.${allowedText(min, max, formatInterval)}`}
        >
          <div className="flex w-full gap-2">
            <Input
              type="number"
              inputMode="decimal"
              step="any"
              min={0}
              aria-label={caption}
              value={text}
              onChange={(e) => setText(e.target.value)}
              aria-invalid={shownError ? true : undefined}
              ref={focusOnAttach}
            />
            <div className="w-32 shrink-0">
              <Select
                aria-label="Unit"
                value={unit}
                onChange={(e) => {
                  const next = e.target.value as IntervalUnit;
                  setText(convertAmountText(text, unit, next));
                  setUnit(next);
                }}
              >
                {INTERVAL_UNITS.map((u) => (
                  <option key={u.unit} value={u.unit}>
                    {u.unit}
                  </option>
                ))}
              </Select>
            </div>
          </div>
        </Field>
      );
      break;
    }
    case "integer":
      control = (
        <div className="flex flex-col gap-3">
          <Field
            label="Value"
            error={shownError}
            hint={`Default: ${defaultText}.${allowedText(min, max, formatCount)}`}
          >
            <Input
              type="number"
              inputMode="numeric"
              step={1}
              aria-label="Value"
              value={text}
              disabled={noCap}
              onChange={(e) => setText(e.target.value)}
              aria-invalid={shownError ? true : undefined}
              ref={focusOnAttach}
            />
          </Field>
          {nullable && (
            <Label htmlFor={`hub-setting-${key}-no-cap`} className="font-normal">
              <Checkbox
                id={`hub-setting-${key}-no-cap`}
                checked={noCap}
                onCheckedChange={(checked) => setNoCap(checked === true)}
              />{" "}
              No cap
            </Label>
          )}
        </div>
      );
      break;
    case "boolean":
      control = (
        <div className="flex flex-col gap-1.5">
          <div className="flex items-center gap-2">
            <Switch
              aria-label={setting.label}
              checked={bool}
              onCheckedChange={(checked) => setBool(checked)}
            />
            <span className="text-sm font-semibold text-apt-text">{bool ? "On" : "Off"}</span>
          </div>
          <FieldFootnote error={shownError} hint={`Default: ${defaultText}.`} />
        </div>
      );
      break;
    case "choice":
      control = (
        <div className="flex flex-col gap-1.5">
          <RadioGroup
            aria-label={setting.label}
            value={choice}
            onValueChange={(next) => setChoice(String(next))}
          >
            {(setting.choices ?? []).map((option) => {
              const words = choiceText(key, option);
              const small = [
                words.description,
                option === setting.default ? "(Default)" : undefined,
              ]
                .filter(Boolean)
                .join(" ");
              return (
                <label
                  key={option}
                  className={cn(
                    "flex cursor-pointer items-start gap-3 rounded-lg border px-3 py-2",
                    choice === option ? "border-apt-gold bg-apt-gold/10" : "border-apt-border",
                  )}
                >
                  <RadioGroupItem value={option} aria-label={words.label} className="mt-0.5" />
                  <span className="flex flex-col">
                    <span className="text-sm font-semibold text-apt-text">{words.label}</span>
                    {small && <small className="text-xs text-apt-text-muted">{small}</small>}
                  </span>
                </label>
              );
            })}
          </RadioGroup>
          <FieldFootnote error={shownError} />
        </div>
      );
      break;
    case "text":
      control = (
        <Field label="Value" error={shownError} hint={`Default: ${defaultText}.`}>
          <Input
            aria-label="Value"
            value={text}
            minLength={setting.minLength}
            maxLength={setting.maxLength}
            onChange={(e) => setText(e.target.value)}
            aria-invalid={shownError ? true : undefined}
            ref={focusOnAttach}
          />
        </Field>
      );
      break;
    case "secret":
      control = (
        <Field label="New key" error={shownError} hint="Leave empty to keep the current key.">
          <Input
            type="password"
            autoComplete="new-password"
            aria-label="New key"
            value={text}
            onChange={(e) => setText(e.target.value)}
            aria-invalid={shownError ? true : undefined}
            ref={focusOnAttach}
          />
        </Field>
      );
      break;
  }

  // Reset to default for everything but a secret, shown when the setting is changed; a secret
  // gets Remove key (danger) instead, shown when one is stored.
  const resetLink =
    type === "secret" ? (
      setting.isSet ? (
        <Button
          type="button"
          variant="link"
          className="h-auto px-0 text-destructive"
          disabled={busy}
          onClick={handleReset}
        >
          Remove key
        </Button>
      ) : null
    ) : !setting.isDefault ? (
      <Button
        type="button"
        variant="link"
        className="h-auto px-0"
        disabled={busy}
        onClick={handleReset}
      >
        Reset to default
      </Button>
    ) : null;

  return (
    <Dialog open={open} onOpenChange={(next) => !next && close()}>
      {/* The guard lives and dies with the dialog, so it can never outlast the form it covers. */}
      <UnsavedChangesGuard when={dirty} onNavigate={onNavigate} />
      <DialogContent>
        <DialogHeader>
          <div className="flex flex-wrap items-baseline gap-x-2">
            <DialogTitle>{setting.label}</DialogTitle>
            <span className="font-mono text-xs text-apt-text-dim">{key}</span>
          </div>
          <DialogDescription>{description}</DialogDescription>
        </DialogHeader>
        <form ref={formRef} onSubmit={handleSubmit} className="flex flex-col gap-4">
          {control}
          {/* The hidden default button is what Enter in a text field activates; it carries the
              visible Save's disabled state, plus `busy`, so Enter can neither submit an invalid
              form nor fire a second write mid-save. */}
          <button
            type="submit"
            className="hidden"
            aria-hidden
            tabIndex={-1}
            disabled={!canSave || busy}
          />
        </form>
        <div className="flex items-center justify-between gap-3">
          <div>{resetLink}</div>
          <DialogActions
            cancelLabel="Cancel"
            onCancel={close}
            confirmLabel="Save"
            onConfirm={() => formRef.current?.requestSubmit()}
            busy={busy}
            confirmDisabled={!canSave}
            focusOnMount={false}
          />
        </div>
      </DialogContent>
    </Dialog>
  );
}
