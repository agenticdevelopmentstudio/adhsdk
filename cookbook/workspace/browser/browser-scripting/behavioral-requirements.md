
The names below (`browser window`, `browser tab`, `history item`, `hidden
item`, `extension`, `browserWindows`, `browserTabs`, `historyItems`,
`hiddenItems`, `browserExtensions`, `private`, `URL`, `loading`, `selected`,
`go back`, `go forward`, `reload`, `stop loading`, `navigate`, `click
element`, `type text`, `evaluate JavaScript`, `clear history`) are the
AppleScript dictionary vocabulary this surface implements, its external
interface.

- **one-feature**: every element and command MUST come from the web browser windows feature and its one sdef fragment, so an app composes all of it or none of it.
- **window-enumeration**: the application's browser windows MUST be its open web browser windows, not the extensions windows, recomputed on every read; each MUST be found by its id case-insensitively, with the specifier `browser window id "<id>"`.
- **window-make**: `make new browser window` MUST open a web browser window quietly; `with properties {private:true}` MUST open a private one; `private` MUST be refused with `errAEEventFailed` once the window exists.
- **window-delete**: `delete` MUST close the window.
- **tab-enumeration**: a window's tabs MUST be its tab strip's tabs in order, and the application's tabs every window's; each MUST be found by its id, with the specifier `browser tab id "<id>"`.
- **tab-make**: `make new browser tab at end of browser tabs of W with properties {URL:U}` MUST open U in a new tab of W, the front browser window when no container is given, in the background unless `selected` is true; a URL that is not a web address MUST fail with `errAEEventFailed`.
- **tab-url**: `URL` MUST answer the tab's page address, empty for a blank tab; setting it MUST load the new address in that tab.
- **tab-selected**: setting `selected` to true MUST bring the tab to the front of its window and nothing else; false MUST be refused.
- **tab-delete**: `delete` MUST close the tab.
- **navigation**: `go back`, `go forward`, `reload` and `stop loading` MUST act on the given tab, or its id, or the front browser window's front tab; going back with no previous page MUST do nothing.
- **sent-to-a-tab**: those four and `navigate` MUST also work when sent to a `browser tab` or a `browser window` (its front tab), each class listing them with `responds-to`, so `reload every browser tab` reloads each tab.
- **page-commands**: `navigate`, `click element`, `type text` and `evaluate JavaScript` MUST call the browser tools on the tab's window (`browser_navigate`, `browser_snapshot` + `browser_find` + `browser_click` / `browser_type`, `browser_evaluate`) and answer the tool's report; a tool refusal (automation off, evaluation not allowed, no matching element) MUST be a script error carrying the tool's message.
- **history**: `history item`s MUST be the newest 1000 visits, newest first; `delete` MUST remove the visit and `clear history` every visit.
- **private-no-history**: a private window MUST record no visit, and its `history item`s MUST be empty.
- **hidden-make**: `make new hidden item with properties {selector:S}` MUST add an item hiding S, `site` defaulting to every page, `label` to S and `for agent` to false; a missing selector MUST fail; `site`, `selector`, `label` and `for agent` are given only at make.
- **hidden-enabled**: `enabled` MUST answer and set whether the item hides its element; `delete` MUST remove it.
- **extensions**: `extension`s MUST be the shared profile's installed extensions (none before macOS 15.4); `enabled` MUST answer and set whether one is on, and `delete` MUST remove it and its data.
- **bounded-waits**: a read that waits on a store MUST give up after ten seconds with a script error rather than hang the main thread.
- **no-main-queue-observers**: nothing a store write posts MAY be observed on the main queue, since the bounded wait holds the main thread and the poster would wait on it; observers take the notification where it is posted and hop to the main actor.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
