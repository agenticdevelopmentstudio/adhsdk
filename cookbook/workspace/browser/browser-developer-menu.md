---
id: 204910ca-0770-44c8-8778-c138d429782c
title: "Browser Developer Menu"
type: ingredient
version: 1.2.0
status: review
language: en
created: 2026-12-14
modified: 2026-12-14
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A browser app's Developer menu, modelled on Safari's Develop menu: in the menu bar directly before Window exactly while Developer Mode is on, Safari's items, order and shortcuts, with Open Page With, User Agent, the two Web Inspector items, Show Page Source, Empty Caches and Developer Settings… working and the rest shown disabled."
platforms:
  - swift
  - macos
tags:
  - browser
  - developer
  - menu
  - web-inspector
  - safari
depends-on: []
related:
  - 5a246e6c-2125-4427-a8ab-2f43f2fecba5
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Developer/BrowserDeveloperMenu.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Developer/BrowserPageSource.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Developer/BrowserWebInspector.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/WebKitBrowserEngine.swift (adhsdk)
approved-by: ""
approved-date: ""
---

# Browser Developer Menu

## Overview

A browser app's **Developer** menu, modelled on Safari's Develop menu. It sits
in the menu bar directly before Window exactly while Developer Mode is on
(`browser.web_inspector_enabled`, the Developer Mode checkbox of
[adhsdk.ingredient.workspace.browser.browser-settings](cookbook:5a246e6c-2125-4427-a8ab-2f43f2fecba5)),
and is added and removed live as that setting changes, without a relaunch.

It holds Safari's items, in Safari's order and groups, with Safari's
shortcuts. The items the toolkit can honour act on the front tab and work:
Open Page With, User Agent, Connect Web Inspector, Show JavaScript Console,
Show Page Source, Empty Caches and Developer Settings…. The rest (this Mac's
name, Inspect Apps and Devices, Service Workers, Web Extension Background
Content, Enter Responsive Design Mode, Show Page Resources, Start Timeline
Recording, Start Element Selection, Feature Flags…) are shown disabled, so the
menu reads as Safari's while promising nothing it cannot deliver. Get Safari
Technology Preview is left out: it has no meaning outside Safari.

The menu belongs to an app that is a browser, which installs it over its own
menu bar (`install(in:)`); it is never part of the browser windows feature, so
an app whose browser windows are one feature among others gets no Developer
menu. Three pieces make it up: the menu itself (`BrowserDeveloperMenu`), the
route to WebKit's Web Inspector (`BrowserWebInspector`), and the page source
reader (`BrowserPageSource`).

## Behavioral Requirements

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

## Appearance

- **Corner radius**: Not applicable: a native menu bar menu drawn by the system.
- **Padding**: Not applicable: the system's menu item metrics.
- **Font**: Not applicable: the system menu font.
- **Background**: Not applicable: the system menu material.
- **Foreground/Text**: Menu title "Developer"; item titles exactly as listed in
  `item-layout`, with "…" (U+2026) in "Developer Settings…", "Feature Flags…"
  and "Custom…". Disabled items show the system's disabled text.
- **Border**: Not applicable: no border of the menu's own.
- **Shadow**: Not applicable: the system menu shadow.
- **Min/Max size**: Open Page With items carry the app's icon at 16×16 points;
  nothing else sets a size.

## States

| State | Appearance change |
|-------|------------------|
| Developer Mode off | No Developer menu in the bar. |
| Developer Mode on | The Developer menu sits directly before Window. |
| No front tab | Open Page With, Connect Web Inspector, Show JavaScript Console and Show Page Source are disabled; User Agent, Empty Caches and Developer Settings… stay enabled. |
| Front tab empty (`about:`) | Open Page With and Show Page Source are disabled; the inspector items follow the inspector check. |
| Front tab shows a page | Open Page With is enabled when another web browser is installed; Show Page Source is enabled. |
| Inspector not answering | Connect Web Inspector and Show JavaScript Console are disabled. |
| User agent choice | The chosen item in User Agent's submenu carries a checkmark; the others none. |
| Deferred items | Always disabled, whatever the front tab. |
| Pressed / Focused | Not applicable: the system's menu highlight. |
| Loading | Not applicable: Show Page Source and Empty Caches complete in the background and change no item while they run. |

