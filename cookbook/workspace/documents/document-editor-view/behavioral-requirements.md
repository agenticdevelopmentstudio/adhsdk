
### Identity & Construction

- **file-url-key-constant**: The storage key used to persist the displayed file's URL MUST equal the literal string `"fileURL"`.
- **own-file-selection**: The component MUST hold its own file-browser selection state, distinct from any other instance of this component's selection, so that two editors can display two different files at once.
- **no-decoded-initialization**: The component MUST NOT support construction from a serialized/decoded representation (such as a saved interface file), and MUST fail fast if such construction is attempted.
- **restore-on-construction**: During initialization, the component MUST read the stored file URL from the pane-state store and, when a value is present and its file exists on disk, MUST display that file.
- **missing-file-restore**: When the stored path's file does not exist on disk, the component MUST clear the stored value and leave the displayed file unset, rather than displaying or erroring on a missing file.
- **restore-omits-redundant-write**: Restoring a stored file during initialization MUST NOT write that same value back to the store; only a subsequent call that changes the displayed file MUST write to the store.
- **construction-title-change**: Restoring a stored file during initialization MUST also invoke the title-change callback afterward, the same as any other call that changes the displayed file.

### Displaying and Changing the File

- **file-url-reflects-selection**: The displayed-file property MUST return the URL of the currently selected file-browser node, or none when no node is selected.
- **set-file-url-updates-selection**: Setting the displayed file to a value MUST set the selection to a node for that URL; clearing it MUST clear the selection.
- **set-file-url-persists**: Setting the displayed file MUST write the new value — the URL's path, or none — to the pane-state store under the file-URL storage key.
- **set-file-url-updates-breadcrumb**: Setting the displayed file MUST set the breadcrumb's displayed file to the same value.
- **file-url-title-change**: Setting the displayed file MUST invoke the title-change callback afterward.
- **directory-detected-via-resource-value**: The component MUST determine whether a URL being shown is a directory by querying the URL's own directory-resource metadata, defaulting to "not a directory" when that query fails, rather than assuming the URL is a file because of how it was obtained.
- **clear-document-preserves-pane**: Clearing the document MUST unset the displayed file and persist that clearing, and MUST NOT remove the pane or otherwise affect anything beyond the displayed file.

### Pane Title

- **pane-title-is-filename**: The pane title MUST equal the displayed file's last path component when a file is displayed.
- **pane-title-untitled-when-empty**: The pane title MUST equal the literal string `"Untitled"` when no file is displayed.
- **title-change-callback-bridge**: The pane-title-change callback's getter and setter MUST read and write the same underlying callback as the title-change callback.

### Editor Options Popover

