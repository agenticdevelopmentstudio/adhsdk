"use client"

import { useLayoutEffect, useRef, useState, type CSSProperties, type ReactElement } from "react"
import { ArrowDown } from "lucide-react"

import { Button } from "../components/button"
import { parseBackendTimestamp } from "../lib/timestamps"
import { cn } from "../lib/utils"

// The "Log stream" card in the ADH Sites element mockups (elements.html, `.log`): a monospace
// tail of a stream's newest lines, each with its sequence number, its time and a glyph for its
// kind.
//
// It follows the tail while the reader is at the bottom and stops when they scroll up. "At the
// bottom" is measured on scroll, never when lines arrive, so a burst of lines cannot drag a reader
// back down from what they were reading. While it is not following, a "Jump to latest" button
// floats over the corner once newer lines exist.

export type LogTailKind = "info" | "start" | "ok" | "warn" | "error"

export interface LogTailLine {
  /** Orders the lines and numbers them. Unique within the stream. */
  seq: number
  kind: LogTailKind
  /** Rendered as text, with its whitespace kept. */
  text: string
  /** A backend timestamp. Absent or unparseable shows no time. */
  at?: string | null
}

export interface LogTailProps {
  lines: readonly LogTailLine[]
  title?: string
  /** Show each line's `seq`, zero-padded to four digits. */
  numbered?: boolean
  /** Show each line's `HH:MM:SS`, in local time. */
  timestamps?: boolean
  /** Only the newest this many lines are kept. */
  maxLines?: number
  /** The most the list grows to before it scrolls; any CSS length, or pixels. */
  height?: number | string
  emptyLabel?: string
  className?: string
}

/** Within this many pixels of the end counts as at the bottom. */
const BOTTOM_SLOP = 24

const KIND: Record<LogTailKind, { glyph: string; glyphClass: string; rowClass: string }> = {
  error: { glyph: "✗", glyphClass: "text-apt-red", rowClass: "bg-apt-red/10 text-apt-red" },
  ok: { glyph: "✓", glyphClass: "text-apt-green", rowClass: "text-apt-text" },
  start: { glyph: "▶", glyphClass: "text-apt-blue", rowClass: "text-apt-text" },
  warn: { glyph: "!", glyphClass: "text-apt-orange", rowClass: "text-apt-text" },
  info: { glyph: "·", glyphClass: "text-apt-text-dim", rowClass: "text-apt-text-muted" },
}

function two(n: number): string {
  return String(n).padStart(2, "0")
}

/** `HH:MM:SS` in the viewer's time zone, or an empty string. */
export function formatLogTime(at: string | null | undefined): string {
  if (!at) return ""
  const d = parseBackendTimestamp(at)
  return d ? `${two(d.getHours())}:${two(d.getMinutes())}:${two(d.getSeconds())}` : ""
}

function isAtBottom(el: HTMLElement): boolean {
  return el.scrollHeight - el.scrollTop - el.clientHeight <= BOTTOM_SLOP
}

export function LogTail({
  lines,
  title,
  numbered = true,
  timestamps = true,
  maxLines = 500,
  height = 320,
  emptyLabel = "No lines yet.",
  className,
}: LogTailProps): ReactElement {
  const listRef = useRef<HTMLDivElement>(null)
  const following = useRef(true)
  const [unseen, setUnseen] = useState(false)

  const shown = lines.length > maxLines ? lines.slice(lines.length - maxLines) : lines
  const lastSeq = shown.length > 0 ? shown[shown.length - 1]!.seq : null

  useLayoutEffect(() => {
    const el = listRef.current
    if (!el || lastSeq === null) return
    if (following.current) {
      el.scrollTop = el.scrollHeight
    } else {
      setUnseen(true)
    }
  }, [lastSeq])

  function onScroll(): void {
    const el = listRef.current
    if (!el) return
    following.current = isAtBottom(el)
    if (following.current) setUnseen(false)
  }

  function jumpToLatest(): void {
    const el = listRef.current
    if (el) el.scrollTop = el.scrollHeight
    following.current = true
    setUnseen(false)
  }

  const listStyle: CSSProperties = { maxHeight: height }

  return (
    <section data-slot="log-tail" className={cn("min-w-0", className)}>
      {title && <h3 className="mb-1.5 text-xs font-medium text-apt-text-muted">{title}</h3>}
      <div className="relative overflow-hidden rounded-lg border border-apt-border bg-apt-bg">
        <div
          ref={listRef}
          role="log"
          aria-live="polite"
          aria-label={title}
          tabIndex={0}
          onScroll={onScroll}
          className="overflow-auto py-2 font-mono text-xs leading-relaxed outline-none focus-visible:ring-2 focus-visible:ring-apt-border-strong"
          style={listStyle}
        >
          {shown.length === 0 ? (
            <div className="px-3 py-1 text-apt-text-dim">{emptyLabel}</div>
          ) : (
            shown.map((line) => {
              const kind = KIND[line.kind] ?? KIND.info
              return (
                <div
                  key={line.seq}
                  data-slot="log-tail-line"
                  data-kind={line.kind}
                  className={cn("flex gap-2.5 px-3", kind.rowClass)}
                >
                  {numbered && (
                    <span className="w-[2.6em] flex-none select-none text-right text-apt-text-dim">
                      {String(line.seq).padStart(4, "0")}
                    </span>
                  )}
                  {timestamps && (
                    <span className="flex-none text-apt-text-dim">{formatLogTime(line.at)}</span>
                  )}
                  <span aria-hidden className={cn("w-[1em] flex-none text-center", kind.glyphClass)}>
                    {kind.glyph}
                  </span>
                  <span className="min-w-0 whitespace-pre">{line.text}</span>
                </div>
              )
            })
          )}
        </div>
        {unseen && (
          <Button
            variant="secondary"
            size="xs"
            className="absolute right-3 bottom-2.5 shadow-md"
            onClick={jumpToLatest}
          >
            <ArrowDown aria-hidden />
            Jump to latest
          </Button>
        )}
      </div>
    </section>
  )
}
