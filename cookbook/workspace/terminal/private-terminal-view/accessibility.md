
- **Role/trait**: None. The view returns false for being an accessibility element; nil for its role, role description, label, value and selected text; an empty identifier; zero characters; empty selected and visible character ranges; false for being focused; and refuses press.
- **Children**: The view returns an empty list of accessibility children.
- **Label requirements**: None are provided; the source offers no label or description to a screen reader.
- **Announce state changes**: Not applicable: nothing is exposed, so nothing is announced.
- **Minimum tap target**: Not applicable: the view is a macOS terminal surface with no discrete control; its size comes from the hosting layout.
- **Keyboard**: Keyboard input is the terminal's own path through the send entry point; the class adds no key handling of its own.

