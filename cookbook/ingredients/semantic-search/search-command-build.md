---
title: "Search Command Build"
type: ingredient
language: en
license: MIT
summary: "The semantic-search executable and build.py, the script that builds it in Release from an adhsdk checkout and gathers it, with the frameworks and resource bundles it loads, into a directory the caller names that runs from wherever it is copied."
platforms:
  - swift
  - python
  - macos
tags:
  - semantic-search
  - build
  - xcode
  - command-line
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
id: d8070c18-dcba-42e9-a724-3723b1952499
version: 2.0.0
status: draft
created: 2027-01-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2027 Mike Fullerton
---

# Search Command Build

The executable around the search command's library, and the script a consumer runs to build it and gather it into one directory that can be copied.

## Overview

`packages/apple/SemanticSearchCommand/` holds the Xcode project with the one `semantic-search` tool target, its `VERSION` file, `build.py`, and a `README.md` for those who build and run the command. The tool is a few lines that connect the process to the library; everything the command does is the recipe `cookbook/ingredients/semantic-search/search-command`.

```
python3 packages/apple/SemanticSearchCommand/build.py --out DIR --derived-data DIR
python3 packages/apple/SemanticSearchCommand/build.py --verify DIR
```

The first form builds the command and gathers it into `--out`. The second checks a gathered directory, the one a build wrote or a copy of it. Where the directory goes, and when to build, is the caller's.

## Behavioral Requirements

**Executable**

- **thin-executable**: The executable MUST pass its arguments, stdin's lines, the program name `semantic-search` and its version to the library's entry function, write the lines it is handed to stdout and stderr, and exit with the status the function returns. It MUST NOT read or write JSON itself.
- **real-model**: The executable MUST make its embedder by loading the model bundle in the directory it is given.
- **version-from-file**: The executable's version MUST be the one in `packages/apple/SemanticSearchCommand/VERSION` when it was built.

**What a machine needs**

- **needs-xcode**: Xcode, selected, so that `xcodebuild -version` runs.
- **needs-shared-packages**: the folder `~/Library/Developer/SharedPackages` with the packages the SDK's project names.
- **missing-named**: When `xcodebuild -version` cannot be run or fails, or the folder is not there, a build MUST fail before it starts `xcodebuild build`, with a reason that names the one that is missing.

**Building**

- **any-directory**: `build.py` MUST find the checkout from its own location, whatever the working directory.
- **xcodebuild-flags**: It MUST start `xcodebuild` for the Release configuration with `-derivedDataPath` set to the `--derived-data` folder, `-skipPackagePluginValidation`, `-skipMacroValidation` and `DISABLE_SWIFTLINT=1` in the environment, and MUST NOT use another build tool around it.
- **this-machine**: The build is for the architecture of the machine it runs on.
- **build-log**: What `xcodebuild build` prints MUST go to `semantic-search-build.log` in the `--derived-data` folder, never to stdout.

**Gathered directory**

| Path | What it is |
|---|---|
| `semantic-search` | The executable. |
| `Frameworks/<name>.framework` | Each framework the executable loads, or a gathered framework loads, from the build. |
| `<name>.bundle` | Each resource bundle that gathered code opens (needed-bundles). |

- **gathers-loaded**: It MUST gather the frameworks found by following, from the executable, the libraries each file loads through `@rpath`, `@loader_path` or `@executable_path`, and no other framework.
- **needed-bundles**: A resource bundle is needed when the executable or a gathered framework's binary holds, as one whole string, `<name>.bundle` or `unable to find bundle named <name>`, with `<name>` made of letters, digits, `_`, `.`, `+` and `-`. They are the two strings with a bundle's name in the accessor Xcode writes for a Swift package's resources.
- **gathers-bundles**: It MUST gather each needed bundle that is in the build's products folder, and no other bundle. One that is not there makes the check before placing fail (verify-checks).
- **relocatable**: The directory MUST run from any place it is copied to with its links kept (`cp -R`).
- **checked-before-placed**: The new directory MUST pass every check of `--verify` before it is put at `--out`.
- **replaces-whole**: A build that succeeds MUST replace an earlier gathered directory whole, so nothing of the earlier one stays.
- **failure-leaves-out**: When the build, the gathering or a check fails, `--out` MUST be as it was.
- **earlier-never-lost**: The earlier directory MUST NOT be deleted while nothing is at `--out`. A build interrupted once (Ctrl-C) before the new directory is there MUST leave the earlier one at `--out`.
- **refuses-other-directory**: An `--out` that exists and is neither empty nor a gathered directory (a file, or a directory with anything in it the table does not list or with no `semantic-search`) MUST be refused before anything is built.

**Verify**