- **options-rows-order**: Building the pane's option rows MUST return exactly four views/rows, in order: the "Show line numbers" toggle, the "Show overview" toggle, the "Show invisibles" toggle, then the reset button.
- **toggle-initial-state-resolved**: Each toggle's on/off state at the moment the option rows are built MUST equal the corresponding resolved display-option value (show line numbers, show overview, show invisibles).
- **toggle-change-writes-override**: Changing a toggle's value MUST write the new value to the matching display-option override (show line numbers, show overview, or show invisibles).
- **reset-button-label-and-style**: The fourth row MUST be a button titled `"Reset to Defaults"` with a rounded button style.
- **reset-button-enabled-matches-override**: The reset button's enabled state at the moment the option rows are built MUST equal whether any display option is currently overridden in this pane.
- **reset-button-action**: Activating the reset button MUST reset every display-option override in this pane.
- **reset-accessibility-identity**: The reset button MUST carry the accessibility identifier `document.options.reset` and the accessibility label `"Reset Editor Options to Defaults"`.
- **toggle-accessibility-identifiers**: The line-numbers, overview, and invisibles toggles' checkboxes MUST carry the accessibility identifiers `document.options.line-numbers`, `document.options.overview`, and `document.options.invisibles`, respectively.
- **editor-identifiers-carry-its-scope**: An editor given an accessibility scope (its host passes the editor's persisted layout node id) MUST carry it in every identifier a window can show more than one of: the back/forward control `document.<scope>.back-forward`, the Markdown layout control `document.<scope>.markdown-layout`, the Markdown editor's tabs `tab-bar.select.document.<scope>.markdown` and `tab-bar.select.document.<scope>.preview` (and their `tab-bar.close.` twins), and the breadcrumb's crumbs `breadcrumb.editor.<scope>.crumb.<n>`; so two editors side by side never share an identifier, and each keeps its own after a relaunch. Without a scope they are `document.back-forward`, `document.markdown-layout`, `tab-bar.select.document.markdown.markdown`/`.preview` and `breadcrumb.editor.crumb.<n>`.
- **editor-text-identifiers**: The text the editor shows MUST carry an identifier with the same scope: the source editor's text view `document.<scope>.text`, and a Markdown file's two text areas `document.<scope>.markdown.text` (the source) and `document.<scope>.preview.text` (the rendering); without a scope `document.text`, `document.markdown.markdown.text` and `document.markdown.preview.text`. The Markdown text areas' labels MUST name the file (`Markdown source of alpha.md`, `Markdown preview of alpha.md`). The source editor's label is its text view's own, `Text Editor`, which the text view fixes; the source editor's text view MUST offer `AXShowMenu`, showing the context menu a right click shows.
- **rows-refresh-on-options-change**: Whenever a display-option value changes (a pane-local edit, a reset, or a change to the corresponding app-wide setting) while a popover built from the most recently built option rows is still open, the component MUST update that popover's three toggles' on/off state and its reset button's enabled state to the newly resolved values.
- **pane-override-isolated**: Two instances of this component constructed with independent per-pane display-option overrides MUST NOT let a change made through one instance's option rows affect the other instance's resolved option values or overridden state.
- **reset-does-not-affect-other-panes-or-global**: Activating one instance's reset button MUST NOT change another instance's overridden state, resolved option values, or the underlying app-wide setting.

### Layout & Content Hosting

- **breadcrumb-above-content**: The component's view MUST arrange the navigation bar, which holds the breadcrumb, directly above the hosted editor content in a vertical stack with 0 spacing between them and a fill distribution.
- **breadcrumb-fixed-height**: The breadcrumb MUST be constrained to the navigation row's height (see **navigation-row-height**).
- **content-spans-container-width**: The navigation bar and the hosted editor content MUST each have their leading and trailing edges pinned to the containing stack's leading and trailing edges.
- **root-view-initial-frame**: The component's root view MUST be created with an initial size of `520`×`424` points, with the stack pinned to all four of the root view's edges.
- **content-uses-themed-root**: The hosted content MUST be wrapped with the shared theming root so it reads the app's theme palette and paints the theme's window background.
- **hosts-file-editor-view**: The component MUST host a file editor, supplying it the current selection, the display-option overrides, the document store, the save scheduler, the language services, and an open-file callback that forwards its URL to the open-request callback.

### Open-Request Routing

- **breadcrumb-selection-routes-out**: A URL chosen through the breadcrumb (a crumb, or a file from its popover) MUST be reported through the open-request callback, not opened directly in this editor.
- **editor-open-request-routes-out**: A URL the hosted file editor resolves and reports through its open-file callback MUST be reported through the open-request callback, not opened directly in this editor.
- **history-segment-lists-the-trail**: The navigation row's control MUST
  be back, a document segment, and forward. Clicking the document segment
  MUST pop down the editor's own trail — the same entries back and forward
  walk — most recent first, each with its file's name and icon, the one
  showing checked. The segment MUST be disabled while the trail is empty.
- **choosing-from-the-trail-is-a-step-along-it**: Choosing an entry MUST
  show that file in this editor and move the trail's cursor to it without
  adding, removing or reordering entries; choosing the entry already
  showing MUST do nothing.
- **confines-to-ui-thread**: The component MUST be usable only on the UI thread.
- **navigation-bar-spans-the-pane**: The component MUST take the pane's content spacing itself (the pane pins it flush) and apply it only to the editor area beneath the navigation bar, so the bar runs the pane's full width from its top edge with its one-point outline-colored line beneath it, and the code editor and the Markdown editor are held off the remaining edges by that spacing. A change to the spacing MUST be applied again without accumulating.
- **navigation-row-height**: The navigation row (back/forward, the recent-documents menu, then the breadcrumb) MUST be `28` points high.
- **back-forward-is-outlined**: The back/forward control MUST carry a one-point outline in the theme's outline color with a `6`-point corner radius round all of its segments, marking it as one enclosed tool in the bar, and MUST follow theme changes.
- **markdown-opens-on-single-preview**: When its owner asks for it, the component MUST put its Markdown editor in the single-pane layout on the preview, whatever layout and pane were last chosen anywhere else, and MUST NOT record that as the user's choice; a layout or pane the user then chooses in the editor MUST be recorded as usual. The Document tabs container MUST pass the request to every editor it holds or later creates.
- **markdown-tabs-follow-tab-position**: The Markdown editor's Markdown and Preview tabs MUST sit on the primary edge of the app-wide tab position setting, in every layout, and MUST move to the new primary edge, in order and with the selection kept, when that setting changes.
- **replace-text-through-the-editor**: The component MUST offer replacing the whole text of the document it shows through its editor, never through the store or the file: the Markdown editor's replace-all edit, or the code editor's text view replacing its whole range, so the change can be undone, marks the document modified and is saved by the app's autosave as typing would be; it MUST answer false, changing nothing, when no document is loaded.
- **tabs-enumerate-and-close-by-file**: The Document tabs container MUST list every editor it holds, in tab order, and MUST close every tab showing a given file, answering whether it closed any.
