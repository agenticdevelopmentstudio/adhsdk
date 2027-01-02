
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

