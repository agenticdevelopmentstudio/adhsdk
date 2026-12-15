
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

