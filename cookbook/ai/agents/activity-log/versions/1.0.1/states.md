
Not applicable — this is a persistent log and its undo operation, not a visual component. The only runtime state is per entry: not undone (`undoneAt` nil) and undone (`undoneAt` and `undoneBy` set). It moves one way, through `markUndone`, and never back.

