
- **The page commands are the agent's tools.** `navigate`, `click element`,
  `type text` and `evaluate JavaScript` call the same `BrowserToolSet` an
  agent does, so a script gets the same element matching, the same reports and
  the same Settings switches, and nothing new reaches into a page.
- **Private is given at make.** A window's private browsing is its data
  store, fixed when it opens, so `private` is a make-only property.
- **Extensions are the global profile's.** A project window's extensions are
  its own library, but the scripting surface answers the shared one, which
  ADBrowser and every non-project browser window use.