## Accessibility

- **Role/trait**: Native menu bar item, menu and menu items, with the system's
  roles; submenus are the system's submenu items.
- **Label requirements**: Each item's title is its accessibility label; every
  item also carries a stable identifier (`identifiers`).
- **Announce state changes**: The enabled state and checkmark are set on the
  items themselves before the menu opens and after each event, so assistive
  technology reads the current state (`no-auto-enable`).
- **Keyboard navigation**: The menu is reachable from the menu bar by keyboard
  like any menu, and the eight working and deferred shortcuts of
  `safari-shortcuts` are the items' key equivalents.
- **Minimum tap target**: Not applicable: pointer and keyboard driven desktop
  menu items of system size.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| browser-developer-menu-001 | shown-while-developer-mode, placement-before-window | Developer Mode on; install over a bar ADWeb, File, Edit, View, Browser, Window, Help (`test_4_1_modeOn_menuSitsDirectlyBeforeWindow`) | Bar reads ADWeb, File, Edit, View, Browser, Developer, Window, Help; item 5 is `menu.developer` |
| browser-developer-menu-002 | shown-while-developer-mode | Developer Mode off, or a fresh store; install (`test_4_1_modeOff_noDeveloperMenu`, `test_4_1_freshStore_defaultIsOff_noDeveloperMenu`) | No "Developer" in the bar |
| browser-developer-menu-003 | live-presence | Install with mode off; turn it on, then off (`test_4_1_turningModeOnAndOff_addsAndRemovesLive`) | Shown, at index 5; then gone, the bar back to its seven menus |
| browser-developer-menu-004 | live-presence | Toggle on, off, on, on, off, on, calling the presence update after each (`test_4_1_toggledSeveralTimes_neverADuplicate`) | Exactly one "Developer" while on, none while off |
| browser-developer-menu-005 | item-layout, this-mac-title, no-technology-preview | Build with this Mac's name "Test Mac" (`test_4_2_itemsInSafarisOrder_withSeparatorsBetweenGroups`, `test_4_2_noSafariTechnologyPreviewItem`) | Open Page With, User Agent, -, Test Mac, Inspect Apps and Devices, -, Service Workers, Web Extension Background Content, -, Enter Responsive Design Mode, -, Connect Web Inspector, Show JavaScript Console, Show Page Source, Show Page Resources, -, Start Timeline Recording, Start Element Selection, -, Empty Caches, -, Developer Settings…, Feature Flags…; no Technology Preview item |
| browser-developer-menu-006 | safari-shortcuts | Read each item's key equivalent (`test_4_2_shortcutsAreSafaris`, `test_4_2_otherItemsHaveNoShortcut`) | The eight shortcuts listed; Open Page With, User Agent, this Mac, Inspect Apps and Devices, Service Workers, Web Extension Background Content, Developer Settings…, Feature Flags… have none |
| browser-developer-menu-007 | safari-shortcuts | Compare every Developer shortcut with the browser's File, View and Window items (`test_4_2_shortcutsDoNotCollideWithBrowserMenus`) | No key and modifier pair is shared |
| browser-developer-menu-008 | identifiers | Read the identifiers (`test_4_2_everyItemIdentifiedUnderMenuDeveloper_unique`, `test_4_2_thisMacIdentifierDoesNotFollowTheName`) | Every item under `menu.developer.`, all unique; User Agent's are `.user-agent.app`, `.safari`, `.custom`; "Test Mac" is `menu.developer.this-mac` |
| browser-developer-menu-009 | open-page-with | Apps that open the URL: Safari, this app, Safari again (`test_4_3_openPageWith_listsBrowsersLeavingThisAppOut_onePerBundle`) | Only Safari.app, once |
| browser-developer-menu-010 | open-page-with | Only this app can open the URL (`test_4_3_openPageWith_noOtherBrowser_listsNone`) | Empty list |
| browser-developer-menu-011 | open-page-with, web-inspector-items, show-page-source | No front tab; refresh (`test_4_3_openPageWith_disabledWithNoFrontTab`, `test_4_3_inspectorItemsDisabled_withNoFrontTab`) | Open Page With, Connect Web Inspector, Show JavaScript Console and Show Page Source disabled |
| browser-developer-menu-012 | user-agent | Fresh store; refresh; choose the app, then Safari (`test_4_3_userAgent_checkmarksTheChoiceInUse_andChangesTheSetting`) | Checkmarks Safari; then `browser.user_agent_choice` is app, checkmark on the app; then Safari again; the settings window is not opened |
| browser-developer-menu-013 | user-agent | Store with custom text "Custom/1.0" and no stored choice (`test_4_3_userAgent_existingCustomTextShowsAsCustom`) | Checkmark on Custom… |
| browser-developer-menu-014 | user-agent, host-opens-settings | Choose Custom… (`test_4_3_userAgent_customOpensTheSettingsAtThePicker`) | Choice is custom; the host is asked for the user agent destination once |
| browser-developer-menu-015 | developer-settings | Refresh; choose Developer Settings… (`test_4_3_developerSettingsOpensTheDeveloperPanel`) | Enabled; the host is asked for the Developer destination |
| browser-developer-menu-016 | web-inspector-items | Inspector selector `_noSuchInspector` on a web view (`test_4_3_inspectorItemsDisabled_whenWebKitDoesNotAnswerTheSelector`) | No inspector object; neither action can be performed; perform returns false |
| browser-developer-menu-017 | web-inspector-items | An "inspector" that answers neither `show` nor `showConsole` (`test_4_3_inspectorItemsDisabled_whenTheInspectorDoesNotAnswerTheAction`) | Cannot perform `show`; performing `showConsole` returns false |
| browser-developer-menu-018 | inspector-selector | Environment with `ADH_DEVELOPER_INSPECTOR_SELECTOR=_x`, then empty (`test_4_3_inspectorSelector_debugOverrideFromEnvironment`) | `_x` in a Debug build; `_inspector` with no override |
| browser-developer-menu-019 | empty-caches | Refresh; read the cache types (`test_4_3_emptyCaches_alwaysEnabled`) | Enabled; removes disk and memory cache only, disjoint from cookies and local storage |
| browser-developer-menu-020 | show-page-source | A web archive whose main resource is `<html><body>héllo</body></html>` in UTF-8 (`test_4_3_pageSource_readsTheArchivesMainResourceAsText`) | That exact text |
| browser-developer-menu-021 | show-page-source | Archive bytes "nope" (`test_4_3_pageSource_unreadableArchiveThrows`) | Throws |
| browser-developer-menu-022 | show-page-source | Write `<p>x</p>` for `https://example.com/a` (`test_4_3_pageSource_writesATextFileNamedForTheHost`) | File `example.com Source.txt`, starting with EF BB BF then the UTF-8 text |
| browser-developer-menu-023 | deferred-items-disabled | Refresh; inspect the nine deferred items (`test_4_4_deferredItemsDisabled`) | Each disabled with no action |
| browser-developer-menu-024 | deferred-items-disabled | List the working items (`test_4_4_layoutKinds_matchTheDocument`) | open-page-with, user-agent, connect-web-inspector, show-javascript-console, show-page-source, empty-caches, developer-settings |
| browser-developer-menu-025 | open-page-with | Apps opening `https`: Safari, Warp, iTerm, Chrome; apps opening HTML: TextEdit, Chrome, iTerm, Xcode, Safari; iTerm's `https` URL type ranked Alternate, the others unranked (`test_4_3_openPageWith_webBrowsers_needHTTPSAndHTML_notTheTabsURL`) | Safari and Chrome, in that order; the probe address's scheme is `https` |
| browser-developer-menu-026 | open-page-with | Info.plists declaring `https` unranked, `HTTPS` Default, `https` Owner, `https` Alternate, `https` None, only `http`, and none (`test_4_3_openPageWith_claimsWebLinks_byHandlerRank`) | Claims web links for the first three only |
| browser-developer-menu-027 | show-page-source | A web archive whose main resource is PNG bytes of type `image/png` (`test_4_3_pageSource_refusesAMainResourceThatIsNotText`) | Throws not-text naming `image/png`; nothing is opened |
| browser-developer-menu-028 | show-page-source | MIME types `text/html`, `text/plain; charset=utf-8`, `application/xhtml+xml`, `application/json`, `application/javascript`, `image/svg+xml`, none; then `image/png`, `application/pdf`, `application/octet-stream`, `video/mp4` (`test_4_3_pageSource_textTypes`) | The first seven are text; the last four are not |
| browser-developer-menu-029 | developer-extras-off-with-mode | A web view with developer extras on; turn them off; then an object with no preferences (`test_4_3_developerExtras_turnedOffAgain`) | Extras read off and the call reports it was sent; for the plain object it reports nothing was sent |
## Edge Cases

