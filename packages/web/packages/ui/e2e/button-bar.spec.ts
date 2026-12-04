/**
 * The stack's button bar is visible and usable at every width the hub is laid out for (the
 * playwright.config projects: 375, 768 and 1440 px). jsdom can only check where the bar sits in
 * the DOM; this opens a real host with a toolbar in a browser, with Tailwind applied, and proves
 * Save can be seen, is not covered by a pane or a cascading list, takes a click, and stays in reach
 * after a long detail is scrolled to its end (the sticky header band).
 */
import { expect, test, type Locator, type Page } from "@playwright/test"

const cases = [
  { stack: "htdv", style: "covered", selected: true },
  { stack: "htdv", style: "minimized", selected: true },
  { stack: "htdv", style: "covered", selected: false },
  { stack: "hmdv", style: "covered", selected: true },
  { stack: "hmdv", style: "minimized", selected: true },
  { stack: "hmdv", style: "cascading", selected: true },
  { stack: "hmdv", style: "cascading", selected: false },
] as const

/** Visible, inside the viewport, and the topmost element at its centre, so a click lands on it. */
async function expectUsable(save: Locator) {
  await expect(save).toBeVisible()
  await expect(save).toBeInViewport({ ratio: 1 })
  const onTop = await save.evaluate((button) => {
    const box = button.getBoundingClientRect()
    const hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)
    return hit !== null && button.contains(hit)
  })
  expect(onTop, "Save is covered by another element").toBe(true)
}

async function expectSaved(page: Page, count: number) {
  await expect(page.locator('output[name="saved"]')).toHaveText(String(count))
}

for (const { stack, style, selected } of cases) {
  test(`${stack} ${style}, ${selected ? "a topic selected" : "nothing selected"}: the bar is visible and usable`, async ({
    page,
  }) => {
    await page.goto(`/?stack=${stack}&style=${style}&selected=${selected ? 1 : 0}`)
    const save = page.getByRole("button", { name: "Save", exact: true })
    // Exactly one bar, whatever the layout the width chose.
    await expect(page.locator('[data-slot="detail-button-bar"]')).toHaveCount(1)
    await expect(save).toHaveCount(1)

    await expectUsable(save)
    await save.click()
    await expectSaved(page, 1)

    if (!selected) return
    // Scroll the detail's own scroller to the end; the header band keeps the bar in reach. The
    // scroller is the nearest ancestor that scrolls (overflow auto or scroll) and overflows: the
    // flex boxes between it and the body overflow too, but visibly, so they cannot be scrolled.
    const scrolled = await page.getByTestId("long-body").evaluate((body) => {
      const scrolls = (el: HTMLElement) =>
        /^(auto|scroll)$/.test(getComputedStyle(el).overflowY) && el.scrollHeight > el.clientHeight
      let el: HTMLElement | null = body.parentElement
      while (el && !scrolls(el)) el = el.parentElement
      if (!el) return false
      el.scrollTop = el.scrollHeight
      return el.scrollTop > 0
    })
    expect(scrolled, "the detail did not scroll").toBe(true)
    await expectUsable(save)
    await save.click()
    await expectSaved(page, 2)
  })
}
