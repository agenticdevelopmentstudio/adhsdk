
- **Role**: The root carries the `status` role, a polite live region, so assistive technology announces it without moving focus.
- **Label**: The root's accessible name is the `label` prop. The placeholders carry no text, so the label is the only thing a screen reader hears; a caller MUST pass a label that names what is loading (the Sites panes pass "Loading sites", "Loading data", "Loading files", "Loading archived sites", "Loading the settings" and "Loading the layout").
- **Keyboard**: The component holds nothing focusable and is skipped in the tab order.
- **Minimum tap target**: Not applicable: the component contains no interactive control.
- **Contrast**: The placeholders are decorative and carry no information, so WCAG 2.1 non-text contrast (3:1) does not bind them; the `apt-border` and `apt-surface-2` tokens are named only, with no resolved values in source.
- **Reduced motion**: The pulse comes from the Skeleton primitive's `animate-pulse` class; the component adds no reduced-motion handling of its own (see Accessibility Options).

