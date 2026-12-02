
| State | Appearance change |
|-------|------------------|
| Default | The list, wizard, site view, layout or settings the path names |
| Pressed | Delegated to the `@adh-sdk/ui` buttons and menu items |
| Disabled | "New site" and the template starters for a member, with the managers-only tooltip; row actions while that site's `setState` is pending; header triggers while any write is pending; Clear on a site that is not active; Save and Discard while the form is unchanged or saving, and Save while the slug is reserved; wizard Next until its step is complete and while a check runs; wizard buttons while creating; refused palette chips; layout Save while unchanged or busy; the Files drop zone on a site that is not active |
| Focused | Delegated to the `@adh-sdk/ui` components; the visibility trigger draws `focus-visible:ring-2 ring-apt-gold/40` |
| Loading | "Loading…" in the detail panel, the rail's empty label, the settings and layout panes, and the Data and Files cards; the rail level shows busy while fetching; "Checking…" while a layout is validated; "Creating…" while a site is created; a progress bar per upload |
| Empty | "No sites yet" with the starters; "Nothing to see here" in the visitor list; "No data pushed yet." and "No log streams yet." in the Data card; "No files yet." in the Files card; an empty arranger page with its drop zone; the Archived card draws nothing |
| Error | The scope and list error states; write errors above the list table (under the empty state when there are no live sites), a failed refetch inline over a still-drawn site, under the site header, above the settings form, in the Danger zone and inside confirms; the slug's problem on Name; layout faults on Arrange and in the layout view; an upload's error row; a JSON field's parse error |
| Missing | "This site doesn't exist" with Back to Sites; for a visitor, "This site is not available" (with Sign in when signed out), the same as a site the visitor may not see |
| Inactive / Archived site | The warning banner with Activate over the site; Extend hidden; Clear disabled |

