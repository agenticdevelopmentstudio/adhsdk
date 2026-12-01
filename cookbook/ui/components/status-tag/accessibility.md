
- **Role/trait**: none is set; the element is a plain `span`, so it is read as text in the document flow.
- **Label requirements**: the `status` text is the accessible content. The component adds no `aria-label`, and it does not accept one because it does not spread extra props.
- **Decorative dot**: the dot is marked `aria-hidden`, so screen readers announce only the status word.
- **Color is not the only signal**: the status word itself is always rendered, so meaning does not depend on the tone color.
- **State announcements**: Not applicable: StatusTag has no internal state that changes, and it sets no live region, so a status that changes later is not announced.
- **Tap target**: Not applicable: StatusTag is not interactive, so the 44×44pt minimum does not apply.
- **Not focusable**: the element has no `tabindex` and no handlers.
- **contrast**: NEEDS REVIEW: Not implemented in source. The `apt-*` tone colors are drawn at 0.72rem on a 10 percent tint of themselves or on the bare surface, and the source states no contrast ratio; measuring each tone token against the surfaces it sits on would settle whether WCAG 2.1 AA (4.5:1) is met.

