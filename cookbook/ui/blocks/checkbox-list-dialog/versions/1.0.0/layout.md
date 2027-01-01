
```
┌ {title} ───────────────────────────────────── × ┐   max 32rem wide
│  {description}                                    │   only when given
│                                                   │
│  ┌ list: scrolls past 20rem ───────────────────┐ │
│  │ [x] label                      detail       │ │   one row per thing
│  │     note under the label                    │ │
│  │ [ ] label                                   │ │
│  └─────────────────────────────────────────────┘ │
│  — or, with no rows: {emptyMessage} —             │
│  [ extra action ]                                 │   outline, small
│                                                   │
│  {error line, red}                                │   only when there is one
│                          [ Cancel ]  [ Confirm ]  │   footer, right aligned
└───────────────────────────────────────────────────┘
```

- The header, the busy-locked body, the error line and the footer stack in a grid with the Dialog's own gap.
- Each row is a label that spans the row: the box at the left, top aligned with the first line, then the label and detail on one baseline, then the note.
- Row gap is 4px (`gap-1`); a row has 8px of horizontal and 6px of vertical padding and a `bg-apt-surface-2` fill on hover.
- The × is shown only while no confirm runs.

