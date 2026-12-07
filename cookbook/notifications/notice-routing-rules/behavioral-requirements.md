
### NoticeDisplayOverride

- **override-cases**: `NoticeDisplayOverride` MUST have exactly three cases: `style(Notice.Urgency)`, `items(NoticeStyleSet)` and `hide`; it is `Codable`, `Sendable` and `Equatable`.
- **override-encoding**: `style(u)` MUST encode as the bare urgency string, `hide` as the string `"hide"`, and `items(set)` as `{"items": <set>}`.
- **override-decoding**: Decoding MUST also accept `{"style": "<urgency>"}` as `style`.
- **override-lenient**: On `Notice`, a `displayOverride` of an unknown shape MUST decode as nil without failing the notice.
- **notice-field**: `Notice` MUST carry `displayOverride: NoticeDisplayOverride?` under the coding key `displayOverride`, omitted when nil.

### Resolution

- **override-wins**: `style(for:effectiveUrgency:)` MUST consult `notice.displayOverride` before the rule overrides: `style(u)` answers the set for `u`, `items(set)` answers `set`, `hide` answers the effective urgency's set with no items (`hidden`).
- **override-absent**: With no display override, resolution MUST be unchanged: the first matching rule override, then the urgency's set.
- **defaults-unchanged**: The built-in sets MUST stay: fyi a toast with auto-dismiss 8, eventually and soon a toast, now a floating centre alert, emergency full screen.
