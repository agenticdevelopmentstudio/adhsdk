
- **shown-while-developer-mode**: The menu MUST be in the menu bar exactly
  while `browser.web_inspector_enabled` is true, and MUST be absent while it
  is false; a fresh store (default false) MUST show no Developer menu.
- **live-presence**: Once installed, the menu MUST follow every change to
  `browser.web_inspector_enabled`, adding or removing itself without a
  relaunch, and MUST never put a second copy in the bar however often the
  setting is toggled.
- **placement-before-window**: While shown, the menu MUST sit directly before
  the Window menu, found as the item holding the app's windows menu, else the
  item identified `menu.window`, else the item titled Window. With no Window
  menu it MUST sit directly before the menu whose submenu is titled Help, else
  at the end of the bar. Every other menu MUST keep its order. When the menu
  is already in the bar but no longer directly before Window, it MUST be
  moved back there.
- **item-layout**: The menu MUST hold, in this order, eight groups separated
  by a separator: (Open Page With ▸, User Agent ▸); (this Mac's name ▸,
  Inspect Apps and Devices); (Service Workers ▸, Web Extension Background
  Content ▸); (Enter Responsive Design Mode); (Connect Web Inspector, Show
  JavaScript Console, Show Page Source, Show Page Resources); (Start Timeline
  Recording, Start Element Selection); (Empty Caches); (Developer Settings…,
  Feature Flags…). Items marked ▸ MUST have a submenu.
- **this-mac-title**: The third item MUST be titled with the computer's
  localized name, or "This Mac" when the system gives none or an empty one.
- **no-technology-preview**: The menu MUST NOT hold a Get Safari Technology
  Preview item.
- **safari-shortcuts**: Items MUST carry exactly these key equivalents: Enter
  Responsive Design Mode ⌃⌘R, Connect Web Inspector ⌥⇧⌘I, Show JavaScript
  Console ⌥⌘C, Show Page Source ⌥⌘U, Show Page Resources ⌥⌘A, Start Timeline
  Recording ⌥⇧⌘T, Start Element Selection ⇧⌘C, Empty Caches ⌥⌘E. Every other
  item MUST have no key equivalent. A shortcut MUST NOT be shared with one of
  the browser's File, View or Window menu items.
- **identifiers**: The menu's top-level item MUST be identified
  `menu.developer`, and every item `menu.developer.<slug>`, unique within the
  menu; the item titled with this Mac's name MUST be `menu.developer.this-mac`
  whatever the name. User Agent's items MUST be
  `menu.developer.user-agent.app`, `.safari` and `.custom`, and each Open Page
  With item `menu.developer.open-page-with.<slug of the app's name>`.
- **deferred-items-disabled**: This Mac's name, Inspect Apps and Devices,
  Service Workers, Web Extension Background Content, Enter Responsive Design
  Mode, Show Page Resources, Start Timeline Recording, Start Element Selection
  and Feature Flags… MUST always be disabled and MUST have no action; their
  submenus MUST be empty.
- **no-auto-enable**: The menu MUST set every item's enabled state itself,
  never through the platform's automatic enabling, and MUST refresh it when
  the menu is about to open and after every event the app handles while the
  menu is in the bar, so the state accessibility reads is current even for a
  menu nobody has opened. A refresh MUST change only the items whose state
  differs, and MUST NOT run again from inside itself.
- **front-tab**: Page items MUST act on the front tab: the key window's
  browser pane, else, when no window is key (quiet presentation), the pane of
  the front-most browser window, else the first open browser window's. Only a
  WebKit engine's web view counts; a pane with another engine has no web view
  for the menu.
- **page-url**: A front tab's address MUST count as a page unless its scheme
  is `about` (an empty tab).
- **open-page-with**: Open Page With's submenu MUST list the installed web
  browsers, found without the front tab's address: an app is a web browser
  when the system says it opens the probe address `https://example.com/`,
  the system also says it opens HTML documents, and its Info.plist declares
  the `https` scheme (in any case) in a `CFBundleURLTypes` entry whose
  `LSHandlerRank` is absent, `Default` or `Owner` (an app that takes `https`
  links only as `Alternate` or `None`, as a terminal does, is not one). The
  list MUST leave this app out (by bundle identifier and by bundle
  location), name each bundle identifier once (the first, the system's
  preference), and be sorted by display name without `.app`, each item with
  the app's 16×16 icon. So a page-source tab, whose address is a local text
  file, lists the same browsers as a web page. Choosing one MUST open the
  front page's address in that app, bringing it forward except under quiet
  presentation. The item MUST be enabled only while the front tab shows a
  page and the list is not empty.
