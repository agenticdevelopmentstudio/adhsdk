
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `step_track.done` | " (done)" | Visually hidden text after the name of a done step |
| `step_track.failed` | " (failed)" | Visually hidden text after the name of the failed step |

Both strings are hardcoded English with no override prop, and they include a leading space. The step names are host-supplied and are the host's to translate. The glyphs (tick, cross) and the step numbers are fixed and not locale-formatted, so a host that needs non-Western digits has no way to change them. The layout uses symmetric margins (`mx-2`) and a flex row, so a right-to-left page lays the steps out from the right, but the source has no direction-specific handling.

