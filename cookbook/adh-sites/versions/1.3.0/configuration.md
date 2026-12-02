
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `workspaceSlug` | `string` | required | The workspace whose sites to show; also the visitor routes' owner handle and the address prefix |
| `path` | `readonly string[]` | required | The segments below `/<workspace>/sites` |
| `navigate` | `(segments: string[]) => void` | required | Go to new segments below `/<workspace>/sites` |

`AdhSitesVisitorFeature` takes `owner` (the handle, required), `path` and `navigate` as above but below `/<owner>/sites`, and `signInHref` (required, the host's sign-in link that returns to the page).

`NewSiteWizard` also takes `initialTemplateKey`, `takenSlugs`, `onClose` and `onCreated`; `SiteArranger` takes `document`, `onChange`, `sampleData` and `className`; `SiteLayoutPane` and `SiteFilesSection` take the site (by slug and as `AdhManagedSite`).

Fixed values in source: the clock period (30 seconds, `CLOCK_MS`); the standard spans (`SPAN_OPTIONS`: 60, 360, 1440, 4320, 10080, 43200 minutes); the span a timer starts at when turned on (1440 minutes, `SITE_DEFAULT_SPAN_MINUTES`); the wizard's starting lifespan (24-hour inactivity timer restarting on push, 24-hour archive timer) and visibility (Ecosystem); the Custom key (`custom`); the slug limit (64) and reserved slugs; the file limit (25 MiB, `SITE_FILE_MAX_BYTES`) and accepted types (`SITE_FILE_ACCEPT`: `image/*,application/pdf,text/*,.md,.csv,.json`); the palette drag type (`application/x-adh-site-element`); the gallery thumbnail's layout width and scale (640px, 0.4); the Data key hint's quote limit (80 characters); the document limits, which are the catalog's rules from `@adh-sdk/site-renderer`; the theme key sent on a theme change (`SITE_THEME_KEY`, `fishlamp`); the archived-deletion bounds (1 to 365 days, from adhbackend `siteSettingsSchema`); the Archived row id (`@archived`). A host `@import`s `@adh-sdk/adh-sites/sources.css` once so Tailwind scans the package's classes.

