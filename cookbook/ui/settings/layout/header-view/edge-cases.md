
- **Null/empty input**: `title` is a required, non-optional string
  parameter with no default value. Passing an empty string is valid and
  produces a component whose label displays an empty string — an
  empty-but-present label with a near-zero intrinsic width. No guard exists
  against this and none is needed, since a required string value cannot be
  missing.
- **Boundary values**: Very long `title` strings, or a long title at a
  large text size. The label word-wraps rather than clipping or truncating,
  and yields horizontally, so a title too wide for its container wraps onto
  further lines and never widens the container: the component activates no
  width constraint of its own, and its width is whatever ancestor view
  constrains it.
- **Concurrent access**: Not applicable — the component is confined to the
  UI thread, so construction and every property mutation are serialized to
  that thread.
- **Error states**: Not applicable — the component has no dependency on
  network, database, or file-system access, and the source shows no error
  path of any kind.
- **Offline/disconnected state**: Not applicable — the component performs
  no networking.

