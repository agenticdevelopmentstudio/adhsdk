"use client"

import { cn } from "../lib/utils"
import { CopyButton } from "./copy-button"

// Follows the "Code" card in the ADH Sites elements mockup
// (docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, `pre.code`):
// a bordered monospace block that scrolls sideways (or wraps, with `wrap`), with the language as a
// small label and a copy button. No syntax highlighting: `ui` cannot import a
// highlighter, so the code renders as plain text.

export interface CodeSnippetProps {
  /** The code, rendered verbatim as text. */
  code: string
  /** An optional language name, shown as a small label. */
  language?: string
  /**
   * Wrap long lines inside the box instead of scrolling it sideways: for a shell command in a
   * narrow surface (a dialog), where a long line would otherwise push its container wider. Line
   * breaks in `code` stay where they are, and the copy button still copies `code` exactly.
   */
  wrap?: boolean
  className?: string
}

export function CodeSnippet({ code, language, wrap = false, className }: CodeSnippetProps) {
  return (
    <div
      data-slot="code-snippet"
      className={cn(
        "relative min-w-0 overflow-hidden rounded-lg border border-apt-border bg-apt-surface-2",
        className,
      )}
    >
      <div className="absolute right-2 top-2 flex items-center gap-2">
        {language ? (
          <span
            data-slot="code-snippet-language"
            className="font-mono text-[0.65rem] uppercase tracking-[0.08em] text-apt-text-dim"
          >
            {language}
          </span>
        ) : null}
        <CopyButton getText={() => code} label="Copy code" />
      </div>
      <pre
        className={cn(
          "m-0 px-3.5 py-2.5 pr-24 font-mono text-[0.78rem] leading-relaxed text-apt-text",
          wrap ? "whitespace-pre-wrap" : "overflow-x-auto",
        )}
      >
        <code className={wrap ? "whitespace-pre-wrap [overflow-wrap:anywhere]" : "whitespace-pre"}>{code}</code>
      </pre>
    </div>
  )
}