- **No Window menu**: The menu goes directly before the menu whose submenu is
  titled Help, else at the end of the bar.
- **Menu moved by the host**: When the bar is rearranged and the menu is no
  longer directly before Window, the next presence update moves it back; when
  it sits in another menu, it is taken out of that menu first.
- **Install called again**: A second `install(in:)` drops the earlier
  subscriptions and follows the new bar alone.
- **Empty tab in front**: An `about:` address is not a page; Open Page With's
  list is cleared and the page items are disabled.
- **The front page changes**: Open Page With's list stays as it is: it does
  not depend on the page. Only a change between a page and no page rebuilds
  the submenu's items.
- **A browser installed or removed while running**: Seen the next time the
  Developer menu opens (or the next time Developer Mode puts it in the menu
  bar), when the
  system is asked again; not before.
- **A page-source tab in front**: Its address is a local text file, which
  every text editor opens; the list is the same web browsers a web page
  shows, because browsers are found from the `https` probe address.
- **An app that takes https links only when asked**: A terminal or chat app
  that opens `https` and HTML but declares `https` with `LSHandlerRank`
  `Alternate` or `None` is not listed; one with no `https` URL type at all is
  not listed either.
- **Show Page Source on an image or a PDF**: The archive's main resource has
  a type that is not text; Show Page Source logs `page source of <page
  address> failed: <reason>` naming the type and opens nothing, rather than a
  tab of Latin-1 garbage.
