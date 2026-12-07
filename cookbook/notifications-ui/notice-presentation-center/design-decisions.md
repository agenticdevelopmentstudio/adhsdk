
**Decision**: A hide is remembered in memory and survives receive, restyle and reconcile until the notice leaves or is reshown.
**Rationale**: Otherwise the restyle a display override sends, or the next reconcile, would bring a hidden notice straight back; persisting it would outlive the notices it names.
**Approved**: 2026-12-06

**Decision**: `reshow` honours the notice's current style, including a `.hide` override.
**Rationale**: The parent design says reshow presents "with its current style"; to force a style, set an override first.
**Approved**: 2026-12-06
