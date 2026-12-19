
**Both types**

- **opens-suite-settings**: At launch the type MUST open the app's suite settings from the definition and the app's name and install them into the settings store, so a shared setting written by another app of the suite reaches it.
- **unknown-name-fails**: A name the definition does not hold MUST fail at launch with the definition's error, before anything is shown.
- **own-database**: The type MUST open the app's own database in the data area (`<area>/<App>/<App>.db`), distinct from every other app's.
- **definition-available**: The type MUST hand the app the definition and its own member (name and bundle id).
- **standard-main-menu**: The type MUST install the toolkit's standard main menu with the app's name, About, `Settings…` (⌘,) and Quit.
- **settings-window**: The type MUST give the app a settings window, opened by Settings…, built from the suite settings layout (`system/application-suite/suite-settings-layout`): System and Appearance with the listed panels, General first, then the app's own panels; Settings… is the suite's shared key command in every app.

**The helper type**

- **helper-regular**: A helper MUST run with the regular activation policy (a Dock app).
- **helper-no-status-item**: A helper MUST create no status item, and its General panel MUST hold no Dock switch, menu bar switch or icon chooser.

**The host type**

- **host-applications-menu**: The host MUST add the Applications menu (suite-applications-menu) to its main menu.
- **host-global-menu**: The host MUST take an optional global menu declaration and, declared, add the status item and the General group (suite-global-menu).
- **host-launcher**: The host MUST hand the app its helper launcher.
- **host-scripting-updates**: The host MUST answer the update scripting terms (`installs updates automatically`, `can check for updates`, `check for updates`) from the `AppUpdatesFeature` the app gives it; with none, the two properties MUST read false and the command MUST return a script error at once.
- **host-quits-helpers-before-update**: A host wired to an updater MUST quit every helper running from its bundle (by pid, through the launcher's quit of all helpers) before the updater installs an update, and a relaunching install MUST wait for that quit; a helper that is not running MUST NOT be asked, and a helper still running when the wait ends MUST be reported, the install then going on.
- **listed-panels-recipe**: The app types MUST build their listed panels other than General through the suite's one listed-panel recipe (`ApplicationSuiteListedPanels`), the same one an app joining through a membership uses.
