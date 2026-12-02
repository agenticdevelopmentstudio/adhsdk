
- **Decision**: The list calls follow the cursor to the end and return every site.
  **Rationale**: The Sites pages count and filter the whole list (live against archived, active against inactive) and an ecosystem's sites are few, so one complete list is simpler than paging in the interface.
  **Approved**: pending

- **Decision**: Every query key starts with `["adh-sites", tenant]`, and every write invalidates `["adh-sites"]`.
  **Rationale**: A state change moves a site between the live and archived lists and changes its row, its page and its data at once; invalidating everything is one rule that cannot miss a read, and keying by tenant keeps one account's sites from reading as fresh for another.
  **Approved**: pending

- **Decision**: The two lists and the open site refetch every 30 seconds and on every window focus (`'always'`); the settings read does not poll.
  **Rationale**: The backend's sweep moves sites between states on a timer, and both the lists and an open site show that; the list polls use other keys, so the site needs its own. `'always'` is needed because the toolkit client's 5-minute `staleTime` would otherwise skip the focus re-read. The settings read refreshes through the writes' invalidation.
  **Approved**: pending

- **Decision**: The bodiless deletes go through `authedRequest`, not `authedJson`.
  **Rationale**: The backend may answer a delete with `204 No Content`, and `authedJson` throws on a 204 because it has no body to parse; `authedRequest` resolves on any 2xx.
  **Approved**: pending

- **Decision**: A write's invalidation is fired, not awaited, and a delete or slug rename removes the old slug's entries before it.
  **Rationale**: react-query holds a write pending until a promise returned from `onSuccess` settles, so a returned invalidation would keep every write busy until every Sites read had re-read. Entries under a slug that no longer exists would refetch into a 404, so they are dropped instead.
  **Approved**: pending

- **Decision**: A write made before the ecosystem is known throws instead of sending.
  **Rationale**: A request to an empty ecosystem segment would address the wrong route; failing in the client surfaces the mistake as the mutation's error.
  **Approved**: pending

- **Decision**: `isSitesFeatureOff` matches status and code together.
  **Rationale**: A 404 is also an unknown site and a 403 is also a refused caller; only the backend's guard codes mean Sites is off for the ecosystem.
  **Approved**: pending

