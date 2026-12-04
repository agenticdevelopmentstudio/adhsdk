
```
┌───────────────────────────────────────────────────┐
│ ☐ │ Name ▲     │ Email          │ Phone           │  ← sticky header (sortable = button + caret; ☐ = select-all)
├────┼────────────┼────────────────┼─────────────────┤
│ ☐  │ Ada        │ ada@x.io       │ +1 555 0100     │  ← row (aria-selected)
│ ☑  │ Grace      │ grace@x.io     │ +1 555 0101     │  ← selected row (bg-apt-gold/15)
└────┴────────────┴────────────────┴─────────────────┘
```

- Container: `border border-apt-border rounded-lg overflow-auto`.
- Header: `bg-apt-surface-2`, sticky (`position: sticky; top: 0`), `text-apt-text-muted`, mono caption style; a sortable header is a `<button>` with a `ChevronUp`/`ChevronDown` caret in `apt-text-muted`.
- Row: `text-apt-text`, hover `bg-apt-surface-2`, selected `bg-apt-gold/15`; divider `border-t border-apt-border`.
- Selection checkbox column: width `2.75rem`, not resizable.
- Column widths come from a CSS grid template built from each column's `width` — or, with `autoSizeColumns`, from the measured width of each column's widest cell, which the user may override by dragging the column's trailing border (`cursor-col-resize`, `hover:bg-apt-gold/40`, matching the topic list's rail handle).
- Resize handle: `absolute top-0 right-0 h-full w-1.5 translate-x-1/2` on the trailing border of each resizable column header, straddling the border. The last column's handle always drops `translate-x-1/2`, so it sits inside the grid's edge instead of 3px past it, which would widen the scroller and show a horizontal scroll bar on a list that fits. That holds with a filler track after it too, since the filler shrinks to nothing once the columns fill the box.
- No raw hex; no `!important`.
- Group header row (`groupBy`): one cell spanning every column (`grid-column: 1 / -1`) on `bg-apt-surface-2` with `border-t border-apt-border`; the label is `text-xs font-semibold text-apt-text-muted`, `px-3 py-1.5`, truncated.
