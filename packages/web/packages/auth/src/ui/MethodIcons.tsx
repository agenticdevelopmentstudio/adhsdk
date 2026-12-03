import type { ReactElement } from 'react'

// The glyphs for LoginCard's credential methods, drawn to sit beside the provider marks
// (GithubIcon, the host's provider icons) at the same 18px: outline strokes in currentColor,
// so each button's own text colour paints them.

/** Email: an envelope. */
export function EmailIcon(): ReactElement {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true">
      <path fill="none" stroke="currentColor" strokeWidth="1.8" d="M3 5.5h18v13H3z M3 6l9 7 9-7" />
    </svg>
  )
}

/** Passkey: a person with a key. */
export function PasskeyIcon(): ReactElement {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true">
      <circle cx="8" cy="9" r="4" fill="none" stroke="currentColor" strokeWidth="1.8" />
      <path
        fill="none"
        stroke="currentColor"
        strokeWidth="1.8"
        d="M2 20c0-3.3 2.7-5.5 6-5.5 1.3 0 2.5.3 3.4.9M15 11.5a3 3 0 1 1 3 3v6l-1.5-1.2L15 20.5v-6"
      />
    </svg>
  )
}

/** Token: a key's bow and bit. */
export function TokenIcon(): ReactElement {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true">
      <circle cx="7.5" cy="12" r="4" fill="none" stroke="currentColor" strokeWidth="1.8" />
      <path fill="none" stroke="currentColor" strokeWidth="1.8" d="M11.5 12H22M18 12v3.5M21 12v2.5" />
    </svg>
  )
}
