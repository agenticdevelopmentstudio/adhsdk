The names below (`setting`, `settings`, `value`, `default value`,
`choices`, `settings visible`, `theme`, `themes`, `built in`, `imported`,
`current theme`) are the AppleScript dictionary vocabulary this surface
implements, its external interface.

- **catalog-from-panels**: the `setting` elements MUST be the settings the app's scriptable settings panels read when built, learned by building each once with the settings store's read observer, so a setting a panel shows needs no registration of its own.
- **panel-names-unread-settings**: a panel that shows a setting without reading it from the store while the catalog builds it (one read in `init` before its view loads, one read through the cached `UserSetting` mirror, or a provider picker whose shared model setting is read only once a configured provider is selected) MUST record that setting itself while the catalog captures, so every setting a panel shows is a `setting` element.
- **plain-values**: a setting whose value is a boolean, number, text or a list of those MUST read as that, and an enum as its raw value with its raw values as `choices`.
- **json-values**: a setting whose value is not plain (a record, or a list holding a record or a list) MUST read as its whole JSON text and MUST be set from JSON text, rather than being left out of the catalog.
- **write-through-store**: setting `value` MUST write through the shared settings store, so every observer, the panel's row included, sees it as it sees the panel's own change; a value of the wrong type MUST fail naming the setting and, for an enum, the values it takes.
- **privacy-refused-by-name**: an `isSecure` setting and every setting the privacy policy names or whose key has a privacy prefix MUST NOT be among `every setting`, and reading or setting one by name MUST fail with `NSOperationNotSupportedForKeyScriptError` naming it; a privacy panel MUST never be built for the catalog.
- **settings-visible**: `settings visible` MUST show the settings window quietly when set true and close it when set false.
- **themes**: the `theme` elements MUST be the built-in, imported and custom themes the Theme panel lists, by id, findable by name.
- **theme-make-duplicate**: `make new theme` MUST add a custom theme copied from the current one, named as given; `duplicate` MUST make an editable copy of any theme.
- **theme-locks**: renaming a built-in or imported theme or deleting a built-in theme MUST fail; a custom theme MUST be renamable and deletable.
- **current-theme**: `current theme` MUST read as the theme in use and MUST accept a theme object (a bare name is coerced by AppleScript to the property's type first and refused there).
- **test-home-defaults**: under `APP_TEST_HOME` the settings MUST be kept in a defaults domain of the test home's own, so a script never writes the owner's settings.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
