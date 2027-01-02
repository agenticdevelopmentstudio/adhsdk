
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| search-command-build-001 | any-directory, one-object, checked-before-placed | a build, started outside the checkout | exit 0; `ok` true; `<out>/semantic-search` exists |
| search-command-build-002 | verify-checks, relocatable | `--verify` on that directory, and on a `cp -R` copy elsewhere | exit 0 for both |
| search-command-build-003 | verify-names-missing | `--verify` on a copy with one framework removed | exit 1; the reason names the framework |
| search-command-build-013 | verify-checks, verify-names-missing | `--verify` on a copy with a needed bundle removed; on one with a bundle nothing opens | exit 1; the reason names the bundle |
| search-command-build-014 | needed-bundles, gathers-bundles | code that holds either string; only other text with the name in it; a needed bundle the build did not make | gathered; not gathered; exit 1, the bundle named, `--out` as it was |
| search-command-build-004 | failure-leaves-out, build-failure-reason | `xcodebuild build` exits 65, over an earlier gathered directory | exit 1; `ok` false; the reason holds the printed error; the directory as it was |
| search-command-build-005 | missing-named | no `xcodebuild`; one that says no Xcode is selected; no shared package folder | exit 1; the reason names Xcode, Xcode, the folder; no build is started |
| search-command-build-006 | xcodebuild-flags | the arguments and environment of the build | the folder given, both flags, `DISABLE_SWIFTLINT=1` |
| search-command-build-007 | replaces-whole | a second build that loads one framework fewer | that framework is gone from `--out` |
| search-command-build-008 | gathers-loaded, gathers-bundles | products with a framework nothing loads and a bundle nothing opens | neither is gathered |
| search-command-build-009 | refuses-other-directory | `--out` with someone's file in it | exit 1; no build; the file is there |
| search-command-build-010 | verify-checks | an extra framework; another version; a `status` that fails; no directory | exit 1, each named in the reason |
| search-command-build-011 | earlier-never-lost | a build interrupted before the earlier directory is moved aside, and between that and the new one taking its place | the earlier directory at `--out`, and no folder left beside it |
| search-command-build-012 | earlier-never-lost | interrupted again as the earlier directory is put back | the earlier directory whole in a hidden folder beside `--out` |

