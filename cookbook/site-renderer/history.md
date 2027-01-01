
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.9.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.9.2 | 2026-12-15 | Mike Fullerton | literal-fallback: the unfed rule is exported as isUnfed, so the Sites Data editor starts from the value the page draws; no behaviour changed (adh-sites-ux-fixes phase 6 review) |
| 1.9.1 | 2026-12-14 | Mike Fullerton | safety.ts's synced header names origin/main, not the deleted phase 8 branch; no requirement changed (adh-sites-ux-fixes phase 9 review) |
| 1.9.0 | 2026-12-14 | Mike Fullerton | A file list holds any number of the site's files: the snapshot's file-list files carries no maxItems (adh-sites-ux-fixes phase 8) |
| 1.8.0 | 2026-12-14 | Mike Fullerton | LiveSite's unfed gate skips bindings that carry a $literal (siteAwaitedReads), so typed text draws before the first push (adh-sites-ux-fixes phase 6 review) |
| 1.7.0 | 2026-12-14 | Mike Fullerton | The file-list kind (31 catalog kinds): its adapter, fileSizes, the noFiles empty part and the { files: [] } starter; site file names shown and downloaded whole under the wider file name rule (adh-sites-ux-fixes phase 4) |
| 1.6.0 | 2026-12-14 | Mike Fullerton | LiveSite takes an optional document prop: draws a given page instead of the stored one, with the feed's live data |
| 1.5.0 | 2026-12-14 | Mike Fullerton | A binding may carry $literal, drawn when its data is undefined, null or empty; an image or file link with no file is an empty part marked noFile; starter values for every kind (adh-sites-ux-fixes phase 2) |
| 1.4.1 | 2026-12-07 | Mike Fullerton | SiteRenderer takes file ids as fileIds (renamed from files) |
| 1.4.0 | 2026-12-03 | Mike Fullerton | LiveSite noPage slot (also for a root naming no element); the unfed slot waits for logs and files; siteDocumentOf and siteReadsData exported; the planned empty-part vectors built |
| 1.3.2 | 2026-12-03 | Mike Fullerton | No requirement changed: safety.ts's header comment now names origin/main as the adhbackend ref the link and markdown rules were synced from. Recorded and re-confirmed. |
| 1.3.1 | 2026-12-03 | Mike Fullerton | Phase 3: vectors 074-076 and 078's site half point at their tests |
| 1.3.0 | 2026-12-03 | Mike Fullerton | adh-sites-ui redesign: an empty part draws the host's renderEmptyPart or nothing, never 'waiting for data'; title and subtitle with no text draw the site's title and description; LiveSite unfed slot |
| 1.2.0 | 2026-12-01 | Mike Fullerton | Phase 10: LiveSite's gone slot, a host's node drawn in place of the default not-available note (live-gone-slot, vector 072) |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Follows the review fixes: 'use client' kept in dist, error boundary resets on propsResetKey, count-led keys for ids and accordion panels, SiteElementBoundary as the class exception, safety.ts stamped with its last-changing commit. |
