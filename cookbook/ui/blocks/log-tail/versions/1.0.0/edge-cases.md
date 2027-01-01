
- **Empty lines**: With `lines` empty the component MUST show the empty label and no button. The effect that follows or flags new lines does nothing when there is no newest line.
- **Lines cleared while a button shows**: The unseen flag is not reset by an empty list, so the "Jump to latest" button stays until it is clicked or the reader scrolls to the end. The source does not handle this case.
- **Lines fewer than the height**: Content that does not fill the list leaves the distance from the end at zero, so the list stays in the following state.
- **Trimming at maxLines**: Only the newest `maxLines` render. Trimming alone does not mark lines unseen; only a change of the newest `seq` does.
- **Newest seq unchanged**: If new content arrives with the same newest `seq` (a line replaced in place, or a lower line prepended), the component does not scroll and does not flag unseen. The follow logic watches only the last `seq`.
- **maxLines zero or negative**: With a non-empty `lines`, a `maxLines` of 0 slices from the end of the array and shows no rows, so the empty label appears; a negative value slices from past the end and does the same. The source has no guard or validation, so a host SHOULD NOT pass either.
- **Duplicate seq**: Rows are keyed by `seq`, which the source says is unique. Duplicates are not detected and produce duplicate React keys.
- **Very long text**: A long line does not wrap (`white-space: pre`); the list scrolls horizontally. The text column is never truncated.
- **Multiline or indented text**: Newlines and runs of spaces in `text` are preserved.
- **Unknown kind**: Falls back to info styling; see **kind-fallback**.
- **Unparseable time**: Shows a blank time column; see **time-blank**.
- **Burst of lines while reading**: The list does not move; the button appears once. Further lines do not change it.
- **Burst of lines while following**: Each change of the newest `seq` scrolls to the end after layout, before paint, so the reader does not see the list jump.
- **Concurrent access**: Not applicable: state lives in one component instance, updated from the browser's single UI thread. Rapid prop updates are applied in order.
- **Error states, network and offline**: Not applicable: the component performs no I/O and has no error state; the host decides how failures in its stream appear, for example by adding an error line.

