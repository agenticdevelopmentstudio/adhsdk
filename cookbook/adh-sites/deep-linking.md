
| Platform | URL Pattern |
|----------|-------------|
| Web | `/<workspace>/sites` (the list) |
| Web | `/<workspace>/sites/archived` (the list with Archived unfolded) |
| Web | `/<workspace>/sites/<slug>` (a site) |
| Web | `/<workspace>/sites/<slug>/settings` (its settings) |

The package owns the grammar below the prefix (`parseSitesPath`, `sitesPathOf`); the host owns the prefix and turns `navigate`'s segments into a URL.

