
- **Role/trait**: none is set; the root is a plain `div`, so its text is read in document order as ordinary content.
- **Label requirements**: the visible title and children are the accessible content. The component adds no `aria-label`.
- **Icon**: the icon is `aria-hidden`, so it adds nothing to the accessible name or description.
- **State announcements**: Not applicable: Callout has no internal state that changes, and it sets no live region.
- **Tap target**: Not applicable: Callout is not interactive, so the 44×44pt minimum does not apply.
- **Not focusable**: the root has no `tabindex` and no handlers of its own.
- **tone-announcement**: NEEDS REVIEW: Not implemented in source. The tone is carried by color and an `aria-hidden` icon, and `data-tone` is not exposed to assistive technology, so a screen reader user hears the same text for `info`, `success` and `warning`. Confirming whether the title or body text always states the tone, or whether a visually hidden prefix or a role is wanted, would settle it.
- **contrast**: NEEDS REVIEW: Not implemented in source. The `apt-text` color is drawn over a 10% tint of three `apt-*` tokens and the icon and edge colors sit on that tint; the source states no contrast ratio. Measuring `apt-text` on each tint, and each tone color against the tint for the non-text icon (3:1 under WCAG 2.1 AA), would settle it.

