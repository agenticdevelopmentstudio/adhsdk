
- A provider whose plugin is no longer installed is still listed; its model reads empty, its fields are the plugin's shared list or none, and setting its model is refused naming the missing plugin.
- A name another provider already has gets " 2", " 3", … as Settings does.
- Provider configuration lives in the app's preferences and the Keychain, which a test home (`APP_TEST_HOME`) does not move: a rehearsal that makes or deletes providers changes the real ones.
