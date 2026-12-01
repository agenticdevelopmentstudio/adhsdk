
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `workspaceSlug` | `string` | required | The workspace whose sites to show; also the visitor routes' owner handle and the address prefix |
| `path` | `readonly string[]` | required | The segments below `/<workspace>/sites` |
| `navigate` | `(segments: string[]) => void` | required | Go to new segments below `/<workspace>/sites` |

Fixed values in source: the clock period (30 seconds, `CLOCK_MS`); the standard spans (`SPAN_OPTIONS`: 60, 360, 1440, 4320, 10080, 43200 minutes); the span a timer starts at when turned on (1440 minutes); the theme key sent on a theme change (`SITE_THEME_KEY`, `fishlamp`); the archived-deletion bounds (1 to 365 days, from adhbackend `siteSettingsSchema`); the Archived row id (`@archived`). A host `@import`s `@adh-sdk/adh-sites/sources.css` once so Tailwind scans the package's classes.

