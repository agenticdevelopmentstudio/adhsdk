
- **Role/trait**: none is set. The code is exposed as a `pre` containing a `code` element, so it is read as preformatted code text.
- **Label requirements**: the copy button's accessible name is `Copy code` (set by `CodeSnippet` as the `label`); the language label is visible text in the flow of the overlay row.
- **State announcements**: Not applicable: `CodeSnippet` has no state of its own. The copy button changes its title to `Copied!` and swaps its icon, but the source adds no live region.
- **Keyboard path**: the copy button is a native `button`, so it takes focus and activates from the keyboard. The scrolling `pre` is covered by the open question on `focus-scroll-access`.
- **Tap target**: NEEDS REVIEW: Not implemented in source. The copy button is `size-6` (24px), below the 44×44pt Apple and 48×48dp Android minimums and below the 44 CSS pixel target of WCAG 2.1 success criterion 2.5.5 (level AAA); a decision on whether a desktop-web 24px target is acceptable here would settle it.
- **Contrast**: NEEDS REVIEW: Not implemented in source. The label is drawn at `0.65rem` in `apt-text-dim` on `apt-surface-2` and the code in `apt-text` at `0.78rem`; the source states no ratio, and measuring those token pairs against WCAG 2.1 AA (4.5:1) would settle it.

