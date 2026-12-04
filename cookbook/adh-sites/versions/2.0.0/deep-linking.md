
| Platform | URL Pattern |
|----------|-------------|
| Web | `/<workspace>/sites` (the list) |
| Web | `/<workspace>/sites/archived` (the list with Archived unfolded) |
| Web | `/<workspace>/sites/new` (the new site wizard) |
| Web | `/<workspace>/sites/new/<template>` (the wizard with a template chosen, on Name) |
| Web | `/<workspace>/sites/<slug>` (a site) |
| Web | `/<workspace>/sites/<slug>/settings` (its settings) |
| Web | `/<workspace>/sites/<slug>/layout` (its layout) |

A site's public address is `/<ecosystem handle>/sites/<slug>`: the handle names the site's ecosystem, which is the workspace's own handle only for the workspace's own ecosystem. The `<workspace>` above is the workspace a member opens; a site's own address is the one the backend gives it (`address.path`). A visitor reaches the same paths under the owner's handle, an ecosystem's site handle or a workspace's handle: `/<owner>/sites` (the owner's list) and `/<owner>/sites/<slug>` (a site); a site asked for at an old address (the workspace's, or a handle the ecosystem gave up) is served with its current address, and `onMoved` hands that path to the host to replace the URL; every other path draws "This site is not available" for a visitor. The host decides which component to mount, `AdhSitesFeature` for a member and `AdhSitesVisitorFeature` otherwise.

The package owns the grammar below the prefix (`parseSitesPath`, `sitesPathOf`); the host owns the prefix and turns `navigate`'s segments into a URL.