- **Developer Mode turned off after Connect Web Inspector**: The web view's
  developer extras, which Connect Web Inspector turned on, are turned off
  again with `isInspectable`, so neither the inspector nor Inspect Element
  stays.
- **Page gone before the action**: Choosing an Open Page With app or Show Page
  Source when the front tab no longer shows a page does nothing.
- **Legacy encoding**: A main resource whose recorded encoding is unknown or
  fails to decode is read as UTF-8, then as Latin-1, which decodes any bytes.
- **Two sources of one host**: Each is written to its own UUID folder, so
  neither overwrites the other.
- **page-source-failure**: NEEDS REVIEW: Not implemented in source. When the web archive cannot be made, read or decoded, or the file cannot be written, Show Page Source only logs an error and opens nothing; the person sees no message. Settling it needs a decision on whether a failure is shown (an alert, or a tab with the reason).
- **open-page-with-failure**: NEEDS REVIEW: Not implemented in source. When the system fails to open the page in the chosen app, the failure is only logged; the person sees no message. Settling it needs the same decision as the open question on `page-source-failure`.
- **Inspector disappears**: When WebKit stops answering `_inspector` or the
  inspector stops answering `show` or `showConsole`, the items are disabled on
  the next refresh and a perform sends nothing and logs "unavailable".
- **Front tab in the default store**: Empty Caches empties the default store
  once; it adds the front tab's store only when that is a different object.
