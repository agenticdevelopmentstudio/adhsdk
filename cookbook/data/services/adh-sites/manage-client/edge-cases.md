
- A list page without a `sites` field adds no rows; a page without `nextCursor` ends the read like `nextCursor: null`.
- A list with many pages makes one request per page, in sequence; there is no upper bound on the number of pages.
- A failure on any page rejects the whole list; the rows already read are discarded.
- `state` and `cursor` left undefined are not sent; `withV1Query` drops them.
- An ecosystem id, slug, handle or data key holding `/`, a space or another reserved character is encoded, so it stays one segment.
- `isSitesFeatureOff` checks status and code together: a 403 `feature_not_enabled` or a 404 with another code is not the guard.
- A hook given an undefined argument stays disabled.
- A mutation made before the ecosystem is known throws before any request, and react-query reports that as the mutation's error.
- Every successful write invalidates every Sites read for every tenant, not only the site it changed.
- The two list hooks refetch every 30 seconds while mounted, so a state change made by the backend's sweep shows without a reload; the single-site and settings reads do not poll.

