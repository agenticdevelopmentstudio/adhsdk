
A suite's helpers are `.app` bundles inside the host: `<Host>.app/Contents/Helpers/<Name>.app`. The host finds them from the suite definition's helper names and launches each one by the URL of that embedded copy, so another copy with the same bundle id elsewhere on disk (a build folder, `/Applications`) is never the one started. A helper is its own app: its own process, a regular activation policy, its own Dock icon and Cmd-Tab entry. It also runs when launched directly with the host not running.

Running instances are matched by bundle URL (the process's `bundleURL` equal to the embedded copy's), never by name, so an unrelated process with the same name is never touched.
