
LogTail is the "Log stream" card of the ADH Sites element mockups: a monospace tail of a stream's newest lines. Each line shows its sequence number, its time and a glyph for its kind (info, start, ok, warn or error), then its text with whitespace kept. The host owns the lines and their order; the component owns only the trimming to the newest `maxLines`, the scroll behavior and the "Jump to latest" button.

The defining behavior is the follow rule. While the reader is at the bottom the list stays pinned to its newest line as lines arrive. Once the reader scrolls up it stops following, so a burst of new lines cannot pull them back from what they were reading, and a "Jump to latest" button floats over the corner of the list once newer lines exist. "At the bottom" is measured when the list scrolls, never when lines arrive. The list is a polite live log region and is a keyboard focus stop so it can be scrolled with the keyboard.