- **verify-checks**: `--verify DIR` MUST check that:
  1. `DIR` holds `semantic-search`;
  2. each library the executable or a gathered framework loads through `@rpath`, `@loader_path` or `@executable_path` is found inside `DIR`, where the loader would look first;
  3. each framework in `DIR` is loaded by the executable or by another framework in `DIR`;
  4. each needed bundle (needed-bundles) is in `DIR`, and no other bundle is;
  5. `semantic-search --version` prints `semantic-search` and the version in the checkout's `VERSION`;
  6. `semantic-search status` exits 0 on a new database in a temporary directory.
- **verify-runs-when-whole**: Checks 5 and 6 run the command, and are made only when the first four find nothing wrong.
- **verify-names-missing**: The reason MUST name each library that is missing and the file that loads it, and each bundle that is missing and a file that opens it.
- **verify-leaves-directory**: `--verify` MUST NOT change `DIR`.

**What it prints**

- **one-object**: Both forms MUST print one JSON object on stdout and nothing else there. On success: `ok` true, `binary` (the path of `semantic-search`), `version` and `frameworks` (the gathered frameworks' names). On failure: `ok` false and `reason`.
- **exit-status**: The exit status MUST be 0 when `ok` is true and 1 when it is false. Options that do not make one of the two forms are refused with a usage message on stderr, exit 2 and no object.
- **build-failure-reason**: When `xcodebuild build` fails, the reason MUST give its exit status, the first errors it printed, when it printed any, and the log's path.

## Appearance

Not applicable: nothing here has a rendered surface.

## States

A directory at `--out` is either one that passed the checks or whatever was there before, but for the moment the two change places (Edge Cases).

## Accessibility

Not applicable: nothing here has a rendered surface.

## Conformance Test Vectors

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

## Edge Cases

- **Two builds into one `--out`**: each gathers in a folder of its own beside `--out`, and the last to put its directory in place is what stays. Two that do so at the same moment can make one of them fail.
- **A build stopped while it puts the directory in place**: the earlier directory is moved aside first, so for that moment `--out` is not there. Ctrl-C puts it back, and the script then ends with no object printed. A process killed in that moment, or interrupted again as it puts the directory back, leaves it as `earlier` in a hidden folder beside `--out`.
- **A SwiftLint error in the SDK's code**: the SDK project runs SwiftLint in a build phase of its own, which does not read `DISABLE_SWIFTLINT`, so on a machine that has `swiftlint` such an error fails the build.
- **A `VERSION` changed after the build**: check 5 fails until the command is built again.
- **A bundle found some other way**: neither the gathering nor `--verify` notices a bundle that code opens while it holds neither string of needed-bundles, nor a file missing from inside a bundle.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `--out` | directory | none; required to build | Where the gathered directory goes. Its parent is created when missing. |
| `--derived-data` | directory | none; required to build | Xcode's DerivedData folder for the build. |
| `--verify` | directory | none | Check this gathered directory instead of building. Given alone. |

## Deep Linking

Not applicable: a script, with no URL scheme or route.

## Localization

Not applicable: reasons are messages for a developer, in English.

## Accessibility Options

Not applicable: nothing here has a rendered surface.

## Feature Flags

Not applicable: no flag gates any of this.

## Analytics

Not applicable: nothing here emits an analytics event.

## Privacy

- **Data collected**: None.
- **Storage**: The gathered directory and the DerivedData folder, where the caller says.
- **Transmission**: None by the script.
- **Retention**: The temporary database of a check is deleted with its directory.

## Logging

The build's log is build-log's file. The script keeps no other.

## Platform Notes

- **Xcode**: the project is separate from the SDK's, which holds only frameworks and test bundles and is referenced by other repos. A build rule turns `VERSION` into the Swift source that holds the version, so a change to the file rebuilds it. The executable's run path is `@executable_path/Frameworks`.
- **Python**: `build.py` uses the standard library and the checkout's `tools/apple/embed_transitive_frameworks.py`, which reads what a binary loads. It starts `xcodebuild` and the built command through one function and reads what a binary loads through another; a test replaces both.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/SemanticSearchCommand/` | confirmed (2.0.0) |

## Design Decisions

- **Gather what is loaded, not every product.** A products folder also holds whatever else was built into the same DerivedData folder.
- **The caller names both folders.** Each consumer has its own place for an installed tool and its own rule for DerivedData folders.
- **One architecture.** The command is built on the machine that will run it, and a second architecture doubles the build.
- **Check, then place.** A consumer's install can replace a working command only with one that has run.

## Compliance

Not assessed yet: the recipe is a draft.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2027-01-01 | Mike Fullerton | Says when a resource bundle is needed, and that --verify checks for it |
| 1.0.2 | 2027-01-01 | Mike Fullerton | Names the README in the command's folder |
| 1.0.1 | 2027-01-01 | Mike Fullerton | Names the lint phase the build cannot turn off, and the moment --out is not there |
| 1.0.0 | 2027-01-01 | Mike Fullerton | Initial creation |
