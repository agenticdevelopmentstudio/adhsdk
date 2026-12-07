
- **Decision**: The list calls follow the cursor to the end and return every site.
  **Rationale**: The Sites pages count and filter the whole list (live against archived, active against inactive) and an ecosystem's sites are few, so one complete list is simpler than paging in the interface.
  **Approved**: pending

- **Decision**: Every query key starts with `["adh-sites", tenant]`, and each write invalidates only the reads it changed, through the prefixes `managedAll`, `ownerAll` and a site's own key (exactly).
  **Rationale**: Invalidating `["adh-sites"]` on every write re-read every open site's data, logs and files for a change to one record (phase 6 of the Sites redesign). Each write's reach is small and known: a record sits in the ecosystem's lists and, through its title, state and visibility, in the owner lists; settings, data and files stand alone. Keying by tenant keeps one account's sites from reading as fresh for another.
  **Approved**: pending

- **Decision**: The two lists and the open site refetch every 30 seconds and on every window focus (`'always'`); the settings read does not poll.
  **Rationale**: The backend's sweep moves sites between states on a timer, and both the lists and an open site show that; the list polls use other keys, so the site needs its own. `'always'` is needed because the toolkit client's 5-minute `staleTime` would otherwise skip the focus re-read. The settings read refreshes through the writes' invalidation.
  **Approved**: pending

- **Decision**: A site's files read refetches every 10 minutes and on every window focus (`'always'`).
  **Rationale**: Each listed file carries a presigned GET that lives 15 minutes; without a re-read, an open card's thumbnails and links would answer 403 once it lapsed, and the toolkit client's 5-minute `staleTime` with a focused tab would never re-read. Ten minutes leaves room for a slow fetch before the old URLs expire.
  **Approved**: pending

- **Decision**: The bodiless deletes go through `authedRequest`, not `authedJson`.
  **Rationale**: The backend may answer a delete with `204 No Content`, and `authedJson` throws on a 204 because it has no body to parse; `authedRequest` resolves on any 2xx.
  **Approved**: pending

- **Decision**: A write's invalidation is fired, not awaited, and a delete or slug rename removes the old slug's entries before it.
  **Rationale**: react-query holds a write pending until a promise returned from `onSuccess` settles, so a returned invalidation would keep every write busy until every read it invalidated had re-read. Entries under a slug that no longer exists would refetch into a 404, so they are dropped instead.
  **Approved**: pending

- **Decision**: A manager's live site feed reads its site and data through this cache (`managedSiteFeedCache`), on the keys `useManagedSite` and the Data topic read.
  **Rationale**: Opening a site otherwise read it twice (the frame's read and the feed's) and could not use a hover's prefetch; through the cache, a fresh entry serves the first paint and the feed's own fresh reads land where the panes read. It is a function of the client and tenant so the feed stays free of React and a test can hand it any client.
  **Approved**: pending

- **Decision**: A write made before the ecosystem is known throws instead of sending.
  **Rationale**: A request to an empty ecosystem segment would address the wrong route; failing in the client surfaces the mistake as the mutation's error.
  **Approved**: pending

- **Decision**: `isSitesFeatureOff` matches status and code together.
  **Rationale**: A 404 is also an unknown site and a 403 is also a refused caller; only the backend's guard codes mean Sites is off for the ecosystem.
  **Approved**: pending

- **Decision**: A site's address comes from the backend (`address.path`) and names the site's ecosystem; the client never builds one from the workspace slug.
  **Rationale**: The first segment of `/<handle>/sites/<slug>` is the ecosystem's handle, which is the workspace's own slug only for a workspace's own ecosystem, and a handle can change; only the backend knows the current one, and a slug is unique only within its ecosystem.
  **Approved**: pending

- **Decision**: The ecosystem's handle has its own read, write, hook and mutation (`fetchSiteEcosystemAddress`, `saveSiteEcosystemAddress`, `useSiteEcosystemAddress`, `saveAddress`) under `adhSitesKeys.address`.
  **Rationale**: The handle belongs to the ecosystem, not to a site: one write moves every site's address, and the same invalidation as every other write refreshes each list and site that carries it.
  **Approved**: pending

- **Decision**: A file upload goes straight from the browser to storage through a presigned PUT, between a start call and a complete call.
  **Rationale**: The bytes never pass through the API, so its body limits and memory never see them. The start call lets the backend refuse the name, size and quota before any byte moves, and the complete call is where it confirms the object.
  **Approved**: pending

- **Decision**: A failed or aborted PUT deletes its pending file and rethrows the PUT's error, even when that delete fails.
  **Rationale**: The caller needs the reason the upload failed, not the reason the tidy-up failed; a pending file left behind is the backend's to sweep.
  **Approved**: pending

- **Decision**: A complete call refused with an HTTP status deletes the pending file; one that fails with no status deletes nothing.
  **Rationale**: A pending file counts against the site's file limit until the backend reaps it after 24 hours, so a refused complete should not leave one. A network failure leaves the outcome unknown: the backend may have completed the file and replaced an older one at that path, so a delete could lose both, while the reaper clears a file that really is still pending.
  **Approved**: pending

- **Decision**: `putPresigned` lives at the root of `@adh-sdk/data`, and this Sites ingredient specifies it.
  **Rationale**: It is generic, so the root is the lowest tier that can hold it; the site upload is its only caller so far, so its behavior is written down here until a second caller earns it a recipe of its own.
  **Approved**: pending

- **Decision**: Signed out, the owner list reads the backend's anonymous twin through `publicJson`, and the hook keys the list by whether the reader is signed in.
  **Rationale**: The signed-in route refuses a caller with no token, and a visitor's page must still list the owner's public sites. Sending no bearer keeps the anonymous answer free of any identity. With the signed-in state in the key, a sign-in reads the wider list at once instead of serving the anonymous rows as fresh for the cache's `staleTime`.
  **Approved**: pending

- **Decision**: The metadata read for a public site page is a server-only entry that is always anonymous and throws on anything but a 2xx or a 404.
  **Rationale**: A server component in the fleet holds no viewer identity, and an anonymous answer is safe to cache and share, so a site that is not public reads as `null` there and the page body reads it as the visitor in the browser. Keeping it out of the client barrel keeps a server `fetch` with Next's `revalidate` out of client bundles. Throwing on other failures, as `fetchPublicPrincipal` does, keeps "we could not ask" apart from "there is nothing there", and the page decides what each means.
  **Approved**: pending
