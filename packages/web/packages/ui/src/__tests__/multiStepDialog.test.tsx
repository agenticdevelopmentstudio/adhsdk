// MultiStepDialog: while the create (or a step's check) runs the step's fields are locked
// (disabled and inert), so what is sent is what is on screen. Its size is the fixed one, byte for
// byte as before, unless a host passes `size="large"`, which only the New site wizard does.
import { readdirSync, readFileSync } from "node:fs"
import { join, resolve } from "node:path"
import * as React from "react"
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"

import { FIXED_DIALOG_SIZE, LARGE_DIALOG_SIZE } from "../blocks/dialog-chrome"
import { MultiStepDialog } from "../blocks/multi-step-dialog"

afterEach(cleanup)

function Wizard({ busy, size }: { busy: boolean; size?: "fixed" | "large" }): React.ReactElement {
  return (
    <MultiStepDialog
      title="New site"
      steps={["Basics", "Access"]}
      current={1}
      description="Who can see the site."
      onBack={vi.fn()}
      action={{ label: busy ? "Creating…" : "Create site", onClick: vi.fn() }}
      busy={busy}
      dirty
      onClose={vi.fn()}
      size={size}
    >
      <label>
        Slug
        <input defaultValue="narratives-run" />
      </label>
    </MultiStepDialog>
  )
}

describe("MultiStepDialog", () => {
  it("locks the step's fields while busy, and unlocks them after", () => {
    const view = render(<Wizard busy />)
    expect(screen.getByLabelText("Slug")).toBeDisabled()
    expect(screen.getByLabelText("Slug").closest("[inert]")).not.toBeNull()
    expect(screen.getByRole("button", { name: "Back" })).toBeDisabled()
    expect(screen.getByRole("button", { name: "Creating…" })).toBeDisabled()

    view.rerender(<Wizard busy={false} />)
    expect(screen.getByLabelText("Slug")).toBeEnabled()
    expect(screen.getByLabelText("Slug").closest("[inert]")).toBeNull()
  })

  describe("size (2.1.9, 2.1.10)", () => {
    const content = () => document.querySelector<HTMLElement>('[data-slot="dialog-content"]')!

    function classes(value: string): string[] {
      return value.split(/\s+/).filter(Boolean)
    }

    it("keeps the default size class exactly as it was", () => {
      expect(FIXED_DIALOG_SIZE).toBe(
        "flex flex-col gap-0 overflow-hidden p-0 sm:h-[min(46rem,90dvh)] sm:w-[min(60rem,calc(100vw-2rem))] sm:max-w-none",
      )
    })

    it("draws a dialog that passes no size at the default size", () => {
      render(<Wizard busy={false} />)
      for (const name of classes(FIXED_DIALOG_SIZE)) expect(content()).toHaveClass(name)
      expect(content()).not.toHaveClass("sm:w-[min(80rem,calc(100vw-2rem))]")
    })

    it('draws size="fixed" the same as no size', () => {
      render(<Wizard busy={false} size="fixed" />)
      for (const name of classes(FIXED_DIALOG_SIZE)) expect(content()).toHaveClass(name)
    })

    it('draws size="large" at the larger size, and not the default one', () => {
      render(<Wizard busy={false} size="large" />)
      for (const name of classes(LARGE_DIALOG_SIZE)) expect(content()).toHaveClass(name)
      expect(content()).not.toHaveClass("sm:w-[min(60rem,calc(100vw-2rem))]")
      expect(content()).not.toHaveClass("sm:h-[min(46rem,90dvh)]")
    })

    it("is opted into by the New site wizard alone: every other MultiStepDialog passes no size (2.1.10)", () => {
      // Every workspace package's sources and fixtures, tests aside.
      // `import.meta.dirname`, not `import.meta.url`: under jsdom the URL is not a file: URL.
      const packagesDir = resolve(import.meta.dirname, "../../..") + "/"
      const skip = new Set(["node_modules", "dist", "__tests__", ".turbo", "test-results"])
      const files: string[] = []
      const walk = (dir: string) => {
        for (const entry of readdirSync(dir, { withFileTypes: true })) {
          if (skip.has(entry.name)) continue
          const path = join(dir, entry.name)
          if (entry.isDirectory()) walk(path)
          else if (entry.name.endsWith(".tsx")) files.push(path)
        }
      }
      walk(packagesDir)
      const sized: string[] = []
      let users = 0
      for (const file of files) {
        const source = readFileSync(file, "utf8")
        for (const match of source.matchAll(/<MultiStepDialog\b/g)) {
          users++
          // The opening tag runs to the first ">" outside braces (an arrow's "=>" sits inside them).
          let depth = 0
          let end = match.index! + match[0].length
          for (; end < source.length; end++) {
            const ch = source[end]
            if (ch === "{") depth++
            else if (ch === "}") depth--
            else if (ch === ">" && depth === 0) break
          }
          const tag = source.slice(match.index!, end)
          if (/\ssize=/.test(tag.replace(/\{[^{}]*\}/g, "{}"))) sized.push(file.slice(packagesDir.length))
        }
      }
      expect(users).toBeGreaterThan(1)
      expect(sized).toEqual(["features/adh-sites/src/NewSiteWizard.tsx"])
    })
  })
})
