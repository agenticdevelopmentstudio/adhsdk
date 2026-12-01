"use client"

import { useState, type ReactNode } from "react"

import { cn } from "../lib/utils"

// Follows the "Image" card in the ADH Sites elements mockup
// (docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html, `.imgph`):
// a `<figure>` holding a lazily loaded image and an optional caption. When
// there is no `src`, or the image fails to load, a striped "image unavailable"
// box takes its place at the mockup's 150px height, so a missing file never
// collapses the layout or shows the browser's broken-image glyph.

export interface ImageFigureProps {
  /** The image URL. Absent means the file is not available. */
  src?: string
  /** Alternative text; also names the placeholder box. */
  alt: string
  caption?: ReactNode
  className?: string
}

export function ImageFigure({ src, alt, caption, className }: ImageFigureProps) {
  // Remember which src failed rather than a bare flag, so a new src gets a
  // fresh attempt on its very first render.
  const [failedSrc, setFailedSrc] = useState<string>()
  const failed = src !== undefined && failedSrc === src

  const showImage = Boolean(src) && !failed
  return (
    <figure data-slot="image-figure" className={cn("m-0", className)}>
      {showImage ? (
        <img
          src={src}
          alt={alt}
          loading="lazy"
          decoding="async"
          onError={() => setFailedSrc(src)}
          className="block h-auto max-w-full rounded-lg border border-apt-border"
        />
      ) : (
        <div
          data-slot="image-figure-unavailable"
          role="img"
          aria-label={alt}
          className="flex h-[150px] items-center justify-center rounded-lg border border-apt-border bg-[repeating-linear-gradient(135deg,var(--color-apt-surface)_0_10px,var(--color-apt-surface-2)_10px_20px)] text-xs text-apt-text-dim"
        >
          <span aria-hidden>Image unavailable</span>
        </div>
      )}
      {caption ? (
        <figcaption className="mt-1.5 text-xs text-apt-text-dim">{caption}</figcaption>
      ) : null}
    </figure>
  )
}
