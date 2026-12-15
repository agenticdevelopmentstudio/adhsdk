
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

