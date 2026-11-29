
- **Data handled**: Only the skill text its caller passes in (name, description, body, paths, content), which it inspects and does not keep.
- **Storage**: None; it persists nothing.
- **Transmission**: None; it performs no network access.
- **Retention**: None; a reason string that embeds a path (`path <the path> appears twice`) lives only as long as the caller holds it.

