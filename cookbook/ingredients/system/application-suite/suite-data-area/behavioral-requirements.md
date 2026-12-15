
- **area-is-group-container**: The data area MUST be `<home>/Library/Group Containers/<group id>/` for the definition's App Group id.
- **area-real-home**: With `APP_TEST_HOME` unset or empty, `<home>` MUST be the signed-in user's real home directory (not a sandbox container's home).
- **area-test-home**: With `APP_TEST_HOME=H` (non-empty), `<home>` MUST be `H`.
- **area-sandbox-independent**: The resolved data area MUST be the same for a definition marked sandboxed and one marked unsandboxed with the same group id.
- **app-folder**: An app named `X` MUST have the folder `<data area>/X/`, its name made path-safe the way the app support folder's is.
- **app-database**: An app named `X` MUST open `<data area>/X/X.db`, creating the folder when absent and opening the existing file when present.
- **apps-share-area**: Two apps of one suite MUST resolve the identical data area and different folders and database files.
- **bundle-names-group**: A bundle whose Info.plist names the suite's App Group (`ApplicationSuiteAppGroupIdentifier`) MUST keep every folder of its own, its stores, caches and installed content among them, in `<data area>/<its name>/`, and MUST NOT create a folder in `Application Support`; a bundle that names no group keeps `Application Support/<its name>/`. One rule answers both the stores' location and the installed-content location.
