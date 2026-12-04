/**
 * The host the dialog-blocks spec opens: ONE real dialog block behind an opener button, with
 * Tailwind applied, so its primary flow runs in a browser at each width the hub is laid out for.
 *
 *   /dialog-blocks.html?dialog=settings|steps|confirm
 *
 *   settings: RecordSettingsDialog over a one-field draft (General, then a Danger zone).
 *   steps:    MultiStepDialog, Name then Create, then a Done step.
 *   confirm:  TypedConfirmDialog asking for "narratives-run".
 *
 * The slow part of each flow (the save, the create, the delete) waits until the spec calls
 * `window.finishPending()`, so the spec can look at the busy dialog before it ends. What the host
 * hears is appended to `output[name="log"]`, one word per event.
 */
import { StrictMode, useState } from "react"
import { createRoot } from "react-dom/client"
import { Input } from "../../src/components/input"
import { Label } from "../../src/components/label"
import { MultiStepDialog } from "../../src/blocks/multi-step-dialog"
import { RecordSettingsDialog } from "../../src/blocks/record-settings-dialog"
import { TypedConfirmDialog } from "../../src/blocks/typed-confirm-dialog"
import "./fixture.css"

declare global {
  interface Window {
    finishPending?: () => void
  }
}

const dialog = new URLSearchParams(window.location.search).get("dialog") ?? "settings"

/** A pending step the spec ends with `window.finishPending()`. */
function pending(): Promise<void> {
  return new Promise((resolve) => {
    window.finishPending = () => {
      window.finishPending = undefined
      resolve()
    }
  })
}

function SettingsHost({ log }: { log: (word: string) => void }) {
  const [open, setOpen] = useState(false)
  const [saved, setSaved] = useState("Narratives run")
  const [draft, setDraft] = useState(saved)
  const [section, setSection] = useState("general")
  const [busy, setBusy] = useState(false)
  const dirty = draft !== saved

  async function save() {
    setBusy(true)
    await pending()
    setSaved(draft)
    setBusy(false)
    setOpen(false)
    log(`saved:${draft}`)
  }

  return (
    <>
      <button
        type="button"
        onClick={() => {
          setDraft(saved)
          setSection("general")
          setOpen(true)
        }}
      >
        Open settings
      </button>
      <p data-testid="saved-title">{saved}</p>
      {open && (
        <RecordSettingsDialog
          title="Site settings"
          description={saved}
          sections={[
            { key: "general", label: "General", dirty },
            { key: "danger", label: "Danger zone", danger: true },
          ]}
          section={section}
          onSectionChange={setSection}
          dirty={dirty}
          busy={busy}
          onSave={() => void save()}
          onClose={() => {
            setOpen(false)
            log("closed")
          }}
        >
          {section === "general" ? (
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="title">Title</Label>
              <Input id="title" value={draft} onChange={(e) => setDraft(e.target.value)} />
            </div>
          ) : (
            <p>Archive or delete the site.</p>
          )}
        </RecordSettingsDialog>
      )}
    </>
  )
}

function StepsHost({ log }: { log: (word: string) => void }) {
  const [open, setOpen] = useState(false)
  const [step, setStep] = useState(0)
  const [name, setName] = useState("")
  const [busy, setBusy] = useState(false)
  const done = step === 2

  async function create() {
    setBusy(true)
    await pending()
    setBusy(false)
    setStep(2)
    log(`created:${name}`)
  }

  return (
    <>
      <button
        type="button"
        onClick={() => {
          setStep(0)
          setName("")
          setOpen(true)
        }}
      >
        New site
      </button>
      {open && (
        <MultiStepDialog
          title={done ? "Site created" : "New site"}
          steps={["Name", "Create", "Done"]}
          current={step}
          description={["Name the site.", "Check and create it.", "The site is ready."][step]}
          onBack={step === 1 ? () => setStep(0) : undefined}
          action={
            step === 0
              ? { label: "Next", disabled: name.trim() === "", onClick: () => setStep(1) }
              : step === 1
                ? { label: busy ? "Creating…" : "Create site", onClick: () => void create() }
                : {
                    label: "Open site",
                    onClick: () => {
                      setOpen(false)
                      log("opened")
                    },
                  }
          }
          done={done}
          busy={busy}
          dirty={name !== ""}
          onClose={() => {
            setOpen(false)
            log("closed")
          }}
          discardDescription="The new site has not been created."
        >
          {step === 0 ? (
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="name">Name</Label>
              <Input id="name" value={name} onChange={(e) => setName(e.target.value)} />
            </div>
          ) : step === 1 ? (
            <p>
              Create <strong>{name}</strong>.
            </p>
          ) : (
            <p>{name} is live.</p>
          )}
        </MultiStepDialog>
      )}
    </>
  )
}

function ConfirmHost({ log }: { log: (word: string) => void }) {
  const [open, setOpen] = useState(false)
  return (
    <>
      <button type="button" onClick={() => setOpen(true)}>
        Delete…
      </button>
      <TypedConfirmDialog
        open={open}
        title="Permanently delete “Narratives run”?"
        description="Deleting a site deletes its page, data, logs and files. This cannot be undone."
        confirmValue="narratives-run"
        inputLabel="Type narratives-run to confirm"
        showLabel
        confirmLabel="Permanently delete"
        busyLabel="Deleting…"
        failureMessage="Failed to delete the site."
        onConfirm={async () => {
          await pending()
          log("deleted")
        }}
        onClose={() => {
          setOpen(false)
          log("closed")
        }}
      />
    </>
  )
}

function Host() {
  const [events, setEvents] = useState<string[]>([])
  const log = (word: string) => setEvents((prev) => [...prev, word])
  return (
    <div className="flex flex-col items-start gap-3 p-4">
      <output name="log">{events.join(" ")}</output>
      {dialog === "steps" ? (
        <StepsHost log={log} />
      ) : dialog === "confirm" ? (
        <ConfirmHost log={log} />
      ) : (
        <SettingsHost log={log} />
      )}
    </div>
  )
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <Host />
  </StrictMode>,
)
