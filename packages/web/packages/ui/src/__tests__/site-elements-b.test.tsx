// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest"
import { cleanup, fireEvent, render, screen } from "@testing-library/react"

import { LogTail, type LogTailLine } from "../blocks/log-tail"
import { SimpleChart } from "../blocks/simple-chart"
import { StepTrack } from "../blocks/step-track"

afterEach(cleanup)

function makeLines(from: number, to: number): LogTailLine[] {
  const out: LogTailLine[] = []
  for (let seq = from; seq <= to; seq++) out.push({ seq, kind: "info", text: `line ${seq}` })
  return out
}

/** jsdom lays nothing out, so the scroll box is told its geometry, and scrollTop is writable. */
function stubScroll(el: HTMLElement, geometry: { scrollHeight: number; clientHeight: number }): void {
  let top = 0
  Object.defineProperty(el, "scrollHeight", { configurable: true, get: () => geometry.scrollHeight })
  Object.defineProperty(el, "clientHeight", { configurable: true, get: () => geometry.clientHeight })
  Object.defineProperty(el, "scrollTop", {
    configurable: true,
    get: () => top,
    set: (value: number) => {
      top = value
    },
  })
}

describe("LogTail", () => {
  it("keeps only the newest maxLines lines", () => {
    const { container } = render(<LogTail lines={makeLines(1, 10)} maxLines={3} />)
    const rows = container.querySelectorAll('[data-slot="log-tail-line"]')
    expect(rows).toHaveLength(3)
    expect(rows[0]!.textContent).toContain("line 8")
    expect(rows[2]!.textContent).toContain("line 10")
  })

  it("numbers each line by its seq, zero-padded to four digits", () => {
    render(<LogTail lines={[{ seq: 7, kind: "ok", text: "done" }, { seq: 412, kind: "error", text: "boom" }]} />)
    expect(screen.getByText("0007")).toBeTruthy()
    expect(screen.getByText("0412")).toBeTruthy()
  })

  it("is a polite live log", () => {
    render(<LogTail lines={makeLines(1, 2)} />)
    expect(screen.getByRole("log").getAttribute("aria-live")).toBe("polite")
  })

  it("shows Jump to latest after scrolling up and a new line, and hides it on click", () => {
    const geometry = { scrollHeight: 1000, clientHeight: 320 }
    const { rerender } = render(<LogTail lines={makeLines(1, 20)} />)
    const log = screen.getByRole("log")
    stubScroll(log, geometry)

    // The reader scrolls up, well clear of the bottom.
    log.scrollTop = 100
    fireEvent.scroll(log)
    expect(screen.queryByRole("button", { name: /jump to latest/i })).toBeNull()

    geometry.scrollHeight = 1050
    rerender(<LogTail lines={makeLines(1, 21)} />)
    // Not following, so the view stayed where the reader left it.
    expect(log.scrollTop).toBe(100)
    const jump = screen.getByRole("button", { name: /jump to latest/i })

    fireEvent.click(jump)
    expect(screen.queryByRole("button", { name: /jump to latest/i })).toBeNull()
    expect(log.scrollTop).toBe(1050)

    // Following again: the next line scrolls the view to the end.
    geometry.scrollHeight = 1100
    rerender(<LogTail lines={makeLines(1, 22)} />)
    expect(log.scrollTop).toBe(1100)
    expect(screen.queryByRole("button", { name: /jump to latest/i })).toBeNull()
  })

  it("shows the empty label with no lines", () => {
    render(<LogTail lines={[]} emptyLabel="Nothing yet" />)
    expect(screen.getByText("Nothing yet")).toBeTruthy()
  })
})

describe("SimpleChart", () => {
  const labels = ["a", "b", "c"]
  const series = [{ name: "done", values: [1, 2, 3] }]

  it("passes bars to TrendChart for a bar chart", () => {
    const { container } = render(<SimpleChart kind="bar" labels={labels} series={series} />)
    // The bars variant draws HTML bars, not an SVG line.
    expect(container.querySelector("svg")).toBeNull()
  })

  it("draws a line for a line chart", () => {
    const { container } = render(<SimpleChart kind="line" labels={labels} series={series} />)
    expect(container.querySelector("svg polyline")).not.toBeNull()
  })

  it("draws the caption and a legend only with two series", () => {
    const { rerender } = render(<SimpleChart kind="line" labels={labels} series={series} caption="Per minute" />)
    // The visible caption under the chart. TrendChart also names its "View as table" table with
    // the same text (an sr-only <caption>), so the query is narrowed to the paragraph.
    expect(screen.getByText("Per minute", { selector: "p" })).toBeTruthy()
    expect(screen.queryByRole("list")).toBeNull()
    rerender(
      <SimpleChart
        kind="line"
        labels={labels}
        series={[...series, { name: "failed", values: [0, 1, 0] }]}
        caption="Per minute"
      />,
    )
    expect(screen.getByRole("list")).toBeTruthy()
  })
})

describe("StepTrack", () => {
  const steps = ["Collect", "Extract", "Card", "Draft"]

  function states(container: HTMLElement): (string | null)[] {
    return Array.from(container.querySelectorAll("li[data-state]")).map((li) => li.getAttribute("data-state"))
  }

  it("marks done, current and later steps", () => {
    const { container } = render(<StepTrack steps={steps} current={1} />)
    expect(states(container)).toEqual(["done", "current", "todo", "todo"])
    const current = container.querySelector('[aria-current="step"]')!
    expect(current.textContent).toContain("Extract")
    expect(current.textContent).toContain("2")
    expect(container.querySelector('[data-state="done"]')!.textContent).toContain("✓")
  })

  it("marks a failed current step with a cross", () => {
    const { container } = render(<StepTrack steps={steps} current={2} failed />)
    expect(states(container)).toEqual(["done", "done", "failed", "todo"])
    const failed = container.querySelector('[aria-current="step"]')!
    expect(failed.getAttribute("data-state")).toBe("failed")
    expect(failed.textContent).toContain("✗")
  })

  it("has no current step before the start or after the end", () => {
    const before = render(<StepTrack steps={steps} current={-1} />)
    expect(states(before.container)).toEqual(["todo", "todo", "todo", "todo"])
    expect(before.container.querySelector('[aria-current="step"]')).toBeNull()
    cleanup()
    const after = render(<StepTrack steps={steps} current={steps.length} />)
    expect(states(after.container)).toEqual(["done", "done", "done", "done"])
    expect(after.container.querySelector('[aria-current="step"]')).toBeNull()
  })
})
