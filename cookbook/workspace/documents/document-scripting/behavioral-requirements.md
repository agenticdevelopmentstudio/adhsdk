
The names below (`document`, `documents`, `document window`,
`documentWindows`, `text`, `modified`, `path`, `save`) are the AppleScript
dictionary vocabulary this surface implements, its external interface.

- **owner-of-documents**: the `document` element and `save` MUST be registered by the app's one text document coordinator, so an app without documents answers none, and its fragment MUST declare them once for every app that composes it.
- **one-per-file**: the documents of any container MUST be one element per file, by canonical path, in the order the file is first shown, however many editors show it.
- **application-documents**: the application's documents MUST be every Document pane's files across every open window, recomputed on every read.
- **window-documents-are-tabs**: a document window's documents MUST be the files its tabs show, in tab order, and a project window's MUST be the files its Document panes show, in every tab of the window.
- **lookup-by-path**: a document MUST be found by its id, its file's canonical path, and its object specifier MUST be `document id "<path>"` of the application.
- **text-read**: `text` MUST answer the text the editors show (the open document's), and the file's contents only when the store does not hold it.
- **text-write-through-editor**: setting `text` MUST replace the whole text through an editor that shows the document, never through the store or the file, so that it is one undoable change, marks the document modified and is written by the app's autosave a second later as typing would be; it MUST fail with `-1728` when no editor shows the file and with `errAEEventFailed` when none has loaded it.
- **modified**: `modified` MUST be true while the document has changes not yet written, including changes waiting on the autosave.
- **save-writes-now**: `save D` MUST write D's pending changes at once and reply true once they are on disk, or fail with `errAEEventFailed` and reply false when they could not be written; `save` with no document MUST do so for every open document; D may be a document, a reference to one or a path, and a path the store does not hold MUST fail with `-1728`.
- **make-opens**: `make new document with properties {path:P}` MUST open P where `open document` would, or `at` a document window or project window as a tab of that window's Document pane, and MUST reply once an editor shows it; an optional `text` MUST then be applied as a write; a path that is not a file MUST fail with `errAEEventFailed`.
- **path-make-only**: setting `path` on an existing document or document window MUST fail with the read-only error `-10006`.
- **delete-closes-tabs**: `delete` of a document MUST close every tab showing its file, and MUST fail with `-1728` when none does.
- **document-windows**: the application's `document window` elements MUST be its open Document windows, in the order they opened; `make new document window with properties {path:P}` MUST open P as `open document` would and reply with that window; `delete` MUST close the window.
- **open-document-unchanged**: `open document P` (`WptOpDoc`) MUST keep its behaviour and never make the app active.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
