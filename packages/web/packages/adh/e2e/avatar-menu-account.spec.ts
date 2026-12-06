/**
 * The header's account mode (AvatarMenu with `accountHref`, as the admin console mounts it), at
 * every width the hub is laid out for (the playwright.config projects: 375, 768 and 1440 px).
 * jsdom can only check what the DOM holds; this opens a real host in a browser, with the package's
 * styles applied, and proves the flow works: the name and avatar are a link to the account page,
 * the chevron opens a menu holding exactly one row, Sign out, and choosing it signs out. Without
 * `onLogout`, the control is the one link and there is no menu to open.
 */
import { expect, test, type Locator, type Page } from "@playwright/test"

const accountLink = (page: Page) => page.getByRole("link", { name: "Your account (Ada)" })

/** Visible, inside the viewport, and the topmost element at its centre, so a click lands on it. */
async function expectUsable(control: Locator) {
  await expect(control).toBeVisible()
  await expect(control).toBeInViewport({ ratio: 1 })
  const onTop = await control.evaluate((element) => {
    const box = element.getBoundingClientRect()
    const hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)
    return hit !== null && element.contains(hit)
  })
  expect(onTop, "the control is covered by another element").toBe(true)
}

test("with a session: the name links to the account, and the chevron's menu holds Sign out alone", async ({
  page,
}) => {
  await page.goto("/?logout=1")

  const link = accountLink(page)
  await expect(link).toHaveCount(1)
  await expect(link).toHaveAttribute("href", "/account")
  await expect(link).toContainText("Ada")
  await expectUsable(link)

  const chevron = page.getByRole("button", { name: "Open Ada Lovelace menu" })
  await expect(chevron).toHaveCount(1)
  await expectUsable(chevron)
  await chevron.click()

  const menu = page.getByRole("menu")
  await expect(menu).toBeVisible()
  const rows = menu.getByRole("menuitem")
  await expect(rows).toHaveCount(1)
  await expect(rows).toHaveText("Sign out")
  await expect(menu.getByRole("menuitem", { name: "Sign out" })).toBeInViewport({ ratio: 1 })

  await expect(page.locator('output[name="signed-out"]')).toHaveText("0")
  await menu.getByRole("menuitem", { name: "Sign out" }).click()
  await expect(page.locator('output[name="signed-out"]')).toHaveText("1")
  await expect(menu).toBeHidden()
})

test("with a session: choosing the name goes to the account page", async ({ page }) => {
  await page.goto("/?logout=1")
  await accountLink(page).click()
  await expect(page).toHaveURL(/\/account$/)
})

test("without a session: the control is the one link, with no menu to open", async ({ page }) => {
  await page.goto("/?logout=0")

  const link = accountLink(page)
  await expect(link).toHaveCount(1)
  await expect(link).toHaveAttribute("href", "/account")
  await expectUsable(link)
  await expect(page.getByRole("button", { name: "Open Ada Lovelace menu" })).toHaveCount(0)
  await expect(page.getByRole("menu")).toHaveCount(0)

  await link.click()
  await expect(page).toHaveURL(/\/account$/)
})
