
- **Empty `code`.** The block renders an empty `pre`/`code` with the copy button; the copy button does nothing because the empty string is not copied (MUST, via the shared `CopyButton`).
- **Empty `language`.** An empty string is falsy, so no label renders (MUST).
- **Very long line.** The line does not wrap; the `pre` scrolls horizontally (MUST). With `wrap`, it wraps inside the block, breaking inside a word when it has to (MUST). Either way the block never grows wider than its container.
- **Many lines.** The block grows in height with the line count; the source sets no maximum height and no vertical scroll (MUST NOT truncate).
- **Long language name.** The label has no truncation and sits in an absolutely positioned row. A name wider than about `3.5rem` (the `6rem` reserve minus the `0.5rem` right inset, the 24px button and the `0.5rem` gap) can overlap the first line of code; the source does not guard against it (SHOULD keep names short).
- **Short first line.** The `pre` reserves `6rem` on the right even when the first line is short, so the code never sits under the overlay row (MUST).
- **HTML-like text.** `code` is rendered as a React text child, so markup characters such as angle brackets are shown literally and not interpreted (MUST).
- **Clipboard unavailable or denied.** Not handled by `CodeSnippet`; the shared copy button treats a failed write as a silent no-op, so no error is shown to the user (MUST NOT show an error, per its recipe).
- **Concurrent access.** Not applicable: the component is a pure function of its props with no shared state; the only timer belongs to the copy button.
- **Offline or disconnected state.** Not applicable: the component makes no network request and copying uses the local clipboard.
- **Prop changes.** Because the text is read when the button is clicked, a changed `code` prop is what gets copied, not the value from first render.

