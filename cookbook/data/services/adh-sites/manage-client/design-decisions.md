
- **Decision**: The list calls follow the cursor to the end and return every site.
  **Rationale**: The Sites pages count and filter the whole list (live against archived, active against inactive) and an ecosystem's sites are few, so one complete list is simpler than paging in the interface.
  **Approved**: pending

- **Decision**: Every query key starts with `["adh-sites", tenant]`, and every write invalidates `["adh-sites"]`.
  **Rationale**: A state change moves a site between the live and archived lists and changes its row, its page and its data at once; invalidating everything is one rule that cannot miss a read, and keying by tenant keeps one account's sites from reading as fresh for another.
  **Approved**: pending

- **Decision**: The two lists refetch every 30 seconds and on window focus; single reads do not poll.
  **Rationale**: The backend's sweep moves sites between states on a timer, and the lists are where that shows; the site and settings reads refresh through invalidation.
  **Approved**: pending

- **Decision**: A write made before the ecosystem is known throws instead of sending.
  **Rationale**: A request to an empty ecosystem segment would address the wrong route; failing in the client surfaces the mistake as the mutation's error.
  **Approved**: pending

- **Decision**: `isSitesFeatureOff` matches status and code together.
  **Rationale**: A 404 is also an unknown site and a 403 is also a refused caller; only the backend's guard codes mean Sites is off for the ecosystem.
  **Approved**: pending

