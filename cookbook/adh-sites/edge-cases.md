
- A site titled with an empty string is shown by its slug everywhere a name is drawn.
- A site whose `templateKey` is null or unknown to the catalog reads "Custom".
- A path whose first segment is `archived` always opens the list; a site with that slug cannot be addressed.
- An archived row in the unfiltered manager list, or in a member's visitor list, is filtered out of the live list.
- A manager with no archived sites still sees the rail's "Archived (0)" row, but the list pane draws no Archived card.
- The feature-off check reads only the live list's error; a failure of the archived list or the scope is not treated as feature-off.
- A timer that is due or overdue reads `1 min`, never `0 min` or a negative time, until the sweep acts and a list read picks up the change (`useManagedSites` and `useOwnerSites` in [adhsdk.ingredient.data.services.adh-sites.manage-client](cookbook:8d7e497a-7d39-4cff-a094-11d3950ed43a) refetch every 30 seconds).
- A time slightly in the future (clock skew) reads `0 s ago`.
- `stateChangedAt` or `deletesAt` null on an archived row shows `—`.
- The ecosystem's `archivedDeleteAfterDays` not yet loaded shows `…` in the Archived card and settings, "deleted later" in the Archive menu hint, and disables Change.
- A days draft that is empty, fractional, below 1 or above 365 keeps Save disabled; the form is not submitted.
- A span set outside the standard list (from the command line or the API) is offered in its sorted place, named in minutes, hours or days by `spanLabel`.
- Renaming the slug moves to the new slug's settings; a refetch of the old slug that fails keeps the form, because the form draws whenever data is present.
- Archiving from the settings Danger zone closes the confirm even when the call fails, and does not leave the page; the failure shows in the Danger zone. Archiving from the header menu navigates to the list only on success.
- Two writes that fail in turn: the site view shows only the most recently submitted failure.
- A data value that `JSON.stringify` cannot serialise (a cycle) or that stringifies to `undefined` shows as its string form.
- A site that is not active cannot have its data cleared, because the backend refuses data writes there.
- The settings pane rendered for a member shows only the explanation and makes no read.

