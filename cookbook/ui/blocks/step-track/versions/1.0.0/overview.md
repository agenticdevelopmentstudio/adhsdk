
StepTrack is a read-only progress row. It takes an ordered list of step names and the index of the current step, and shows each step as a small round mark followed by its name, with a thin connector rule between neighbours. A step before the current one is done and shows a tick; the current step shows its number on the accent colour, or a cross on red when the run failed there; a later step shows its number, dim. The source comment names it the "Steps" card in the ADH Sites element mockups.

The component is purely presentational. The host owns the step names, the current index and the failed flag; StepTrack keeps no state, reads nothing, and has no interactive controls. The row wraps onto further lines on narrow widths, and each connector shrinks to a short rule rather than pushing a step off the edge.

The state of a step is derived by an exported pure function, `stepTrackState(index, current, failed)`, which returns one of `done`, `current`, `failed` or `todo`. The component renders from it, and a host may call it directly.

