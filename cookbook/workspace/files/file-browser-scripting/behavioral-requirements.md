
The names below (`file browser window`, `fileBrowserWindows`, `root`,
`selection`, `filter`, `hides excluded`, `expand folder`, `collapse folder`)
are the AppleScript dictionary vocabulary this surface implements, its
external interface.

- **one-feature**: the element and both commands MUST come from the File Browser windows feature and its one sdef fragment.
- **enumeration**: the application's file browser windows MUST be its open File Browser windows, in the order they opened, recomputed on every read.
- **lookup-by-id**: a window MUST be found by its id case-insensitively, and its object specifier MUST be `file browser window id "<id>"` of the application.
- **make-on-folder**: `make new file browser window with properties {root:P}` MUST open P where `open file browser` would and reply with that window; a missing or empty root, or one that is not a folder, MUST fail with `errAEEventFailed`.
- **root-replaces**: setting `root` MUST browse the new folder in the window's place and frame, as the breadcrumb's Browse does, and the window's `id` MUST become the new window's; a path that is not a folder MUST fail with `errAEEventFailed` and change nothing.
- **selection**: `selection` MUST answer the selected item's path, or empty; setting it to a path inside the window's folders MUST reveal and select it, setting it to empty MUST select nothing, and any other path MUST fail with `errAEEventFailed`.
- **filter**: `filter` MUST answer the filter field's text; setting it MUST filter the tree as typing it would.
- **hides-excluded**: `hides excluded` MUST answer and set Hide Excluded Content.
- **expand-collapse**: `expand folder P [in W]` MUST expand P's row, and its ancestors', in W, and `collapse folder` collapse it, replying whether the row is now so; W is a window or its id, the front File Browser window when omitted; a row still loading MUST be retried for up to three seconds; a path that is not a folder inside W's folders MUST fail with `errAEEventFailed`, and no window with `-1728`.
- **delete-closes**: `delete` MUST close the window.
- **open-file-browser-unchanged**: `open file browser P` (`WptOpFlB`) MUST keep its behaviour and never make the app active.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
