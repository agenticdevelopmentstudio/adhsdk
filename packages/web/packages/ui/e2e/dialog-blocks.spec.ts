/**
 * The primary flows of the dialog blocks (RecordSettingsDialog, MultiStepDialog and
 * TypedConfirmDialog) in a real browser, at every width the hub is laid out for (the
 * playwright.config projects: 375, 768 and 1440 px). jsdom proves each block's logic; this opens a
 * host with Tailwind applied (e2e/fixture/dialog-blocks.tsx) and proves the dialog fits the
 * viewport with its footer in reach, and that each flow runs end to end with real focus and keys:
 *
 *   Settings: open, edit, Save (fields locked while it saves), and the guard on a dirty Cancel.
 *   Steps:    Name, Next, Create (held while it runs), Done; the guard on a dirty Escape.
 *   Confirm:  the button arms only on the exact value; Escape backs out; the delete runs.
 */
import { expect, test, type Locator, type Page } from "@playwright/test"

async function open(page: Page, dialog: "settings" | "steps" | "confirm") {
  await page.goto(`/dialog-blocks.html?dialog=${dialog}`)
}

function log(page: Page): Locator {
  return page.locator('output[name="log"]')
}

/** End the host's pending save, create or delete. */
async function finishPending(page: Page) {
  await page.waitForFunction(() => typeof window.finishPending === "function")
  await page.evaluate(() => window.finishPending?.())
}

/** The dialog is on screen whole, and `button` is visible, inside the viewport and on top. */
async function expectInReach(dialog: Locator, button: Locator) {
  await expect(dialog).toBeVisible()
  await expect(dialog).toBeInViewport({ ratio: 1 })
  await expect(button).toBeInViewport({ ratio: 1 })
  const onTop = await button.evaluate((el) => {
    const box = el.getBoundingClientRect()
    const hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)
    // A disabled button takes no pointer events, so the hit falls through to the row holding it:
    // an ancestor is not something covering it.
    return hit !== null && (el.contains(hit) || hit.contains(el))
  })
  expect(onTop, "the footer button is covered by another element").toBe(true)
}

test.describe("RecordSettingsDialog", () => {
  test("opens, edits, saves with the fields locked, and closes", async ({ page }) => {
    await open(page, "settings")
    await page.getByRole("button", { name: "Open settings" }).click()
    const dialog = page.getByRole("dialog", { name: "Site settings" })
    const save = dialog.getByRole("button", { name: "Save", exact: true })
    await expectInReach(dialog, save)
    await expect(save).toBeDisabled()

    // A section switch and back keeps the draft.
    await dialog.getByLabel("Title").fill("Narratives run 2")
    await expect(dialog.getByRole("img", { name: "unsaved changes" })).toBeVisible()
    await dialog.getByRole("button", { name: "Danger zone" }).click()
    await expect(dialog.getByText("Archive or delete the site.")).toBeVisible()
    await dialog.getByRole("button", { name: "General" }).click()
    await expect(dialog.getByLabel("Title")).toHaveValue("Narratives run 2")

    await save.click()
    const saving = dialog.getByRole("button", { name: "Saving…" })
    await expect(saving).toBeDisabled()
    await expect(dialog.getByRole("button", { name: "Cancel" })).toBeDisabled()
    await expect(dialog.getByLabel("Title")).toBeDisabled()
    // Nothing dismisses it while it saves.
    await page.keyboard.press("Escape")
    await expect(dialog).toBeVisible()

    await finishPending(page)
    await expect(dialog).toBeHidden()
    await expect(log(page)).toHaveText("saved:Narratives run 2")
    await expect(page.getByTestId("saved-title")).toHaveText("Narratives run 2")
  })

  test("guards a dirty Cancel: Stay keeps the draft, Discard closes", async ({ page }) => {
    await open(page, "settings")
    await page.getByRole("button", { name: "Open settings" }).click()
    const dialog = page.getByRole("dialog", { name: "Site settings" })
    await dialog.getByLabel("Title").fill("Changed")

    await dialog.getByRole("button", { name: "Cancel" }).click()
    const guard = page.getByRole("dialog", { name: "Discard unsaved changes?" })
    await expectInReach(guard, guard.getByRole("button", { name: "Stay" }))
    await guard.getByRole("button", { name: "Stay" }).click()
    await expect(guard).toBeHidden()
    await expect(dialog.getByLabel("Title")).toHaveValue("Changed")

    await page.keyboard.press("Escape")
    await expect(guard).toBeVisible()
    await guard.getByRole("button", { name: "Discard" }).click()
    await expect(dialog).toBeHidden()
    await expect(log(page)).toHaveText("closed")
    await expect(page.getByTestId("saved-title")).toHaveText("Narratives run")
  })

  test("a clean Cancel closes at once", async ({ page }) => {
    await open(page, "settings")
    await page.getByRole("button", { name: "Open settings" }).click()
    const dialog = page.getByRole("dialog", { name: "Site settings" })
    await dialog.getByRole("button", { name: "Cancel" }).click()
    await expect(dialog).toBeHidden()
    await expect(page.getByRole("dialog")).toHaveCount(0)
    await expect(log(page)).toHaveText("closed")
  })
})