- **Offline or disconnected state**: Not applicable: every action is local to
  the machine.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `settings` | `SettingsStore` | `UserSettings.shared` | Where Developer Mode and the user agent choice are read and written. |
| `frontPane` | `() -> WebBrowserPaneViewController?` | `BrowserDeveloperMenu.frontPane()` | The pane the page items act on, asked each time. |
| `showSettings` | `(SettingsDestination) -> Void` | none (required) | Opens the host's settings window at `.developer` or `.userAgent`. |
| `inspector` | `BrowserWebInspector` | `BrowserWebInspector()` | The route to WebKit's inspector object; its selector defaults to `_inspector`. |
| `macName` | `String` | the computer's localized name, else "This Mac" | Title of the third item. |
| `applications` | `() -> [URL]` | `BrowserDeveloperMenu.webBrowsers()`: the apps `NSWorkspace` says open `https://example.com/` and also open `.html`, whose `CFBundleURLTypes` claim `https` with an `LSHandlerRank` that is not `Alternate` or `None` | The installed web browsers, asked when the menu is put in the menu bar and each time it opens; never given the front tab's URL. |
| `openWithApplication` | `(URL, URL) -> Void` | `BrowserDeveloperMenu.open(_:withApplicationAt:)` | Opens a URL with an app. |
| `browser.web_inspector_enabled` | Bool setting | `false` | Developer Mode: the menu is shown exactly while it is true. |
| `browser.user_agent_choice` | `BrowserUserAgentChoice` setting (`safari`, `app`, `custom`) | `safari` | Written by User Agent's items. |
| `ADH_DEVELOPER_INSPECTOR_SELECTOR` | environment, Debug only | unset | Replaces `_inspector` so a check can see the inspector items disabled. |

## Deep Linking

Not applicable: the menu defines no URL scheme or route; Open Page With hands
the page's own address to another app.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| — | Developer | The menu's title |
| — | Open Page With, User Agent, Inspect Apps and Devices, Service Workers, Web Extension Background Content, Enter Responsive Design Mode, Connect Web Inspector, Show JavaScript Console, Show Page Source, Show Page Resources, Start Timeline Recording, Start Element Selection, Empty Caches, Developer Settings…, Feature Flags… | Item titles |
| — | Safari, Custom… | User Agent's items (the second is the app's own name) |
| — | This Mac | The third item's title when the computer has no name |

The titles are English literals in source with no string keys; Safari's own
menu titles were copied as they are. Identifiers are never localized.

## Accessibility Options

Not applicable: a native menu honours the system's display options itself; the
menu reads none.

## Feature Flags

Not applicable as a feature flag: the menu's presence follows the user setting
Developer Mode (`browser.web_inspector_enabled`), and the only switch outside
settings is the Debug-only `ADH_DEVELOPER_INSPECTOR_SELECTOR` (Configuration).

## Analytics

Not applicable: the menu emits no analytics event.

## Privacy

- **Data collected**: None. Show Page Source writes the front page's HTML to a
  `.txt` file in the process's temporary folder.
- **Storage**: The page source files live under `<temporary folder>/Page
  Source/`, which the system clears; the user agent choice is written to the
  settings store.
- **Transmission**: Open Page With hands the front page's address to the app
  the person chose. Nothing else leaves the machine.
- **Retention**: Page source files stay until the system clears the temporary
  folder. Empty Caches removes only caches; cookies and local storage stay.
- **Logs**: The log lines name page addresses and the page source file's path
  as public values (Logging).

## Logging

Subsystem: the running app's bundle identifier | Category: `BrowserDeveloperMenu`

