
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.5.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.5.1 | 2027-01-01 | Mike Fullerton | A download is taken once, so WebKit asking where to save it no longer undoes going back to the held page; a front tab's pane address goes when its own address is the download; a tab that shows its page stays not navigated |
| 1.5.0 | 2026-12-31 | Mike Fullerton | A tab whose page never loaded goes back to it when a load becomes a download, so the next page is refused after a relaunch |
| 1.4.0 | 2026-12-31 | Mike Fullerton | A tab stored on an address other than its page's counts as navigated whatever it was told to load, so a link followed while the page loads again is refused after a relaunch |
| 1.3.0 | 2026-12-31 | Mike Fullerton | Rebuilding part way through a redirect of the tab's page is refused again: carrying it over could let a page close a tab that had been through two |
| 1.2.0 | 2026-12-31 | Mike Fullerton | A load that ends without committing is forgotten at once, and a redirect of the tab's page survives a rebuild: three cases that wrongly refused a one-page tab |
| 1.1.0 | 2026-12-31 | Mike Fullerton | A page the tab held but its engine never showed counts: another page loaded in a restored or rebuilt tab makes it navigated |
| 1.0.0 | 2026-12-31 | Mike Fullerton | First version: the page-close rule as the code has it, with a tab's history stored so the rule outlives a relaunch |