test.describe("MultiStepDialog", () => {
  test("names, steps on, creates with the step held, and opens the result on Done", async ({ page }) => {
    await open(page, "steps")
    await page.getByRole("button", { name: "New site" }).click()
    const dialog = page.getByRole("dialog", { name: "New site" })
    const next = dialog.getByRole("button", { name: "Next" })
    await expectInReach(dialog, next)
    await expect(next).toBeDisabled()
    await expect(dialog.getByRole("button", { name: "Back" })).toHaveCount(0)

    await dialog.getByLabel("Name").fill("Docs")
    await next.click()
    await expect(dialog.getByText("Check and create it.")).toBeVisible()
    // Back keeps what was typed.
    await dialog.getByRole("button", { name: "Back" }).click()
    await expect(dialog.getByLabel("Name")).toHaveValue("Docs")
    await next.click()

    const create = dialog.getByRole("button", { name: "Create site" })
    await expectInReach(dialog, create)
    await create.click()
    await expect(dialog.getByRole("button", { name: "Creating…" })).toBeDisabled()
    await expect(dialog.getByRole("button", { name: "Back" })).toBeDisabled()
    await expect(dialog.getByRole("button", { name: "Cancel" })).toBeDisabled()
    await page.keyboard.press("Escape")
    await expect(dialog).toBeVisible()

    await finishPending(page)
    const done = page.getByRole("dialog", { name: "Site created" })
    await expect(done.getByText("Docs is live.")).toBeVisible()
    await expect(done.getByRole("button", { name: "Cancel" })).toHaveCount(0)
    await expect(done.getByRole("button", { name: "Back" })).toHaveCount(0)
    const openSite = done.getByRole("button", { name: "Open site" })
    await expectInReach(done, openSite)
    await openSite.click()
    await expect(done).toBeHidden()
    await expect(log(page)).toHaveText("created:Docs opened")
  })

  test("guards closing part-way: Escape asks, Discard closes", async ({ page }) => {
    await open(page, "steps")
    await page.getByRole("button", { name: "New site" }).click()
    const dialog = page.getByRole("dialog", { name: "New site" })
    await dialog.getByLabel("Name").fill("Docs")
    await page.keyboard.press("Escape")
    const guard = page.getByRole("dialog", { name: "Discard unsaved changes?" })
    await expect(guard.getByText("The new site has not been created.")).toBeVisible()
    await guard.getByRole("button", { name: "Stay" }).click()
    await expect(dialog.getByLabel("Name")).toHaveValue("Docs")

    await dialog.getByRole("button", { name: "Cancel" }).click()
    await guard.getByRole("button", { name: "Discard" }).click()
    await expect(dialog).toBeHidden()
    await expect(log(page)).toHaveText("closed")
  })
})

test.describe("TypedConfirmDialog", () => {
  test("arms only on the exact value, then deletes and closes", async ({ page }) => {
    await open(page, "confirm")
    const trigger = page.getByRole("button", { name: "Delete…" })
    await trigger.click()
    const dialog = page.getByRole("dialog", { name: "Permanently delete “Narratives run”?" })
    const input = dialog.getByLabel("Type narratives-run to confirm")
    const confirm = dialog.getByRole("button", { name: "Permanently delete" })
    await expectInReach(dialog, confirm)
    await expect(input).toBeFocused()
    await expect(confirm).toBeDisabled()

    await input.fill("Narratives-run")
    await expect(confirm).toBeDisabled()
    await input.fill("narratives-run ")
    await expect(confirm).toBeDisabled()
    await input.fill("narratives-run")
    await expect(confirm).toBeEnabled()

    await confirm.click()
    await expect(dialog.getByRole("button", { name: "Deleting…" })).toBeDisabled()
    await expect(dialog.getByRole("button", { name: "Cancel" })).toBeDisabled()
    await page.keyboard.press("Escape")
    await expect(dialog).toBeVisible()

    await finishPending(page)
    await expect(dialog).toBeHidden()
    await expect(log(page)).toHaveText("deleted closed")
    await expect(trigger).toBeFocused()
  })

  test("Escape backs out, and the next opening starts empty", async ({ page }) => {
    await open(page, "confirm")
    const trigger = page.getByRole("button", { name: "Delete…" })
    await trigger.click()
    const dialog = page.getByRole("dialog", { name: "Permanently delete “Narratives run”?" })
    await dialog.getByLabel("Type narratives-run to confirm").fill("narratives")
    await page.keyboard.press("Escape")
    await expect(dialog).toBeHidden()
    await expect(log(page)).toHaveText("closed")
    await expect(trigger).toBeFocused()

    await trigger.click()
    await expect(dialog.getByLabel("Type narratives-run to confirm")).toHaveValue("")
    await expect(dialog.getByRole("button", { name: "Permanently delete" })).toBeDisabled()
  })
})