| Event | Level | Message |
|-------|-------|---------|
| Presence updated, Developer Mode off | notice | `developer menu shown: false` |
| Presence updated, Developer Mode on | notice | `developer menu shown: true` |
| Open Page With chosen | notice | `open page with <app>: <page address>` |
| Open Page With failed | error | `open page with failed: <error>` |
| User agent chosen | notice | `user agent choice: <app\|safari\|custom>` |
| Inspector item chosen | notice | `web inspector <show\|showConsole>: <sent\|unavailable> for <page address>` |
| A second after a sent inspector item | notice | `web inspector state: visible <true\|false\|unknown>, connected <true\|false\|unknown>` |
| Page source opened | notice | `page source of <page address>: <n> bytes in <file path>` |
| Page source failed | error | `page source of <page address> failed: <reason>` |
| Caches emptied, per store | notice | `empty caches (<default\|front tab> store): cache records <a> -> <b>, cookie and local storage records <c> -> <d>` |

## Platform Notes

- **SwiftUI**: A `CommandMenu("Developer")` inside the scene's `.commands`,
  inserted with `CommandGroup` placement before the window commands and shown
  only while an `@AppStorage("browser.web_inspector_enabled")` value is true;
  `Menu` for the submenus, `Picker` with `.inline` style for User Agent's
  checkmark, `.keyboardShortcut` for Safari's shortcuts and `.disabled(true)`
  for the deferred items. The inspector route stays the AppKit selector check.
- **Compose**: Compose for Desktop's `MenuBar` with a `Menu("Developer")`
  emitted conditionally from the Developer Mode state, `Item` with
  `KeyShortcut` for the shortcuts, `RadioButtonItem` for User Agent and
  `enabled = false` for the deferred items; the embedded browser's own
  devtools call replaces the WebKit inspector.
- **React/Web**: A web app cannot add a native menu bar menu; in an Electron
  shell, a `Menu` template item inserted before the `windowMenu` role while
  the setting is on, `accelerator` strings for the shortcuts,
  `type: 'radio'` items for User Agent, `webContents.openDevTools()` for the
  inspector items and `session.clearCache()` for Empty Caches.
- **AppKit / UIKit**: AppKit: `BrowserDeveloperMenu.swift` builds an
  `NSMenu` with `autoenablesItems = false` and an `NSMenuDelegate`
  (`menuNeedsUpdate`, `menuWillOpen`), inserted into `NSApp.mainMenu` and refreshed on
  `NSApplication.didUpdateNotification`; Open Page With's browsers are
  `NSWorkspace.urlsForApplications(toOpen:)` for `https://example.com/`
  intersected with `urlsForApplications(toOpen: .html)` and filtered by each
  bundle's `CFBundleURLTypes` (`BrowserDeveloperMenu.webBrowsers`,
  `claimsWebLinks`), asked when the menu is inserted and in the Developer
  menu's `menuWillOpen`
  (never from `menuNeedsUpdate`, which also runs on key-equivalent searches),
  which rebuilds the closed submenu and updates the Open Page With item's
  enabled state;
  `BrowserWebInspector.swift` checks
  `responds(to:)` before sending `show`/`showConsole` to `_WKInspector`, and
  `turnOffDeveloperExtras(of:)` is called from
  `WebKitBrowserEngine.applyLiveSettings` when `isInspectable` goes false;
  `BrowserPageSource.swift` reads the `WebMainResource` of
  `WKWebView.createWebArchiveData`'s property list, refusing one whose
  `WebResourceMIMEType` fails `BrowserPageSource.isText(mimeType:)`; Empty Caches is
  `WKWebsiteDataStore.removeData(ofTypes:modifiedSince:)`. UIKit has no menu
  bar on iPhone; on iPad and Mac Catalyst a `UIMenu` added in
  `buildMenu(with:)` before `.window`, rebuilt with `setNeedsRebuild()` when
  the setting changes.
