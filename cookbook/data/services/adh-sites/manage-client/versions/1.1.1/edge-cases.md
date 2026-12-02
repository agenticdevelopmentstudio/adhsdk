
- A list page without a `sites` field adds no rows; a page without `nextCursor` ends the read like `nextCursor: null`.
- A list with many pages makes one request per page, in sequence; there is no upper bound on the number of pages.
- A failure on any page rejects the whole list; the rows already read are discarded.
- `state` and `cursor` left undefined are not sent; `withV1Query` drops them.
- An ecosystem id, slug, handle or data key holding `/`, a space or another reserved character is encoded, so it stays one segment.
- `isSitesFeatureOff` checks status and code together: a 403 `feature_not_enabled` or a 404 with another code is not the guard.
- A hook given an undefined argument stays disabled.
- A mutation made before the ecosystem is known throws before any request, and react-query reports that as the mutation's error.
- Every successful write invalidates every Sites read for every tenant, not only the site it changed.
- The two list hooks and the single-site hook refetch every 30 seconds while mounted, so a state change made by the backend's sweep shows without a reload; the settings read does not poll.
- The toolkit query client sets a 5-minute `staleTime`, so a plain `refetchOnWindowFocus: true` would skip the focus re-read for five minutes after a fetch; the list and site hooks use `'always'`.
- A delete answered `204 No Content` is a success; `authedJson` would throw on it, so the two deletes use `authedRequest`.
- A successful write settles before the invalidation's refetches finish; a refetch that fails afterwards does not turn the write into a failure.
- After a delete, or a rename of the slug, the old slug's site, data and logs entries are removed rather than invalidated, so no read refetches a site that no longer answers at that slug.

