
The data area is where every app of a suite keeps its own data: the App Group container of the suite's group id, `<home>/Library/Group Containers/<group id>/`. Each app has its own folder in it named after the app, holding its one SQLite file named after the app (`<data area>/X/X.db`), and its own per-app settings. The shared preferences live in the same container, so a sandboxed suite and an unsandboxed one keep their data in the same place.

Under a scratch home (`APP_TEST_HOME=H`) the data area is `H/Library/Group Containers/<group id>/`, and nothing under the real home is touched.
