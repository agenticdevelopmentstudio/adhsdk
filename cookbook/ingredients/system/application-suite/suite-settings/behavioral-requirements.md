
**Declaring**

- **scope-by-key-set**: A key MUST be shared when the suite's shared key set contains it (by name or prefix) and per-app otherwise.
- **suite-key-set**: The suite's shared key set MUST be the toolkit's shared set plus every setting a Shared card shows: the appearance mode (`appearance_mode`), the text size (`text_size`), rounded corners (`prefer_rounded_corners`), the ten spacing values (`pane_spacing_*`, `pane_content_spacing_*`), the selected AI provider configuration (`aiplugin.selectedConfigurationId`), the three secrets lock settings (`secrets.lock.*`), the bindings of shared key commands (`shared_key_command_bindings`) and the hub account's session (`adh.api.token`, `adh.api.token.kind`, `adh.api.refresh`, secure).

**Storing**

- **shared-store**: A shared non-secure setting MUST be stored in the suite's shared preferences, so a value written by one app of the suite is read with the same value by another; a shared setting nobody wrote reads its default; overwriting and removing are seen the same way.
- **per-app-store**: A per-app non-secure setting MUST be stored in a preferences file inside the app's own folder of the data area, so another app of the suite does not see it, and the same key keeps each app's own value.
- **secure-shared-keychain**: A secure shared setting MUST be stored in the Keychain with the shared access group `com.agenticdevelopmentstudio.shared` (team-prefixed as the binary is entitled), under the suite's id as service, so another app of the suite reads it.
- **secure-never-plain**: A secure setting's value MUST NOT be written to the shared preferences or to any app's folder.
- **secure-per-app**: A secure per-app setting MUST go to the app's own secure provider.

**Seeing another process's change**

- **change-stamp**: Every shared write or removal MUST also write a new value to the change stamp, a dot-free key in the shared preferences.
- **observe-stamp**: Each app MUST observe the change stamp by key-value observing of the shared preferences, and on a change re-read the shared keys and publish each key whose value differs from its last snapshot; an unchanged key MUST NOT be published.
- **cross-process-latency**: A shared setting changed in one running process MUST be readable with its new value in another running process of the suite within 2 seconds, with no relaunch.

**Scratch homes**

- **test-home-preferences**: Under `APP_TEST_HOME` the shared preferences MUST be the scratch data area's preferences file, never the real group suite: a value written under a scratch home is absent from the real suite, and a value in the real suite is not read.
- **test-home-secure**: Under `APP_TEST_HOME` secure shared settings MUST NOT reach the real Keychain group; they are kept in memory for the process.
- **test-home-side-stores**: Under `APP_TEST_HOME`, installing the suite's settings MUST also move the flags kept outside them (the permission records, among them the keychain grants and the walkthrough flag, and the custom file-type list) to memory, so a scratch home's run writes nothing to the user's `UserDefaults.standard`.
