
| State | Appearance change |
|-------|------------------|
| Default | The list, site view or settings the path names |
| Pressed | Delegated to the `@adh-sdk/ui` buttons and menu items |
| Disabled | "New site" and the template starters always disabled with the coming-soon tooltip; row actions while that site's `setState` is pending; header triggers while any write is pending; Clear on a site that is not active; Save and Discard while the form is unchanged or saving, and Save while the slug is reserved |
| Focused | Delegated to the `@adh-sdk/ui` components; the visibility trigger draws `focus-visible:ring-2 ring-apt-gold/40` |
| Loading | "Loading…" in the detail panel, the rail's empty label, the settings pane and the Data card's tables; the rail level shows busy while fetching |
| Empty | "No sites yet" with the starters; "No data pushed yet." and "No log streams yet." in the Data card; the Archived card draws nothing |
| Error | The scope and list error states; write errors above the list table (under the empty state when there are no live sites), a failed refetch inline over a still-drawn site, under the site header, above the settings form, in the Danger zone and inside confirms |
| Missing | "This site doesn't exist" with Back to Sites |
| Inactive / Archived site | The warning banner with Activate over the site; Extend hidden; Clear disabled |