- **WinUI 3**: A `MenuBarItem` titled "Developer" inserted into the window's
  `MenuBar.Items` before the Window `MenuBarItem` while the setting is on and
  removed when it is off; `MenuFlyoutSubItem` for Open Page With, User Agent
  and the deferred submenus, `RadioMenuFlyoutItem` with a shared `GroupName`
  for User Agent, `MenuFlyoutItem.KeyboardAccelerators` holding
  `KeyboardAccelerator` (`Modifiers="Control,Menu,Shift"`, `Key="I"`) for the
  shortcuts, `IsEnabled="False"` for the deferred items, and in a WebView2
  host `CoreWebView2.OpenDevToolsWindow()` for the inspector items,
  `CoreWebView2Profile.ClearBrowsingDataAsync(CoreWebView2BrowsingDataKinds.DiskCache)`
  for Empty Caches and `Launcher.LaunchUriAsync` with `LauncherOptions.TargetApplicationPackageFamilyName`
  for Open Page With.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Developer/BrowserDeveloperMenu.swift` | confirmed (1.2.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Developer/BrowserWebInspector.swift` | confirmed (1.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/Developer/BrowserPageSource.swift` | confirmed (1.0.0) |

## Design Decisions

**Decision**: Safari's whole Develop menu is shown, with the items the toolkit cannot honour disabled rather than left out.
**Rationale**: The menu reads as Safari's to anyone who knows it, while promising nothing it cannot deliver, as the Developer settings panel shows its deferred items (`principle-of-least-astonishment`).
**Approved**: pending

**Decision**: The menu is installed by the browser app over its own menu bar, never by the browser windows feature.
**Rationale**: An app whose browser windows are one feature among others gets no Developer menu (`separation-of-concerns`).
**Approved**: pending

**Decision**: Connect Web Inspector and Show JavaScript Console use WebKit's private inspector object, every selector checked at run time.
**Rationale**: No public API opens the inspector from a menu item; `isInspectable` only enables Inspect Element and Safari's own Develop menu. Checking with `responds(to:)` disables the items instead of crashing when WebKit drops a selector (`fail-fast`).
**Approved**: pending

**Decision**: Show Page Source shows the document as served, from the web archive, as a `.txt` file in a new tab.
**Rationale**: The archive's main resource is the bytes that arrived, not the DOM scripts changed; a `.txt` file is shown as text rather than rendered, and the UTF-8 byte order mark tells WebKit the encoding a file URL cannot carry.
**Approved**: pending

**Decision**: The menu does not auto-enable; every item's state is set before it opens and after each event.
**Rationale**: The enabled state accessibility reads stays current even for a menu nobody has opened, so automation and checks see the truth.
**Approved**: pending

**Decision**: Get Safari Technology Preview is left out.
**Rationale**: It downloads Apple's preview Safari, which has no meaning in another browser.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-meet-app-store-guidelines ([adc.guideline.shipping.continuous-delivery](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/703b1ec7-b940-46a5-8974-441b04a0bb9d)) | partial | platform-compliance |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | partial | privacy-and-data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The menu, the inspector route and the page source reader are three types with
one job each, injected into the menu (settings store, front pane, settings
destination, inspector, app lookup, opener), and `BrowserDeveloperMenuTests`
covers presence, placement, layout, shortcuts, identifiers, the working and
deferred items, the inspector checks and the page source reader; the archive
round trip of Show Page Source and the store effect of Empty Caches are not
exercised end to end. Failures of Show Page Source and Open Page With are
logged but never shown (the open questions on `page-source-failure` and
`open-page-with-failure`). Menu items are native, reachable by keyboard and
identified for assistive technology, and follow Safari's Develop menu. The
inspector items use WebKit's private `_inspector` object, guarded by run-time
checks, which an App Store review would flag. The web archive and cache work
run asynchronously off the menu action. Log lines carry page addresses as
public values. Every title is an English literal.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.2.0 | 2026-12-18 | Mike Fullerton | User Agent lists Safari first, the default, then the app's name and Custom… |
| 1.1.0 | 2026-12-14 | Mike Fullerton | Open Page With finds web browsers from an https probe address by handler rank, not the front page's address, and asks the system only when the menu is put in the menu bar and each time it opens; Show Page Source refuses a main resource that is not text; Developer Mode off turns the web view's developer extras off again |
| 1.0.0 | 2026-12-14 | Mike Fullerton | First version: the Developer menu before Window while Developer Mode is on, Safari's items, order and shortcuts, the easy items working and the rest disabled |
