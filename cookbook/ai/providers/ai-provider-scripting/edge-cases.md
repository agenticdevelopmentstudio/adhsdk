
- A provider whose plugin is no longer installed is still listed; its model reads empty, its fields are the plugin's shared list or none, and setting its model is refused naming the missing plugin.
- A name another provider already has gets " 2", " 3", … as Settings does.
- Under a test home (`APP_TEST_HOME`) the providers are the scratch home's own file, so a rehearsal that makes, edits or deletes providers leaves the real ones alone; the retired per-plugin settings are not migrated there, and the default provider is seeded once into the file.
- A scratch home's provider file that does not decode is moved aside (`AIProviders.json.unreadable-<stamp>`) and the providers start empty.