- **open-page-with-when-asked**: The browsers MUST be asked of the system
  when the menu is put in the menu bar (so the item's state is current
  before anyone opens it) and again each time the Developer menu opens
  (`menuWillOpen`, so an app installed or removed since is seen), whether or
  not a page is in front, and never on
  the refresh that follows every event nor when AppKit only searches the
  menu for a key equivalent; the submenu is rebuilt then, while it is still
  closed. Otherwise its items MUST be rebuilt only when whether the front
  tab shows a page changes; with no page in front the submenu MUST be
  empty.
- **user-agent**: User Agent's submenu MUST list "Safari" (the default), the
  app's name (from the app's user agent token) and "Custom…", always enabled, with a
  checkmark on the choice in use in the tab in front: the front pane's
  settings when there is one (a pane can hold its own), else the global
  settings (with no choice stored in any layer, non-empty custom text in the
  global store reads as Custom; a pane's own custom text is not consulted,
  as browser-settings' `user-agent-choice` says). Choosing one MUST write it to the global
  `browser.user_agent_choice` and, when the front pane holds a user agent
  choice of its own, to that pane's
  choice too, so it takes effect in the tab in front, and move the checkmark
  at once; choosing
  Custom… MUST also open the settings window at the panel holding the user
  agent picker. The User Agent item MUST always be enabled.
- **web-inspector-items**: Connect Web Inspector MUST ask the front tab's
  inspector to `show`, and Show JavaScript Console to `showConsole`. Each MUST
  be enabled only while the front tab's web view answers the inspector
  selector with an object that answers the action's selector and its
  preferences answer `_setDeveloperExtrasEnabled:`, checked at run time; when
  any check fails the item MUST be disabled and nothing MUST be sent. Before
  sending, it MUST turn the web view's developer extras on, without which the
  inspector does not connect.
- **developer-extras-off-with-mode**: When Developer Mode
  (`browser.web_inspector_enabled`) goes off, every Safari pane's web view
  MUST stop being inspectable and MUST have its developer extras turned off
  again (when its preferences answer the setter), so the inspector and
  Inspect Element go with the menu; this is done where the engine applies
  live settings, not by the menu.
- **inspector-selector**: The inspector object MUST be asked for with the
  selector `_inspector`; a Debug build MUST use the non-empty value of
  `ADH_DEVELOPER_INSPECTOR_SELECTOR` instead when it is set, and a Release
  build MUST ignore it.
- **show-page-source**: Show Page Source MUST be enabled only while the front
  tab shows a page. It MUST take the page's web archive, decode the main
  resource's bytes (the document as served, not the current DOM) in the
  encoding the archive records, else UTF-8, else Latin-1, write them with a
  UTF-8 byte order mark to `<temporary folder>/Page Source/<new UUID>/<host>
  Source.txt` (the host's characters other than letters, digits, `.` and `-`
  replaced by `_`; "page" when there is no host), and open that file in a new
  tab of the front pane. It MUST refuse a main resource whose recorded MIME
  type is not text (an image, a PDF, a download): any `text/` type, a type
  ending `+xml` or `+json`, `application/xml`, `application/json`,
  `application/javascript`, `application/ecmascript` and
  `application/x-javascript` are text (parameters such as `; charset=` are
  ignored, case is ignored), and a missing or empty type is taken as text.
  A refused page MUST be logged as a page source failure naming the type,
  and MUST open nothing and write no file.
- **empty-caches**: Empty Caches MUST always be enabled. It MUST remove the
  disk and memory caches of the default website data store, and of the front
  tab's store when that is a different store, and MUST leave cookies, local
  storage and every other kind of website data.
- **developer-settings**: Developer Settings… MUST always be enabled and MUST
  open the settings window at the Developer panel.
- **host-opens-settings**: The menu MUST open the settings window only through
  the host's callback, naming a destination (Developer, or the user agent
  picker's panel); it MUST NOT own the settings window.

