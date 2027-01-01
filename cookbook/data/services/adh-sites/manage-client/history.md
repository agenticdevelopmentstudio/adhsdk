
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 3.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 3.1.0 | 2026-12-14 | Mike Fullerton | putManagedSiteData and the putData mutation: write one data key's whole value |
| 3.0.0 | 2026-12-07 | Mike Fullerton | Phase 7: the upload is one authedUpload PUT through the hub with no clean-up; putPresigned, the start and complete calls and their requirements are gone; files are read by id from a content address that does not expire |
| 2.2.0 | 2026-12-03 | Mike Fullerton | Writes invalidate only the reads they changed; managedAll, ownerAll, data and logs keys; managedSiteFeedCache for the site feed; the prefetch warms the data too |
| 2.1.0 | 2026-12-03 | Mike Fullerton | useManagedSite takes frameFromList, answering from a cached list row as placeholder data (site-frame-from-list), and usePrefetchManagedSite warms a site's entry (site-prefetch). Vectors 047 and 048; forget-old-slug names SiteDataPane, which replaced SiteDataSection. |
| 2.0.0 | 2026-12-02 | Mike Fullerton | Site address types, ecosystem address handle read/save, hook, mutation and key; public meta carries address |
| 1.3.0 | 2026-12-01 | Mike Fullerton | Phase 10: the signed-out owner list through publicJson at /api/public/sites, the signed-in state in the owner key, and fetchPublicSiteMeta as the server-only ./adh-sites/server entry (vectors 029-034) |
| 1.2.0 | 2026-12-01 | Mike Fullerton | Phase 9: create, validate, the file calls (deleteManagedSiteFile through authedRequest), putPresigned, the files hook and the create, uploadFile and deleteFile mutations; claims wire.ts and presigned-put.ts |
| 1.1.1 | 2026-12-01 | Mike Fullerton | Point vectors 014-015 at the new hook tests; the hooks now have partial test coverage |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Review fixes: 204 deletes through authedRequest, open site polls, focus refetch 'always', voided invalidation, old-slug entries removed |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial ingredient for the ADH Sites phase 8 manager client |
